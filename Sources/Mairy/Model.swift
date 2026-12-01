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

    init(id: UUID = UUID(), seq: Int, file: String, recordedAt: Date, durationMs: Int, levels: [Float] = [],
         machineText: String? = nil, textLanguage: String? = nil, textStatus: TextStatus = .pending) {
        self.id = id; self.seq = seq; self.file = file; self.recordedAt = recordedAt; self.durationMs = durationMs
        self.levels = levels; self.machineText = machineText; self.textLanguage = textLanguage; self.textStatus = textStatus
    }

    /// Missing fields (an older or hand-edited file) fall back to defaults instead of failing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        file = try c.decode(String.self, forKey: .file)
        seq = try c.decodeIfPresent(Int.self, forKey: .seq) ?? DiaryStore.seq(ofFile: file) ?? 1
        recordedAt = try c.decodeIfPresent(Date.self, forKey: .recordedAt) ?? Date(timeIntervalSince1970: 0)
        durationMs = try c.decodeIfPresent(Int.self, forKey: .durationMs) ?? 0
        levels = try c.decodeIfPresent([Float].self, forKey: .levels) ?? []
        machineText = try c.decodeIfPresent(String.self, forKey: .machineText)
        textLanguage = try c.decodeIfPresent(String.self, forKey: .textLanguage)
        textStatus = try c.decodeIfPresent(TextStatus.self, forKey: .textStatus) ?? .pending
    }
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

    init(date: String, title: String = "", recordings: [Recording] = [], correctedText: String = "",
         parentNote: String = "", picture: PictureRef? = nil, created: Date = Date(), modified: Date = Date()) {
        self.date = date; self.title = title; self.recordings = recordings; self.correctedText = correctedText
        self.parentNote = parentNote; self.picture = picture; self.created = created; self.modified = modified
    }

    /// Missing fields (an older or hand-edited file) fall back to defaults instead of failing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(String.self, forKey: .date)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        recordings = try c.decodeIfPresent([Recording].self, forKey: .recordings) ?? []
        correctedText = try c.decodeIfPresent(String.self, forKey: .correctedText) ?? ""
        parentNote = try c.decodeIfPresent(String.self, forKey: .parentNote) ?? ""
        picture = try c.decodeIfPresent(PictureRef.self, forKey: .picture)
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        modified = try c.decodeIfPresent(Date.self, forKey: .modified) ?? Date()
    }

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
