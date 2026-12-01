import Foundation
import AVFoundation
import Observation

/// Everything stays on this Mac, as plain files anyone can open:
///   ~/Library/Application Support/Mairy/profile.json
///   …/Diary/2026/11/2026-11-28/page.json, ses-1.m4a, ses-2.m4a, resim.jpg
///   …/Silinenler/<id>/take.json + the take's audio   (takes moved aside, restorable)
@MainActor
@Observable
final class DiaryStore {
    private(set) var pages: [String: Page] = [:]
    private(set) var trash: [TrashedTake] = []
    var profile = Profile() {
        didSet { if profile != oldValue { saveProfile() } }
    }

    let root: URL
    var diaryDir: URL { root.appendingPathComponent("Diary", isDirectory: true) }
    var trashDir: URL { root.appendingPathComponent("Silinenler", isDirectory: true) }
    private var profileURL: URL { root.appendingPathComponent("profile.json") }

    /// Called with a day's key after it changes.
    @ObservationIgnored var onChange: ((String) -> Void)?

    nonisolated static var supportDir: URL {
        // MAIRY_DATA_DIR lets development builds and tests use a separate, throwaway diary.
        if let custom = ProcessInfo.processInfo.environment["MAIRY_DATA_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Mairy", isDirectory: true)
    }
    nonisolated static var modelsDir: URL { supportDir.appendingPathComponent("Models", isDirectory: true) }

    @ObservationIgnored private let fm = FileManager.default
    @ObservationIgnored private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    @ObservationIgnored private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// Deleted pages go to the macOS Trash; tests set this false so they never touch the real one.
    let systemTrash: Bool

    init(root: URL = DiaryStore.supportDir, systemTrash: Bool = true) {
        self.root = root
        self.systemTrash = systemTrash
        try? fm.createDirectory(at: diaryDir, withIntermediateDirectories: true)
        reload()
    }

    // MARK: Loading

    func reload() {
        var loaded: [String: Page] = [:]
        if let e = fm.enumerator(at: diaryDir, includingPropertiesForKeys: nil) {
            for case let url as URL in e where url.lastPathComponent == "page.json" {
                guard let data = try? Data(contentsOf: url) else { continue }
                do {
                    let page = try decoder.decode(Page.self, from: data)
                    loaded[page.date] = page
                } catch {
                    // Never let a page we can't read be overwritten: keep it aside, under its own name.
                    NSLog("Mairy: a page.json could not be read and was kept aside: \(error)")
                    let aside = url.deletingLastPathComponent()
                        .appendingPathComponent("page.json.unreadable-\(Int(Date().timeIntervalSince1970))")
                    try? fm.moveItem(at: url, to: aside)
                }
            }
        }
        pages = loaded

        var bin: [TrashedTake] = []
        if let dirs = try? fm.contentsOfDirectory(at: trashDir, includingPropertiesForKeys: nil) {
            for dir in dirs {
                let file = dir.appendingPathComponent("take.json")
                if let data = try? Data(contentsOf: file), let t = try? decoder.decode(TrashedTake.self, from: data) {
                    bin.append(t)
                }
            }
        }
        trash = bin.sorted { $0.trashedAt > $1.trashedAt }

        if let data = try? Data(contentsOf: profileURL), let p = try? decoder.decode(Profile.self, from: data) {
            profile = p
        }
    }

    // MARK: Paths

    func folder(for date: String) -> URL {
        let parts = date.split(separator: "-")
        let y = parts.count > 0 ? String(parts[0]) : "0000"
        let m = parts.count > 1 ? String(parts[1]) : "00"
        return diaryDir.appendingPathComponent(y, isDirectory: true)
            .appendingPathComponent(m, isDirectory: true)
            .appendingPathComponent(date, isDirectory: true)
    }

