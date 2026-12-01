import Foundation
import Observation
import WhisperKit

/// Turns her voice into Turkish text on this Mac with Whisper (via WhisperKit / Core ML).
/// The model is downloaded once into …/Mairy/Models (or copied from Hibi); recordings never leave the Mac.
@MainActor
@Observable
final class Transcriber {
    enum ModelChoice: String, CaseIterable, Identifiable {
        case accurate, small
        var id: String { rawValue }
        var variant: String {
            switch self {
            case .accurate: return "openai_whisper-large-v3-v20240930_turbo_632MB"
            case .small: return "openai_whisper-small_216MB"
            }
        }
        var tokenizerRepo: String {
            switch self {
            case .accurate: return "openai/whisper-large-v3"
            case .small: return "openai/whisper-small"
            }
        }
        var title: String {
            switch self {
            case .accurate: return "Daha doğru"
            case .small: return "Daha hızlı"
            }
        }
        var size: String {
            switch self {
            case .accurate: return "646 MB"
            case .small: return "216 MB"
            }
        }
        static var recommended: ModelChoice {
            var sys = utsname()
            uname(&sys)
            let machine = withUnsafeBytes(of: &sys.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return machine.hasPrefix("arm64") ? .accurate : .small
        }
    }

    enum State: Equatable {
        case off
        case needsDownload
        case downloading(Double)
        case copying
        case preparing       // loading / first-time Core ML specialisation
        case ready
        case failed(String)
    }

    private(set) var state: State = .off
    /// Takes queued or being transcribed right now.
    private(set) var active: Set<UUID> = []

    var enabled: Bool {
        didSet {
            guard enabled != oldValue, !quietEnable else { return }
            defaults.set(enabled, forKey: "transcribeEnabled")
            if enabled { start() } else { stop() }
        }
    }

    var choice: ModelChoice {
        didSet {
            guard choice != oldValue else { return }
            defaults.set(choice.rawValue, forKey: "transcribeModel")
            recognizer = nil
            if enabled { start() }
        }
    }

    /// Turns one audio file into raw text.
    typealias Recognizer = (URL) async throws -> String

    @ObservationIgnored weak var store: DiaryStore?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored let modelsDir: URL
    /// Loads the model in a folder; WhisperKit by default (replaceable in tests).
    @ObservationIgnored var makeRecognizer: (URL) async throws -> Recognizer
    @ObservationIgnored private var recognizer: Recognizer?
    @ObservationIgnored private var loading: Task<Recognizer, Error>?
    @ObservationIgnored private var queue: [(date: String, id: UUID)] = []
    @ObservationIgnored private var working = false
    @ObservationIgnored private var setupTask: Task<Void, Never>?
    @ObservationIgnored private var unloadTimer: Timer?
    @ObservationIgnored private var quietEnable = false

    /// Turns transcription on without downloading or preparing anything (tests, and the snapshot tour).
    var enabledWithoutStarting: Bool {
        get { enabled }
        set {
            quietEnable = true; enabled = newValue; quietEnable = false
            state = newValue ? (modelFolder == nil ? .needsDownload : .ready) : .off
        }
    }

    init(defaults: UserDefaults = .standard, modelsDir: URL = DiaryStore.modelsDir) {
        self.defaults = defaults
        self.modelsDir = modelsDir
        let base = modelsDir
        makeRecognizer = { folder in try await Transcriber.whisper(folder, modelsDir: base) }
        enabled = defaults.bool(forKey: "transcribeEnabled")
        choice = ModelChoice(rawValue: defaults.string(forKey: "transcribeModel") ?? "") ?? .recommended
        state = enabled ? .preparing : .off
    }

    // MARK: Model files

    private var modelLocation: URL { modelsDir.appendingPathComponent(choice.variant, isDirectory: true) }

    /// Where the model lives, if it's complete.
    var modelFolder: URL? {
        let url = modelLocation
        let needed = ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc",
                      "tokenizer.json", ModelDownloader.completeMarker]
        let ok = needed.allSatisfy { FileManager.default.fileExists(atPath: url.appendingPathComponent($0).path) }
        return ok ? url : nil
    }

