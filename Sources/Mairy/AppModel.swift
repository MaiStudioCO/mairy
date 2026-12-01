import SwiftUI
import AppKit
import Observation
import UniformTypeIdentifiers

/// Her side of the app.
enum ChildRoute: Equatable {
    case today
    case recording
    case listen(date: String, id: UUID)
    case saved(date: String)
    case page(String)
    case library
}

/// The grown-ups' side (behind Touch ID).
enum ParentRoute: Equatable {
    case pages
    case page(String)
    case trash
    case settings
}

enum BackupFrequency: String, CaseIterable {
    case weekly, daily, manual
    var label: String {
        switch self {
        case .weekly: return "Her hafta"
        case .daily: return "Her gün"
        case .manual: return "Yalnızca ben isteyince"
        }
    }
    var interval: TimeInterval? {
        switch self {
        case .weekly: return 7 * 86_400
        case .daily: return 86_400
        case .manual: return nil
        }
    }
}

enum PasswordPrompt: Identifiable {
    case newBackupPassword
    case restore(URL)
    var id: String {
        switch self {
        case .newBackupPassword: return "new"
        case .restore(let u): return "restore-" + u.path
        }
    }
}

@MainActor
@Observable
final class AppModel {
    /// The running app's model, for the app delegate's quit handling.
    @ObservationIgnored static weak var shared: AppModel?

    let store: DiaryStore
    let recorder = Recorder()
    let player = Player()
    let transcriber: Transcriber
    let updater = Updater()

    var child: ChildRoute = .today
    /// Non-nil while the grown-ups' side is showing.
    var parent: ParentRoute?
    var lock = ParentLock()
    private(set) var todayKey: String = DayKey.today

    var message: String?
    var micDenied = false
    var passwordPrompt: PasswordPrompt?
    var includeNotesInExport = false

    // Backups (as in Hibi)
    var backupRunning = false
    var backupError: String?
    var backupFolderPath: String? { didSet { d.set(backupFolderPath, forKey: "backupFolder") } }
    var backupFrequency: BackupFrequency { didSet { d.set(backupFrequency.rawValue, forKey: "backupFrequency") } }
    var lastBackup: Date? { didSet { d.set(lastBackup, forKey: "lastBackup") } }

    @ObservationIgnored private let d: UserDefaults
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var activityMonitor: Any?

    init(store: DiaryStore? = nil, defaults: UserDefaults = .standard) {
        let store = store ?? DiaryStore()
        self.store = store
        self.d = defaults
        transcriber = Transcriber(defaults: defaults)
        backupFolderPath = defaults.string(forKey: "backupFolder")
        backupFrequency = BackupFrequency(rawValue: defaults.string(forKey: "backupFrequency") ?? "") ?? .weekly
        lastBackup = defaults.object(forKey: "lastBackup") as? Date

        store.recoverOrphans()
        transcriber.store = store
        // Typing a title, correction or note keeps the grown-ups' side open.
        store.onChange = { [weak self] _ in
            guard let self, self.parent != nil else { return }
            self.noteActivity()
        }
        recorder.onLimitReached = { [weak self] in self?.finishTake() }
        micDenied = Recorder.permissionDenied
    }

