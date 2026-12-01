import Foundation

/// "Tüm günlüğü dışa aktar": one zip in the same layout as the Bir Varmışım web app's export,
/// so archives from both read the same:
///   gunluk.json
///   2026-11-28/ses-1.m4a, ses-2.m4a, resim.jpg, yazi.txt
enum Exporter {
    struct Recording: Encodable {
        let file: String
        let duration_ms: Int
        let transcript_machine: String?
    }

    struct PageOut: Encodable {
        let date: String
        let title: String?
        let transcript_machine: String?
        let transcript_corrected: String?
        let reading_version: String?
        let parent_note: String?
        let includeNote: Bool
        let picture: String?
        let picture_style_version: String?
        let recordings: [Recording]

        enum CodingKeys: String, CodingKey {
            case date, title, transcript_machine, transcript_corrected, reading_version, parent_note
            case picture, picture_style_version, recordings
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(date, forKey: .date)
            try c.encode(title, forKey: .title)
            try c.encode(transcript_machine, forKey: .transcript_machine)
            try c.encode(transcript_corrected, forKey: .transcript_corrected)
            try c.encode(reading_version, forKey: .reading_version)
            if includeNote { try c.encode(parent_note, forKey: .parent_note) }
            try c.encode(picture, forKey: .picture)
            try c.encode(picture_style_version, forKey: .picture_style_version)
            try c.encode(recordings, forKey: .recordings)
        }
    }

    struct Child: Encodable { let name: String; let birth_date: String? }

    struct Archive: Encodable {
        let app: String
        let exported_at: String
        let child: Child?
        let pages: [PageOut]

        func encode(to encoder: Encoder) throws {
            enum K: String, CodingKey { case app, exported_at, child, pages }
            var c = encoder.container(keyedBy: K.self)
            try c.encode(app, forKey: .app)
            try c.encode(exported_at, forKey: .exported_at)
            try c.encode(child, forKey: .child)
            try c.encode(pages, forKey: .pages)
        }
    }

    @MainActor
    static func export(store: DiaryStore, includeNotes: Bool, to zip: URL) throws {
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("mairy-export-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }

        var out: [PageOut] = []
        for page in store.pages.values.filter({ !$0.isEmpty }).sorted(by: { $0.date < $1.date }) {
            let dir = stage.appendingPathComponent(page.date, isDirectory: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var recs: [Recording] = []
            for r in page.recordings.sorted(by: { $0.seq < $1.seq }) {
                let src = store.url(r.file, on: page.date)
                guard fm.fileExists(atPath: src.path) else { continue }
                try fm.copyItem(at: src, to: dir.appendingPathComponent(r.file))
                recs.append(Recording(file: "\(page.date)/\(r.file)", duration_ms: r.durationMs,
                                      transcript_machine: r.textStatus == .done ? r.machineText : nil))
            }
            var picture: String?
            if let p = page.picture, fm.fileExists(atPath: store.url(p.file, on: page.date).path) {
                try fm.copyItem(at: store.url(p.file, on: page.date), to: dir.appendingPathComponent(p.file))
                picture = "\(page.date)/\(p.file)"
            }
            let machine = page.machineText.isEmpty ? nil : page.machineText
            let corrected = page.correctedText.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = page.parentNote.trimmingCharacters(in: .whitespacesAndNewlines)
            try text(page, machine: machine, corrected: corrected, note: includeNotes ? note : "")
                .write(to: dir.appendingPathComponent("yazi.txt"), atomically: true, encoding: .utf8)
            out.append(PageOut(date: page.date, title: page.hasTitle ? page.title : nil,
                               transcript_machine: machine,
                               transcript_corrected: corrected.isEmpty ? nil : corrected,
                               reading_version: nil,
                               parent_note: note.isEmpty ? nil : note, includeNote: includeNotes,
                               picture: picture, picture_style_version: nil, recordings: recs))
        }

        let profile = store.profile
        let child: Child? = profile.name.isEmpty && profile.birthDate == nil ? nil
            : Child(name: profile.name, birth_date: profile.birthDate.map { DayKey.key(for: $0) })
        let archive = Archive(app: "Mairy", exported_at: ISO8601DateFormatter().string(from: Date()),
                              child: child, pages: out)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        try enc.encode(archive).write(to: stage.appendingPathComponent("gunluk.json"))

        if fm.fileExists(atPath: zip.path) { try fm.removeItem(at: zip) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", "--sequesterRsrc", stage.path, zip.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw DiaryError.io("Dışa aktarma dosyası yazılamadı.") }
    }

    /// The page as plain text, in the web app's wording.
    static func text(_ page: Page, machine: String?, corrected: String, note: String) -> String {
        var lines = [page.displayTitle, page.date, "",
                     "Çocuğun sözleri (makine dökümü):", machine ?? "-", "",
                     "Ebeveyn düzeltmesi:", corrected.isEmpty ? "-" : corrected]
        if !note.isEmpty { lines += ["", "Ebeveyn notu:", note] }
        return lines.joined(separator: "\n") + "\n"
    }
}
