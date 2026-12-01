import XCTest
import AVFoundation
@testable import Mairy

/// Tests added for the final review's findings.
@MainActor
final class CrashRecoveryTests: StoreTestCase {
    /// Kept alive so the writer never closes its file, as after a crash.
    static var leaked: [AVAudioFile] = []

    func testCrashMidTakeIsRecoveredAsPlayableAudio() throws {
        // What the recorder writes while recording: 16-bit LPCM in ses-1.caf, never finalised.
        let date = "2026-11-29"
        let caf = store.nextTakeURL(on: date).url.deletingPathExtension().appendingPathExtension("caf")
        let fmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44_100, channels: 1, interleaved: true)!
        let file = try AVAudioFile(forWriting: caf, settings: fmt.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44_100 * 2)!
        buf.frameLength = 44_100 * 2
        for i in 0..<Int(buf.frameLength) { buf.floatChannelData![0][i] = Float(sin(Double(i) * 0.05)) * 0.3 }
        try file.write(from: buf)
        Self.leaked.append(file)

        store.reload()
        store.recoverOrphans()
        let rec = try XCTUnwrap(store.pages[date]?.recordings.first)
        XCTAssertEqual(rec.file, "ses-1.m4a")
        XCTAssertGreaterThan(rec.durationMs, 1500)
        let out = try AVAudioFile(forReading: store.url(rec.file, on: date))
        XCTAssertGreaterThan(out.length, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: caf.path), "the raw recording is removed once converted")
    }

    func testFinalizeConvertsToAAC() throws {
        let caf = root.appendingPathComponent("t.caf")
        let fmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44_100, channels: 1, interleaved: true)!
        do {
            let file = try AVAudioFile(forWriting: caf, settings: fmt.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 22_050)!
            buf.frameLength = 22_050
            try file.write(from: buf)
        }
        let m4a = root.appendingPathComponent("t.m4a")
        try AudioFiles.finalize(caf, to: m4a)
        let out = try AVAudioFile(forReading: m4a)
        XCTAssertEqual(out.fileFormat.settings[AVFormatIDKey] as? UInt32, kAudioFormatMPEG4AAC)
        XCTAssertFalse(FileManager.default.fileExists(atPath: caf.path))
    }

    func testPlayerSkipsUnreadableFile() throws {
        let bad = root.appendingPathComponent("ses-1.m4a")
        try Data("not audio".utf8).write(to: bad)
        let good = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Samples/voice-1.m4a")
        let player = Player()
        player.toggle("page", urls: [bad, good])
        XCTAssertEqual(player.playingKey, "page")
        XCTAssertTrue(player.isPlaying)
        player.stop()
    }
}

@MainActor
final class DecodeTests: StoreTestCase {
    func testOlderOrHandEditedPageJSONStillLoads() throws {
        let json = #"{"date":"2026-11-28","title":"Kırmızı balon","recordings":[{"seq":1,"file":"ses-1.m4a","recordedAt":"2026-11-28T15:00:00Z","durationMs":1000}]}"#
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let page = try dec.decode(Page.self, from: Data(json.utf8))
        XCTAssertEqual(page.title, "Kırmızı balon")
        XCTAssertEqual(page.recordings.first?.textStatus, .pending)
        XCTAssertEqual(page.parentNote, "")
    }

    func testUnreadablePageIsKeptNotOverwritten() throws {
        let date = "2026-11-28"
        try addFakeTake(on: date)
        let pageURL = store.url("page.json", on: date)
        let garbage = Data("{ this is not json".utf8)
        try garbage.write(to: pageURL)
        store.reload()
        store.recoverOrphans()
        let kept = try FileManager.default.contentsOfDirectory(atPath: store.folder(for: date).path)
            .filter { $0.hasPrefix("page.json.unreadable") }
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(try Data(contentsOf: store.url(try XCTUnwrap(kept.first), on: date)), garbage)
        XCTAssertEqual(store.pages[date]?.recordings.count, 1, "her voice is still on the page")
    }
}

@MainActor
final class TranscriberQueueTests: StoreTestCase {
    func makeModel(in dir: URL, variant: String) throws {
        let f = dir.appendingPathComponent(variant)
        for name in ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc"] {
            try FileManager.default.createDirectory(at: f.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        try Data().write(to: f.appendingPathComponent("tokenizer.json"))
        try Data().write(to: f.appendingPathComponent(ModelDownloader.completeMarker))
    }

    func waitFor(_ cond: @escaping () -> Bool) async {
        for _ in 0..<200 where !cond() { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func testTakeRecordedDuringDownloadIsTranscribedWhenModelArrives() async throws {
        let models = root.appendingPathComponent("Models")
        let t = Transcriber(defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!, modelsDir: models)
        t.store = store
        t.makeRecognizer = { _ in { _ in "kedi kaçtı" } }
        t.enabledWithoutStarting = true
        let take = try addFakeTake(on: "2026-11-28")
        t.enqueue("2026-11-28", take.id)            // no model yet: waits
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(store.pages["2026-11-28"]?.recordings.first?.textStatus, .pending)
        try makeModel(in: models, variant: t.choice.variant)
        t.enqueueBacklog()                          // what prepare() does once the download finishes
        await waitFor { self.store.pages["2026-11-28"]?.recordings.first?.textStatus == .done }
        XCTAssertEqual(store.pages["2026-11-28"]?.recordings.first?.machineText, "kedi kaçtı")
    }

    func testRetryAfterLoadFailureWorks() async throws {
        let models = root.appendingPathComponent("Models")
        let t = Transcriber(defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!, modelsDir: models)
        try makeModel(in: models, variant: t.choice.variant)
        t.store = store
        var attempts = 0
        t.makeRecognizer = { _ in
            attempts += 1
            if attempts == 1 { throw DiaryError.io("load failed") }
            return { _ in "parka gittik" }
        }
        t.enabledWithoutStarting = true
        let take = try addFakeTake(on: "2026-11-28")
        t.enqueue("2026-11-28", take.id)
        await waitFor { if case .failed = t.state { return true }; return false }
        t.retry(date: "2026-11-28", id: take.id)
        await waitFor { self.store.pages["2026-11-28"]?.recordings.first?.textStatus == .done }
        XCTAssertEqual(store.pages["2026-11-28"]?.recordings.first?.machineText, "parka gittik")
    }
}

@MainActor
final class LockActivityTests: StoreTestCase {
    func testEditingAPageKeepsTheParentSideOpen() throws {
        let app = AppModel(store: store, defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!)
        app.lock.unlock(at: Date().addingTimeInterval(-590)) // 10 s left
        app.parent = .page("2026-11-28")
        store.update("2026-11-28") { $0.correctedText = "Parka gittik." }
        XCTAssertTrue(app.lock.isUnlocked(at: Date().addingTimeInterval(300)))
    }
}

@MainActor
final class FeedbackTests: StoreTestCase {
    func testOnlyTodaysPageOffersAnotherTake() {
        let app = AppModel(store: store, defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!)
        XCTAssertTrue(app.canTellMore(on: app.todayKey))
        XCTAssertFalse(app.canTellMore(on: DayKey.adding(days: -1, to: app.todayKey)))
    }

    func testPendingLabelSaysWhenTheModelIsStillBeingPrepared() {
        let t = Transcriber(defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!,
                            modelsDir: root.appendingPathComponent("Models"))
        XCTAssertEqual(t.pendingLabel, "Sesi yazıya dökme kapalı.")
        t.enabledWithoutStarting = true   // no model on disk yet
        XCTAssertEqual(t.pendingLabel, "Model indiriliyor; bitince yazıya dökülecek.")
    }
}
