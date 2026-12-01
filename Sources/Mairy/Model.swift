import Foundation

/// Whisper's progress on one take.
enum TextStatus: String, Codable {
    case pending   // not transcribed yet (or transcription is off)
    case done      // machineText holds the words
    case empty     // Whisper heard no words
    case failed    // transcription threw; the voice is untouched
}

/// One recording ("kayıt") of her voice. The audio file is the record; text is an addition.
struct Recording: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var seq: Int
    var file: String
    var recordedAt: Date
    var durationMs: Int
    var levels: [Float] = []
    var machineText: String?
    var textLanguage: String?
    var textStatus: TextStatus = .pending
}

struct PictureRef: Codable, Equatable {
    var file: String
    var addedAt: Date
}

/// One day of her diary.
struct Page: Codable, Identifiable, Equatable {
    var date: String
    var title: String = ""
    var recordings: [Recording] = []
    var correctedText: String = ""
    var parentNote: String = ""
    var picture: PictureRef?
    var created: Date = Date()
    var modified: Date = Date()

    var id: String { date }

    /// Whisper's words for the whole page, take by take.
    var machineText: String {
        recordings.sorted { $0.seq < $1.seq }
            .compactMap { $0.textStatus == .done ? $0.machineText?.trimmingCharacters(in: .whitespacesAndNewlines) : nil }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// What her page shows: the parent's correction if there is one, else Whisper's words.
    var childText: String {
        let corrected = correctedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return corrected.isEmpty ? machineText : corrected
    }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? DayKey.dayMonth(date) : t
    }

    var hasTitle: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var isEmpty: Bool {
        recordings.isEmpty && picture == nil && !hasTitle
            && parentNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && correctedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var totalDurationMs: Int { recordings.reduce(0) { $0 + $1.durationMs } }
    var hasPendingText: Bool { recordings.contains { $0.textStatus == .pending } }
    var hasUnheardText: Bool { recordings.contains { $0.textStatus == .empty || $0.textStatus == .failed } }
}

struct Profile: Codable, Equatable {
    var name: String = ""
    var birthDate: Date?
}

/// A take moved to "Silinenler". Nothing the child does deletes for good.
struct TrashedTake: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var fromDate: String
    var trashedAt: Date
    var recording: Recording
}

enum DiaryError: LocalizedError, Equatable {
    case dateTaken, noSuchPage, noSuchTake, io(String)

    var errorDescription: String? {
        switch self {
        case .dateTaken: return "Bu tarihte zaten bir sayfa var."
        case .noSuchPage: return "Bu sayfa bulunamadı."
        case .noSuchTake: return "Bu kayıt bulunamadı."
        case .io(let s): return s
        }
    }
}
