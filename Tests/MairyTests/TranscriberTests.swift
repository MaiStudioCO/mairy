import XCTest
@testable import Mairy

@MainActor
final class TranscriberTests: StoreTestCase {
    func testCleanDropsHallucinations() {
        XCTAssertEqual(Transcriber.clean("Altyazı M.K."), "")
        XCTAssertEqual(Transcriber.clean(" kedi  kaçtı [Müzik]"), "kedi kaçtı")
        XCTAssertEqual(Transcriber.clean("<|tr|> parka gittik"), "parka gittik")
    }

    func testResultMarksDone() throws {
        let take = try addFakeTake(on: "2026-11-28")
        let t = Transcriber(defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!)
        t.store = store
        t.apply(result: " parka  gittik ", to: "2026-11-28", take.id)
        let rec = try XCTUnwrap(store.pages["2026-11-28"]?.recordings.first)
        XCTAssertEqual(rec.textStatus, .done)
        XCTAssertEqual(rec.machineText, "parka gittik")
        XCTAssertEqual(rec.textLanguage, "tr")
    }

    func testEmptyResultMarksEmpty() throws {
        let take = try addFakeTake(on: "2026-11-28")
        let t = Transcriber(defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!)
        t.store = store
        t.apply(result: "Altyazı M.K.", to: "2026-11-28", take.id)
        let rec = try XCTUnwrap(store.pages["2026-11-28"]?.recordings.first)
        XCTAssertEqual(rec.textStatus, .empty)
        XCTAssertNil(rec.machineText)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url(rec.file, on: "2026-11-28").path), "voice kept")
    }

    func testHibiModelCopyNeedsMarker() throws {
        let hibi = root.appendingPathComponent("HibiModels")
        let variant = "openai_whisper-small_216MB"
        let folder = hibi.appendingPathComponent(variant)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("w".utf8).write(to: folder.appendingPathComponent("tokenizer.json"))
        XCTAssertNil(HibiModelCopy.source(for: variant, in: hibi), "an unfinished Hibi download is not copied")
        try Data().write(to: folder.appendingPathComponent(".hibi-complete"))
        let src = try XCTUnwrap(HibiModelCopy.source(for: variant, in: hibi))
        let dest = root.appendingPathComponent("Models").appendingPathComponent(variant)
        try HibiModelCopy.copy(src, to: dest)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.appendingPathComponent("tokenizer.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.appendingPathComponent(ModelDownloader.completeMarker).path))
        XCTAssertEqual(ModelDownloader.completeMarker, ".mairy-complete")
    }
}
