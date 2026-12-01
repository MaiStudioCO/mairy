import Foundation
import AVFoundation

/// Development aid: with `MAIRY_DATA_DIR` (a throwaway folder) and `MAIRY_SAMPLES=<repo>/Samples`,
/// an empty diary is filled with fictional pages — for screenshots and trying things out.
/// Never real diary content.
enum SampleData {
    private static let sentences = [
        "Bugün babamla parka gittik. Çok yaprak vardı, ben sarı olanları topladım.",
        "Sonra bir kedi gördük ama kedi bizden kaçtı.",
        "Balonum vardı, kırmızı. Rüzgâr geldi ve balon gökyüzüne gitti.",
        "Anneannemle kurabiye yaptık, yıldız olanlar benimdi.",
        "Denizde taş topladık, bir tanesi kalp gibiydi.",
        "Okulda saklambaç oynadık ama ben bulundum.",
    ]

    @MainActor
    static func installIfRequested(_ store: DiaryStore) {
        let env = ProcessInfo.processInfo.environment
        guard let samples = env["MAIRY_SAMPLES"], !samples.isEmpty,
              let data = env["MAIRY_DATA_DIR"], !data.isEmpty, store.pages.isEmpty else { return }
        install(into: store, from: URL(fileURLWithPath: samples, isDirectory: true))
    }

    @MainActor
    static func install(into store: DiaryStore, from dir: URL) {
        let today = DayKey.today
        func day(_ n: Int) -> String { DayKey.adding(days: -n, to: today) }

        // (days ago, picture, voices, title, pending?)
        let plan: [(Int, String?, [Int], String, Bool)] = [
            (3, "park", [1, 2], "Parkta sarı yapraklar", false),
            (7, "balloon", [3], "Kırmızı balon uçtu", false),
            (12, "cookies", [4], "Anneannemle kurabiye", false),
            (19, nil, [6], "", true),
            (31, "sea", [5], "Denizde taş topladık", false),
            (40, "teddy", [1], "Ayıcıkla park", false),
            (52, "garden", [2], "Bahçede kedi", false),
        ]
        for (ago, picture, voices, title, pending) in plan {
            let date = day(ago)
            var minute = 0
            for v in voices {
                guard let rec = addVoice(v, on: date, store: store, from: dir, minute: minute) else { continue }
                minute += 3
                if !pending {
                    store.updateTake(rec.id, on: date) {
                        $0.machineText = sentences[v - 1]
                        $0.textLanguage = "tr"
                        $0.textStatus = .done
                    }
                }
            }
            if let picture { try? store.setPicture(from: dir.appendingPathComponent("sample-\(picture).jpg"), on: date) }
            store.update(date) { $0.title = title }
        }
        store.update(day(3)) {
            $0.correctedText = "Bugün babamla parka gittik. Çok yaprak vardı, ben sarı olanları topladım. Sonra bir kedi gördük ama kedi bizden kaçtı."
        }
        store.update(day(12)) { $0.parentNote = "Hayalî örnek not: kurabiyeler yıldız biçimindeydi." }
        // One take moved to Silinenler.
        if let extra = addVoice(4, on: day(7), store: store, from: dir, minute: 9) {
            try? store.trashTake(extra.id, on: day(7))
        }
        store.profile = Profile(name: "Mavi",
                                birthDate: Calendar.current.date(byAdding: DateComponents(year: -4, month: -3), to: Date()))
    }

    /// Copies Samples/voice-N.m4a as the next take of a day, with loudness levels read from the audio.
    @MainActor
    @discardableResult
    static func addVoice(_ n: Int, on date: String, store: DiaryStore, from dir: URL, minute: Int) -> Recording? {
        let src = dir.appendingPathComponent("voice-\(n).m4a")
        let next = store.nextTakeURL(on: date)
        guard (try? FileManager.default.copyItem(at: src, to: next.url)) != nil else { return nil }
        let started = (DayKey.date(from: date) ?? Date()).addingTimeInterval(TimeInterval(18 * 3600 + 40 * 60 + minute * 60))
        return try? store.addTake(file: next.url.lastPathComponent, seq: next.seq, on: date, recordedAt: started,
                                  durationMs: DiaryStore.durationMs(of: next.url), levels: levels(of: next.url))
    }

    /// One loudness value (0…1) per 0.1 s, like the recorder keeps.
    static func levels(of url: URL) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buf)) != nil, let ch = buf.floatChannelData?[0] else { return [] }
        let step = max(1, Int(file.processingFormat.sampleRate / 10))
        var out: [Float] = []
        var i = 0
        let n = Int(buf.frameLength)
        while i < n {
            let end = min(n, i + step)
            var sum: Float = 0
            for j in i..<end { sum += ch[j] * ch[j] }
            let rms = sqrt(sum / Float(end - i))
            let db = 20 * log10(max(rms, 1e-6))
            out.append(max(0, min(1, (db + 50) / 50)))
            i = end
        }
        return out
    }
}
