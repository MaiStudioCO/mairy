import XCTest
@testable import Mairy

@MainActor
final class ExportTests: StoreTestCase {
    func unzip(_ zip: URL) throws -> URL {
        let out = root.appendingPathComponent("unzipped-\(UUID().uuidString)")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", zip.path, out.path]
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        return out
    }

    func makeDiary() throws {
        store.profile = Profile(name: "Mavi", birthDate: DayKey.date(from: "2022-08-20"))
        let a = try addFakeTake(on: "2026-11-28", seconds: 4)
        let b = try addFakeTake(on: "2026-11-28", seconds: 2)
        store.updateTake(a.id, on: "2026-11-28") { $0.machineText = "parka gittik"; $0.textStatus = .done }
        store.updateTake(b.id, on: "2026-11-28") { $0.machineText = "kedi kaçtı"; $0.textStatus = .done }
        store.update("2026-11-28") {
            $0.title = "Parkta sarı yapraklar"
            $0.correctedText = "Parka gittik. Kedi kaçtı."
            $0.parentNote = "Hayalî bir not."
        }
        let pic = root.appendingPathComponent("p.png")
        let ctx = CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let dest = CGImageDestinationCreateWithURL(pic as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); CGImageDestinationFinalize(dest)
        try store.setPicture(from: pic, on: "2026-11-28")
        try addFakeTake(on: "2026-11-12")
        store.update("2026-11-30") { $0.title = "" } // an empty page: skipped
    }

    func testExportLayoutAndJSON() throws {
        try makeDiary()
        let zip = root.appendingPathComponent("Mairy.zip")
        try Exporter.export(store: store, includeNotes: false, to: zip)
        let out = try unzip(zip)
        let fm = FileManager.default
        for f in ["gunluk.json", "2026-11-28/ses-1.m4a", "2026-11-28/ses-2.m4a", "2026-11-28/resim.jpg",
                  "2026-11-28/yazi.txt", "2026-11-12/ses-1.m4a", "2026-11-12/yazi.txt"] {
            XCTAssertTrue(fm.fileExists(atPath: out.appendingPathComponent(f).path), f)
        }
        XCTAssertFalse(fm.fileExists(atPath: out.appendingPathComponent("2026-11-30").path))

        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: out.appendingPathComponent("gunluk.json"))) as! [String: Any]
        XCTAssertEqual(json["app"] as? String, "Mairy")
        XCTAssertNotNil(json["exported_at"] as? String)
        let child = json["child"] as! [String: Any]
        XCTAssertEqual(child["name"] as? String, "Mavi")
        XCTAssertEqual(child["birth_date"] as? String, "2022-08-20")
        let pages = json["pages"] as! [[String: Any]]
        XCTAssertEqual(pages.map { $0["date"] as? String }, ["2026-11-12", "2026-11-28"])
        let p = pages[1]
        XCTAssertEqual(p["title"] as? String, "Parkta sarı yapraklar")
        XCTAssertEqual(p["transcript_machine"] as? String, "parka gittik\n\nkedi kaçtı")
        XCTAssertEqual(p["transcript_corrected"] as? String, "Parka gittik. Kedi kaçtı.")
        XCTAssertTrue(p["reading_version"] is NSNull)
        XCTAssertTrue(p["picture_style_version"] is NSNull)
        XCTAssertEqual(p["picture"] as? String, "2026-11-28/resim.jpg")
        XCTAssertNil(p["parent_note"])
        let recs = p["recordings"] as! [[String: Any]]
        XCTAssertEqual(recs.map { $0["file"] as? String }, ["2026-11-28/ses-1.m4a", "2026-11-28/ses-2.m4a"])
        XCTAssertEqual(recs.map { $0["duration_ms"] as? Int }, [4000, 2000])
        XCTAssertEqual(recs.map { $0["transcript_machine"] as? String }, ["parka gittik", "kedi kaçtı"])
        XCTAssertTrue(pages[0]["picture"] is NSNull)

        let text = try String(contentsOf: out.appendingPathComponent("2026-11-28/yazi.txt"), encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("Parkta sarı yapraklar\n2026-11-28\n\n"))
        XCTAssertTrue(text.contains("Çocuğun sözleri (makine dökümü):\nparka gittik\n\nkedi kaçtı\n"))
        XCTAssertTrue(text.contains("Ebeveyn düzeltmesi:\nParka gittik. Kedi kaçtı.\n"))
        XCTAssertFalse(text.contains("Ebeveyn notu"))
        let untitled = try String(contentsOf: out.appendingPathComponent("2026-11-12/yazi.txt"), encoding: .utf8)
        XCTAssertTrue(untitled.contains("Ebeveyn düzeltmesi:\n-\n"))
    }

    func testExportIncludesNotesWhenAsked() throws {
        try makeDiary()
        let zip = root.appendingPathComponent("Mairy.zip")
        try Exporter.export(store: store, includeNotes: true, to: zip)
        let out = try unzip(zip)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: out.appendingPathComponent("gunluk.json"))) as! [String: Any]
        let pages = json["pages"] as! [[String: Any]]
        XCTAssertEqual(pages[1]["parent_note"] as? String, "Hayalî bir not.")
        let text = try String(contentsOf: out.appendingPathComponent("2026-11-28/yazi.txt"), encoding: .utf8)
        XCTAssertTrue(text.contains("\nEbeveyn notu:\nHayalî bir not.\n"))
    }
}
