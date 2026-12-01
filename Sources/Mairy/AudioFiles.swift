import Foundation
import AVFoundation

/// Takes are recorded as plain 16-bit PCM in a .caf file, which stays readable even if the app
/// is killed mid-take (an unfinished AAC .m4a has no index and can't be opened). When the take
/// ends — or at the next launch after a crash — the .caf becomes a compact AAC .m4a.
enum AudioFiles {
    /// Recording format: mono 16-bit PCM, 44.1 kHz (about 5 MB a minute, only while recording).
    static var recordingSettings: [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
         AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
    }

    /// The format takes are kept in.
    static var keepSettings: [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
         AVEncoderBitRateKey: 64_000, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue]
    }

    /// Converts `caf` into AAC at `m4a`, then removes `caf`. On failure the .caf is left as it is.
    static func finalize(_ caf: URL, to m4a: URL) throws {
        let input = try AVAudioFile(forReading: caf)
        let tmp = m4a.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).m4a")
        do {
            let output = try AVAudioFile(forWriting: tmp, settings: keepSettings,
                                         commonFormat: input.processingFormat.commonFormat,
                                         interleaved: input.processingFormat.isInterleaved)
            let chunk: AVAudioFrameCount = 44_100
            guard let buf = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: chunk) else {
                throw DiaryError.io("Ses dönüştürülemedi.")
            }
            while input.framePosition < input.length {
                try input.read(into: buf, frameCount: chunk)
                if buf.frameLength == 0 { break }
                try output.write(from: buf)
            }
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            throw error
        }
        // `output` is closed here (out of scope), so the .m4a is complete before it takes its name.
        if FileManager.default.fileExists(atPath: m4a.path) { try FileManager.default.removeItem(at: m4a) }
        try FileManager.default.moveItem(at: tmp, to: m4a)
        try FileManager.default.removeItem(at: caf)
    }
}
