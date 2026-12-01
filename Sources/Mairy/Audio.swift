import Foundation
import AVFoundation
import Observation

/// How long one take may run. No silence auto-stop: children pause to think.
enum TakeLimit {
    static let warnAt: TimeInterval = 270
    static let stopAt: TimeInterval = 300

    enum Phase { case normal, warning, stop }

    static func phase(_ elapsed: TimeInterval) -> Phase {
        if elapsed >= stopAt { return .stop }
        if elapsed >= warnAt { return .warning }
        return .normal
    }
}

/// A take that has stopped recording, ready to be filed on its day.
struct FinishedTake {
    let url: URL
    let seq: Int
    let day: String       // the day the take *started*, even if it ran past midnight
    let started: Date
    let duration: TimeInterval
    let levels: [Float]
}

/// Records her voice straight into the day's folder, so a take is on disk from the first second:
/// PCM into ses-N.caf while recording (readable even after a crash), AAC ses-N.m4a once it ends.
@MainActor
@Observable
final class Recorder: NSObject {
    enum State { case idle, recording, paused }

    private(set) var state: State = .idle
    private(set) var elapsed: TimeInterval = 0
    /// Current loudness 0…1, for the ring that follows her voice.
    private(set) var level: Float = 0
    private(set) var levels: [Float] = []
    var lastError: String?
    /// Called once when a take reaches TakeLimit.stopAt.
    @ObservationIgnored var onLimitReached: (() -> Void)?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored private var seq = 0
    @ObservationIgnored private var day: String?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var tick = 0
    @ObservationIgnored private var limitFired = false

    var isActive: Bool { state != .idle }
    var phase: TakeLimit.Phase { TakeLimit.phase(elapsed) }

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    static var permissionDenied: Bool {
        let s = AVCaptureDevice.authorizationStatus(for: .audio)
        return s == .denied || s == .restricted
    }

    /// Starts recording into `url`. Returns false if the microphone could not be used.
    func start(into url: URL, seq: Int, day: String) async -> Bool {
        guard state == .idle else { return false }
        guard await Self.requestPermission() else { return false }
        guard state == .idle else { return false } // a second tap while the permission prompt was up
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let r = try AVAudioRecorder(url: Self.rawURL(for: url), settings: AudioFiles.recordingSettings)
            r.isMeteringEnabled = true
            guard r.record() else { lastError = "Kayıt başlatılamadı."; return false }
            recorder = r
            self.url = url
            self.seq = seq
            self.day = day
            startedAt = Date()
            levels = []
            elapsed = 0
            level = 0
            limitFired = false
            state = .recording
            startTimer()
            return true
        } catch {
            lastError = "Kayıt başlatılamadı: \(error.localizedDescription)"
            return false
        }
    }

    func pause() {
        guard state == .recording else { return }
        recorder?.pause(); state = .paused
        level = 0
        timer?.invalidate(); timer = nil
    }

    func resume() {
        guard state == .paused else { return }
        recorder?.record(); state = .recording
        startTimer()
    }

    func togglePause() { state == .paused ? resume() : pause() }

    /// The file a take is recorded into: ses-N.caf beside its final ses-N.m4a.
    static func rawURL(for url: URL) -> URL { url.deletingPathExtension().appendingPathExtension("caf") }

    /// Stops and returns the take, converted to .m4a (kept as .caf if conversion fails).
    /// Under half a second counts as nothing: the file is removed and nil returned.
    func finish() -> FinishedTake? {
        guard let r = recorder, let url, let day, let started = startedAt else { reset(); return nil }
        let duration = max(r.currentTime, elapsed)
        r.stop()
        let raw = Self.rawURL(for: url)
        let kept = levels
        reset()
        if duration < 0.5 {
            try? FileManager.default.removeItem(at: raw)
            return nil
        }
        var final = url
        do { try AudioFiles.finalize(raw, to: url) } catch { final = raw }
        return FinishedTake(url: final, seq: seq, day: day, started: started, duration: duration, levels: kept)
    }

    /// Stops and removes the file. Only for a take that was never filed in page.json.
    func discard() {
        recorder?.stop()
        if let url { try? FileManager.default.removeItem(at: Self.rawURL(for: url)) }
        reset()
    }

    /// Snapshot tour only: shows the recording screen without a microphone.
    func previewForSnapshot(elapsed: TimeInterval, level: Float) {
        state = .recording
        self.elapsed = elapsed
        self.level = level
    }

    func endPreview() {
        if recorder == nil { reset() }
    }

    private func reset() {
        timer?.invalidate(); timer = nil
        recorder = nil; url = nil; day = nil; startedAt = nil
        state = .idle
        elapsed = 0
        level = 0
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        t.tolerance = 0.01
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func sample() {
        guard let r = recorder, state == .recording else { return }
        r.updateMeters()
        elapsed = r.currentTime
        let db = r.averagePower(forChannel: 0)
        let now = max(0, min(1, (db + 50) / 50))
        level = level * 0.6 + now * 0.4
        tick += 1
        if tick % 2 == 0 { levels.append(now) }
        if TakeLimit.phase(elapsed) == .stop, !limitFired {
            limitFired = true
            onLimitReached?()
        }
    }
}