    func url(_ file: String, on date: String) -> URL { folder(for: date).appendingPathComponent(file) }
    func trashFolder(_ id: UUID) -> URL { trashDir.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// Pages she sees in her diary, newest first.
    var childPages: [Page] {
        pages.values.filter { !$0.isEmpty }.sorted { $0.date > $1.date }
    }

    // MARK: Takes

    /// Where the next take of a day goes: ses-<n>.m4a, n one past any take or audio file already there.
    func nextTakeURL(on date: String) -> (url: URL, seq: Int) {
        try? fm.createDirectory(at: folder(for: date), withIntermediateDirectories: true)
        let seq = highestSeq(on: date) + 1
        return (url("ses-\(seq).m4a", on: date), seq)
    }

    private func highestSeq(on date: String) -> Int {
        var top = pages[date]?.recordings.map(\.seq).max() ?? 0
        if let files = try? fm.contentsOfDirectory(atPath: folder(for: date).path) {
            for f in files { if let n = Self.seq(ofFile: f) { top = max(top, n) } }
        }
        return top
    }

    nonisolated static func seq(ofFile name: String) -> Int? {
        guard name.hasPrefix("ses-") else { return nil }
        let stem = name.dropFirst(4).split(separator: ".").first ?? ""
        return Int(stem)
    }

    @discardableResult
    func addTake(file: String, seq: Int, on date: String, recordedAt: Date, durationMs: Int, levels: [Float]) throws -> Recording {
        let rec = Recording(seq: seq, file: file, recordedAt: recordedAt, durationMs: durationMs, levels: levels)
        var page = pages[date] ?? Page(date: date)
        page.recordings.append(rec)
        page.recordings.sort { $0.seq < $1.seq }
        try save(page)
        return pages[date]?.recordings.first { $0.id == rec.id } ?? rec
    }

    func updateTake(_ id: UUID, on date: String, _ change: (inout Recording) -> Void) {
        guard var page = pages[date], let i = page.recordings.firstIndex(where: { $0.id == id }) else { return }
        change(&page.recordings[i])
        try? save(page)
    }

    /// Changes a page (creating it if needed) and saves it at once.
    func update(_ date: String, _ change: (inout Page) -> Void) {
        var page = pages[date] ?? Page(date: date)
        change(&page)
        try? save(page)
    }

    /// Moves a take to Silinenler. Its page disappears from her diary if nothing else is left on it.
    func trashTake(_ id: UUID, on date: String) throws {
        guard var page = pages[date] else { throw DiaryError.noSuchPage }
        guard let i = page.recordings.firstIndex(where: { $0.id == id }) else { throw DiaryError.noSuchTake }
        let rec = page.recordings[i]
        let item = TrashedTake(fromDate: date, trashedAt: Date(), recording: rec)
        let dir = trashFolder(item.id)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let audio = url(rec.file, on: date)
            if fm.fileExists(atPath: audio.path) {
                try fm.moveItem(at: audio, to: dir.appendingPathComponent(rec.file))
            }
            try write(item, to: dir.appendingPathComponent("take.json"))
        } catch {
            throw DiaryError.io(error.localizedDescription)
        }
        trash.insert(item, at: 0)
        page.recordings.remove(at: i)
        if page.isEmpty {
            removePageFiles(date)
        } else {
            try save(page)
        }
    }

    /// Puts a trashed take back on its day, after any takes recorded since.
    func restore(_ trashID: UUID) throws {
        guard let item = trash.first(where: { $0.id == trashID }) else { throw DiaryError.noSuchTake }
        let date = item.fromDate
        let next = nextTakeURL(on: date)
        var rec = item.recording
        let ext = (rec.file as NSString).pathExtension.isEmpty ? "m4a" : (rec.file as NSString).pathExtension
        let newFile = "ses-\(next.seq).\(ext)"
        let src = trashFolder(trashID).appendingPathComponent(rec.file)
        do {
            if fm.fileExists(atPath: src.path) {
                try fm.moveItem(at: src, to: url(newFile, on: date))
            }
        } catch {
            throw DiaryError.io(error.localizedDescription)
        }
        rec.seq = next.seq
        rec.file = newFile
        var page = pages[date] ?? Page(date: date)
        page.recordings.append(rec)
        page.recordings.sort { $0.seq < $1.seq }
        try save(page)
        try? fm.removeItem(at: trashFolder(trashID))
        trash.removeAll { $0.id == trashID }
    }

    /// Deletes a trashed take for good.
    func purge(_ trashID: UUID) throws {
        do {
            if fm.fileExists(atPath: trashFolder(trashID).path) { try fm.removeItem(at: trashFolder(trashID)) }
        } catch {
            throw DiaryError.io(error.localizedDescription)
        }
        trash.removeAll { $0.id == trashID }
    }

    // MARK: Pages