    /// Timers, update check, transcription: only for the real app, not for tests.
    func launch() {
        Self.shared = self
        if transcriber.enabled { transcriber.start() }
        updater.checkIfDue()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.everyHalfMinute() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        ticker = t
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshToday() }
        }
        runScheduledBackupIfDue()
    }

    private func everyHalfMinute() {
        refreshToday()
        if parent != nil, !lock.isUnlocked(at: Date()) { backToChild() }
        updater.checkIfDue()
        runScheduledBackupIfDue()
    }

    func refreshToday() {
        let now = DayKey.today
        guard now != todayKey else { return }
        todayKey = now
        if child == .today { child = .today }
    }

    // MARK: Her side

    /// Today's page, if she has told anything today.
    var todayPage: Page? {
        guard let p = store.pages[todayKey], !p.recordings.isEmpty else { return nil }
        return p
    }

    func age(on date: String) -> Int? {
        store.profile.birthDate.flatMap { DayKey.ageYears(birth: $0, on: date) }
    }

    func startTake() async {
        guard !recorder.isActive else { return }
        player.stop()
        let day = todayKey
        let next = store.nextTakeURL(on: day)
        if await recorder.start(into: next.url, seq: next.seq, day: day) {
            micDenied = false
            child = .recording
        } else {
            micDenied = Recorder.permissionDenied
            if !micDenied, let e = recorder.lastError { message = e }
        }
    }

    /// BİTİR (or the five-minute limit): file the take, then let her listen.
    func finishTake() {
        guard recorder.isActive else { return }
        guard let take = recorder.finish() else { child = .today; return }
        do {
            let rec = try addFinished(take)
            child = .listen(date: take.day, id: rec.id)
        } catch {
            message = error.localizedDescription
            child = .today
        }
    }

    /// VAZGEÇ: the take still goes to Silinenler, never straight to nothing.
    func cancelTake() {
        if let take = recorder.finish() { fileCancelled(take) }
        child = .today
    }

    func fileCancelled(_ take: FinishedTake) {
        do {
            let rec = try file(take, transcribe: false)
            try store.trashTake(rec.id, on: take.day)
        } catch {
            message = error.localizedDescription
        }
    }

    /// Records a finished take on the day it started, and queues it for Whisper.
    @discardableResult
    func addFinished(_ take: FinishedTake) throws -> Recording {
        try file(take, transcribe: true)
    }

    private func file(_ take: FinishedTake, transcribe: Bool) throws -> Recording {
        let rec = try store.addTake(file: take.url.lastPathComponent, seq: take.seq, on: take.day,
                                    recordedAt: take.started, durationMs: Int((take.duration * 1000).rounded()),
                                    levels: take.levels)
        if transcribe { transcriber.enqueue(take.day, rec.id) }
        return rec
    }

    /// "Bu kaydı sil" on the listen screen.
    func trashFromListen(date: String, id: UUID) {
        player.stop()
        try? store.trashTake(id, on: date)
        child = .today
    }

    func finishRecordingForQuit() {
        guard recorder.isActive, let take = recorder.finish() else { return }
        _ = try? addFinished(take)
    }

    /// More takes can be added to today's page only.
    func canTellMore(on date: String) -> Bool { date == todayKey }

    func openPage(_ date: String) {
        player.stop()
        child = .page(date)
    }

    // MARK: Grown-ups' side

    func openParent() async {
        guard parent == nil else { return }
        if recorder.isActive { return }
        guard await ParentAuth.authenticate() else { return }
        unlockParent()
    }

    /// Opens the grown-ups' side on the page she is looking at, if any.
    func unlockParent() {
        lock.unlock(at: Date())
        startActivityMonitor()
        player.stop()
        if case .page(let date) = child { parent = .page(date) } else { parent = .pages }
    }

    func backToChild() {
        lock.lock()
        player.stop()
        passwordPrompt = nil
        parent = nil
        if let m = activityMonitor { NSEvent.removeMonitor(m); activityMonitor = nil }
    }

    /// Any key, click or scroll while the grown-ups' side is open counts as activity
    /// (text fields swallow these before SwiftUI's own handlers see them).
    private func startActivityMonitor() {
        guard activityMonitor == nil else { return }
        activityMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .scrollWheel]) { [weak self] e in
            MainActor.assumeIsolated { self?.noteActivity() }
            return e
        }
    }

    /// Shows a page as she sees it.
    func showToChild(_ date: String) {
        backToChild()
        child = store.pages[date].map { $0.isEmpty ? .library : .page(date) } ?? .library
    }

    func noteActivity() { lock.touch(at: Date()) }

    func choosePicture(for date: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = "Bu sayfa için bir fotoğraf ya da çizim seçin."
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { self?.setPicture(url, on: date) }
        }
    }

    func setPicture(_ url: URL, on date: String) {
        do { try store.setPicture(from: url, on: date) } catch { message = error.localizedDescription }
    }

    func exportDiary() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "Mairy-\(todayKey).zip"
        panel.message = "Tüm günlük tek bir .zip dosyası olarak kaydedilecek."
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                do {
                    try Exporter.export(store: self.store, includeNotes: self.includeNotesInExport, to: url)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } catch {
                    self.message = error.localizedDescription
                }
            }
        }
    }

    // MARK: Backup

    var backupFolder: URL? { backupFolderPath.map { URL(fileURLWithPath: $0, isDirectory: true) } }

    func chooseBackupFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Bu klasörü kullan"
        panel.message = "Mairy şifreli yedekleri nereye kaydetsin? Harici bir disk iyi bir yer."
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { self?.backupFolderPath = url.path }
        }
    }

    func backupNow() {
        guard backupFolder != nil else { chooseBackupFolder(); return }
        if let pw = BackupKeychain.load() {
            performBackup(password: pw)
        } else {
            passwordPrompt = .newBackupPassword
        }
    }

    func setBackupPassword(_ pw: String) {
        BackupKeychain.save(pw)
        performBackup(password: pw)
    }

    private func runScheduledBackupIfDue() {
        guard !backupRunning, let interval = backupFrequency.interval, let folder = backupFolder,
              FileManager.default.fileExists(atPath: folder.path), BackupKeychain.exists else { return }
        if let last = lastBackup, Date().timeIntervalSince(last) < interval { return }
        guard let pw = BackupKeychain.load() else { return }
        performBackup(password: pw, quiet: true)
    }

    private func performBackup(password: String, quiet: Bool = false) {
        guard let folder = backupFolder, !backupRunning else { return }
        backupRunning = true
        backupError = nil
        let diary = store.diaryDir
        Task.detached(priority: .utility) {
            let result = Result { try Backup.create(diary: diary, folder: folder, password: password) }
            await MainActor.run {
                self.backupRunning = false
                switch result {
                case .success: self.lastBackup = Date()
                case .failure(let e):
                    self.backupError = e.localizedDescription
                    if !quiet { self.message = e.localizedDescription }
                }
            }
        }
    }

    func restoreFromBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: Backup.fileExtension) ?? .data]
        panel.directoryURL = backupFolder
        panel.message = "Geri yüklenecek Mairy yedeğini seçin."
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { self?.passwordPrompt = .restore(url) }
        }
    }

    func restore(_ file: URL, password: String) {
        player.stop()
        let fm = FileManager.default
        do {
            let restored = try Backup.open(file, password: password)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH.mm"
            let kept = store.root.appendingPathComponent("Diary geri yüklemeden önce \(f.string(from: Date()))", isDirectory: true)
            if fm.fileExists(atPath: store.diaryDir.path) { try fm.moveItem(at: store.diaryDir, to: kept) }
            try fm.moveItem(at: restored, to: store.diaryDir)
            store.reload()
            message = "Geri yüklendi. Önceki günlük “\(kept.lastPathComponent)” klasöründe duruyor."
        } catch {
            message = error.localizedDescription
        }
    }
}