/// Plays her voice: one take, or a whole page's takes back to back.
@MainActor
@Observable
final class Player: NSObject, AVAudioPlayerDelegate {
    /// What is playing: a take's id string, or a page's date for a whole page.
    private(set) var playingKey: String?
    /// 0…1 across everything queued under `playingKey`.
    private(set) var progress: Double = 0
    private(set) var isPlaying = false

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var queue: [URL] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var durations: [TimeInterval] = []

    func isPlaying(_ key: String) -> Bool { playingKey == key && isPlaying }

    /// Plays `urls` in order under `key`; the same key again pauses or resumes.
    func toggle(_ key: String, urls: [URL]) {
        if playingKey == key, let p = player {
            if p.isPlaying {
                p.pause(); isPlaying = false
                timer?.invalidate(); timer = nil
            } else {
                p.play(); isPlaying = true
                startProgressTimer()
            }
            return
        }
        stop()
        let playable = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !playable.isEmpty else { return }
        queue = playable
        durations = playable.map { (try? AVAudioPlayer(contentsOf: $0))?.duration ?? 0 }
        index = 0
        playingKey = key
        playCurrent()
    }

    private func playCurrent() {
        // A file that won't open (damaged) is skipped, so the rest of the page still plays.
        while index < queue.count, (try? AVAudioPlayer(contentsOf: queue[index])) == nil { index += 1 }
        guard index < queue.count, let p = try? AVAudioPlayer(contentsOf: queue[index]) else { stop(); return }
        p.delegate = self
        p.play()
        player = p
        isPlaying = true
        startProgressTimer()
    }

    private func startProgressTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateProgress() }
        }
        t.tolerance = 0.02
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func updateProgress() {
        guard let p = player else { return }
        let total = durations.reduce(0, +)
        guard total > 0 else { return }
        let done = durations.prefix(index).reduce(0, +)
        progress = min(1, (done + p.currentTime) / total)
    }

    func stop() {
        player?.stop(); player = nil
        timer?.invalidate(); timer = nil
        playingKey = nil; progress = 0; isPlaying = false
        queue = []; durations = []; index = 0
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.index += 1
            if self.index < self.queue.count { self.playCurrent() } else { self.stop() }
        }
    }
}

extension Array where Element == Float {
    /// Resamples loudness levels to `count` bars (the loudest in each slice).
    func bars(_ count: Int) -> [Float] {
        guard !isEmpty else { return Swift.Array(repeating: 0.15, count: count) }
        var out: [Float] = []
        for i in 0..<count {
            let a = Int(Double(i) / Double(count) * Double(self.count))
            let b = Swift.max(a + 1, Int(Double(i + 1) / Double(count) * Double(self.count)))
            let slice = self[Swift.min(a, self.count - 1)..<Swift.min(b, self.count)]
            out.append(slice.max() ?? 0)
        }
        return out
    }
}