    /// Hibi's copy of the chosen model, when Hibi has one and Mairy doesn't yet.
    var hibiCopyAvailable: Bool { modelFolder == nil && HibiModelCopy.source(for: choice.variant) != nil }

    var downloadedSize: String? {
        guard let f = modelFolder else { return nil }
        let bytes = (FileManager.default.enumerator(at: f, includingPropertiesForKeys: [.fileSizeKey])?
            .compactMap { ($0 as? URL).flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } }
            .reduce(0, +)) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    func deleteModel() {
        recognizer = nil
        try? FileManager.default.removeItem(at: modelLocation)
        state = enabled ? .needsDownload : .off
    }

    // MARK: Lifecycle

    /// Copies Hibi's model if there is one, else downloads; then loads it and works through anything waiting.
    func start() {
        guard enabled else { return }
        setupTask?.cancel()
        setupTask = Task { await self.prepare() }
    }

    private func stop() {
        setupTask?.cancel()
        queue.removeAll()
        active.removeAll()
        recognizer = nil
        state = .off
    }

    private func prepare() async {
        do {
            var folder = modelFolder
            let fresh = folder == nil
            if folder == nil, let hibi = HibiModelCopy.source(for: choice.variant) {
                state = .copying
                let dest = modelLocation
                try await Task.detached { try HibiModelCopy.copy(hibi, to: dest) }.value
                folder = modelFolder
            }
            if folder == nil {
                state = .downloading(0)
                try FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)
                let dest = modelLocation
                try await ModelDownloader.download(variant: choice.variant, tokenizerRepo: choice.tokenizerRepo, to: dest) { f in
                    Task { @MainActor in
                        if case .downloading(let old) = self.state, f - old >= 0.002 || f >= 1 { self.state = .downloading(f) }
                    }
                }
                try Task.checkCancellation()
                folder = modelFolder
            }
            guard let folder else { throw WhisperError.modelsUnavailable("Model indirilemedi.") }
            if fresh {
                // The first load compiles the model for this Mac (slow, once); do it now.
                try await load(folder)
                scheduleUnload()
            }
            state = .ready
            enqueueBacklog()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(Self.friendly(error))
        }
    }

    /// Loads the model once; callers arriving while it loads wait for the same load.
    private func load(_ folder: URL) async throws {
        if recognizer != nil { return }
        if let loading { recognizer = try await loading.value; return }
        state = .preparing
        let make = makeRecognizer
        let task = Task { try await make(folder) }
        loading = task
        defer { loading = nil }
        recognizer = try await task.value
    }

    /// WhisperKit, Turkish. The tokenizer is in the model folder, so loading works fully offline.
    static func whisper(_ folder: URL, modelsDir: URL) async throws -> Recognizer {
        let config = WhisperKitConfig(downloadBase: modelsDir, modelFolder: folder.path,
                                      tokenizerFolder: folder, verbose: false, logLevel: .error,
                                      prewarm: true, load: true, download: false)
        let kit = try await WhisperKit(config)
        let options = DecodingOptions(task: .transcribe, language: "tr", temperatureFallbackCount: 3,
                                      usePrefillPrompt: true, detectLanguage: false, skipSpecialTokens: true,
                                      withoutTimestamps: true, chunkingStrategy: .vad)
        return { url in
            let results = try await kit.transcribe(audioPath: url.path, decodeOptions: options)
            return results.map(\.text).joined(separator: " ")
        }
    }

    private static func friendly(_ error: Error) -> String {
        if (error as NSError).domain == NSURLErrorDomain {
            return "Model indirilemedi. İnternet bağlantısını denetleyip yeniden deneyin."
        }
        return (error as NSError).localizedDescription
    }

    // MARK: Queue

    func enqueue(_ date: String, _ id: UUID) {
        guard enabled else { return }
        if !active.contains(id) {
            active.insert(id)
            queue.append((date, id))
        }
        // Always (re)start the worker: an earlier run may have stopped waiting for the model.
        Task { await self.work() }
    }

    /// What a take waiting for its words shows the grown-ups.
    var pendingLabel: String {
        guard enabled else { return "Sesi yazıya dökme kapalı." }
        switch state {
        case .off: return "Sesi yazıya dökme kapalı."
        case .needsDownload, .downloading: return "Model indiriliyor; bitince yazıya dökülecek."
        case .copying: return "Hibi’deki model kopyalanıyor; bitince yazıya dökülecek."
        case .preparing: return "Model bu Mac için hazırlanıyor (ilk seferde birkaç dakika sürebilir)."
        case .ready: return "Yazıya dökülüyor…"
        case .failed(let s): return "Yazıya dökülemedi: \(s)"
        }
    }

    /// Takes waiting for their words (recorded while transcription was off, or before a quit).
    var backlogCount: Int { store?.pendingTranscriptions().count ?? 0 }

    func enqueueBacklog() {
        guard let store else { return }
        for item in store.pendingTranscriptions() { enqueue(item.date, item.id) }
    }

    /// The parent asked to try a take again.
    func retry(date: String, id: UUID) {
        store?.updateTake(id, on: date) { $0.textStatus = .pending }
        enqueue(date, id)
    }

    private func work() async {
        guard !working else { return }
        working = true
        defer { working = false; scheduleUnload() }
        while let next = queue.first {
            if state == .off { break }
            if recognizer == nil {
                guard let folder = modelFolder else { return } // waits for the model; enqueue restarts it
                do { try await load(folder); state = .ready } catch { state = .failed(Self.friendly(error)); return }
            }
            queue.removeFirst()
            await transcribe(next.date, next.id)
            active.remove(next.id)
        }
    }

    private func transcribe(_ date: String, _ id: UUID) async {
        guard let store, let recognizer,
              let rec = store.pages[date]?.recordings.first(where: { $0.id == id }) else { return }
        let url = store.url(rec.file, on: date)
        do {
            apply(result: try await recognizer(url), to: date, id)
        } catch {
            NSLog("Mairy: transcription failed for a take: \(error)")
            store.updateTake(id, on: date) { $0.textStatus = .failed }
        }
    }

    /// Files Whisper's words on the take. Nothing heard → `.empty`; the voice is always kept.
    func apply(result raw: String, to date: String, _ id: UUID) {
        let text = Self.clean(raw)
        store?.updateTake(id, on: date) { r in
            r.textLanguage = "tr"
            if text.isEmpty {
                r.machineText = nil
                r.textStatus = .empty
            } else {
                r.machineText = text
                r.textStatus = .done
            }
        }
    }

    /// Tidies Whisper's output and drops its well-known hallucinations on silence.
    nonisolated static func clean(_ raw: String) -> String {
        var t = raw
        let junk = ["Altyazı M.K.", "Altyazı M.K", "[Müzik]", "[MÜZİK]", "[Music]", "(Music)", "[BLANK_AUDIO]",
                    "Abone olmayı unutmayın.", "İzlediğiniz için teşekkürler.", "İzlediğiniz için teşekkür ederim."]
        for j in junk { t = t.replacingOccurrences(of: j, with: "") }
        t = t.replacingOccurrences(of: #"<\|[^|]*\|>"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Frees the model's memory after a quiet spell; it loads again in a few seconds when needed.
    private func scheduleUnload() {
        unloadTimer?.invalidate()
        let t = Timer(timeInterval: 300, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.working, self.queue.isEmpty else { return }
                self.recognizer = nil
            }
        }
        t.tolerance = 30
        RunLoop.main.add(t, forMode: .common)
        unloadTimer = t
    }
}

/// Hibi (the family's journal app) may already have downloaded the same Whisper model.
enum HibiModelCopy {
    /// Hibi's models folder in the real home (ignores MAIRY_DATA_DIR).
    static var hibiModelsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Hibi/Models", isDirectory: true)
    }

    /// Hibi's folder for `variant`, only if Hibi finished downloading it.
    static func source(for variant: String, in hibiModels: URL = hibiModelsDir) -> URL? {
        let folder = hibiModels.appendingPathComponent(variant, isDirectory: true)
        let done = folder.appendingPathComponent(".hibi-complete")
        return FileManager.default.fileExists(atPath: done.path) ? folder : nil
    }

    /// Copies the folder, then marks it complete for Mairy.
    static func copy(_ src: URL, to dest: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: src, to: dest)
        try? fm.removeItem(at: dest.appendingPathComponent(".hibi-complete"))
        try Data().write(to: dest.appendingPathComponent(ModelDownloader.completeMarker))
    }
}