    func movePage(from: String, to: String) throws {
        guard from != to else { return }
        guard var page = pages[from] else { throw DiaryError.noSuchPage }
        if let there = pages[to], !there.isEmpty { throw DiaryError.dateTaken }
        let src = folder(for: from), dst = folder(for: to)
        do {
            if fm.fileExists(atPath: dst.path) {
                // Only an empty leftover can be here; anything with content was refused above.
                let leftovers = (try? fm.contentsOfDirectory(atPath: dst.path)) ?? []
                guard leftovers.allSatisfy({ $0 == "page.json" || $0 == ".DS_Store" }) else { throw DiaryError.dateTaken }
                try fm.removeItem(at: dst)
            }
            try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: src, to: dst)
        } catch let e as DiaryError {
            throw e
        } catch {
            throw DiaryError.io(error.localizedDescription)
        }
        pages[from] = nil
        page.date = to
        try save(page)
        onChange?(from)
    }

    /// Moves the whole day folder to the macOS Trash (recoverable from Finder).
    func deletePage(_ date: String) throws {
        let dir = folder(for: date)
        if fm.fileExists(atPath: dir.path) {
            do {
                guard systemTrash else { throw DiaryError.noSuchPage }
                try fm.trashItem(at: dir, resultingItemURL: nil)
            } catch {
                let aside = trashDir.appendingPathComponent("pages", isDirectory: true)
                    .appendingPathComponent("\(date)-\(UUID().uuidString)", isDirectory: true)
                do {
                    try fm.createDirectory(at: aside.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.moveItem(at: dir, to: aside)
                } catch {
                    throw DiaryError.io(error.localizedDescription)
                }
            }
        }
        pages[date] = nil
        onChange?(date)
    }

    // MARK: Transcription bookkeeping

    func pendingTranscriptions() -> [(date: String, id: UUID)] {
        pages.values.flatMap { page in
            page.recordings.filter { $0.textStatus == .pending }.map { (page.date, $0) }
        }
        .sorted { $0.1.recordedAt < $1.1.recordedAt }
        .map { (date: $0.0, id: $0.1.id) }
    }

    /// Audio that reached a day folder without being recorded in page.json (a crash mid-take)
    /// is added back as a take, so nothing she said is lost.
    func recoverOrphans() {
        guard let e = fm.enumerator(at: diaryDir, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        var dayFolders: [URL] = []
        for case let url as URL in e {
            let name = url.lastPathComponent
            if name.count == 10, DayKey.date(from: name) != nil,
               (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                dayFolders.append(url)
            }
        }
        for dir in dayFolders {
            let date = dir.lastPathComponent
            var known = Set(pages[date]?.recordings.map(\.file) ?? [])
            // A take recorded when the app was killed is still the raw .caf: make it an .m4a first.
            for f in ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []) where f.hasPrefix("ses-") && f.hasSuffix(".caf") {
                let caf = dir.appendingPathComponent(f)
                let m4a = caf.deletingPathExtension().appendingPathExtension("m4a")
                guard !known.contains(f), !fm.fileExists(atPath: m4a.path) else { continue }
                if (try? AudioFiles.finalize(caf, to: m4a)) != nil, known.contains(m4a.lastPathComponent) {
                    known.remove(m4a.lastPathComponent)
                }
            }
            let files = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).sorted()
            for f in files where Self.seq(ofFile: f) != nil && !known.contains(f) {
                let fileURL = dir.appendingPathComponent(f)
                let size = (try? fm.attributesOfItem(atPath: fileURL.path)[.size] as? Int) ?? 0
                guard size > 0 else { continue }
                let created = (try? fm.attributesOfItem(atPath: fileURL.path)[.creationDate] as? Date) ?? Date()
                try? addTake(file: f, seq: Self.seq(ofFile: f)!, on: date, recordedAt: created,
                             durationMs: Self.durationMs(of: fileURL), levels: [])
            }
        }
    }

    nonisolated static func durationMs(of url: URL) -> Int {
        guard let file = try? AVAudioFile(forReading: url), file.fileFormat.sampleRate > 0 else { return 0 }
        return Int(Double(file.length) / file.fileFormat.sampleRate * 1000)
    }

    // MARK: Saving

    func save(_ page: Page) throws {
        var page = page
        page.modified = Date()
        do {
            try fm.createDirectory(at: folder(for: page.date), withIntermediateDirectories: true)
            let data = try encoder.encode(page)
            try data.write(to: folder(for: page.date).appendingPathComponent("page.json"), options: .atomic)
            // Keep in memory exactly what is on disk (ISO-8601 drops fractions of a second).
            page = try decoder.decode(Page.self, from: data)
        } catch {
            throw DiaryError.io(error.localizedDescription)
        }
        pages[page.date] = page
        onChange?(page.date)
    }

    private func removePageFiles(_ date: String) {
        let dir = folder(for: date)
        try? fm.removeItem(at: dir.appendingPathComponent("page.json"))
        if let rest = try? fm.contentsOfDirectory(atPath: dir.path), rest.allSatisfy({ $0 == ".DS_Store" }) {
            try? fm.removeItem(at: dir)
        }
        pages[date] = nil
        onChange?(date)
    }

    private func saveProfile() {
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        try? write(profile, to: profileURL)
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
