import XCTest
@testable import Mairy

/// Fresh temporary diary folders; fictional content only.
@MainActor
class StoreTestCase: XCTestCase {
    var root: URL!
    var store: DiaryStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("mairy-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = DiaryStore(root: root, systemTrash: false)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Puts a fake audio file where the recorder would and records it in the store.
    @discardableResult
    func addFakeTake(on date: String, seconds: Int = 3, at time: Date = Date()) throws -> Recording {
        let next = store.nextTakeURL(on: date)
        try Data("fake audio \(UUID())".utf8).write(to: next.url)
        return try store.addTake(file: next.url.lastPathComponent, seq: next.seq, on: date, recordedAt: time,
                                 durationMs: seconds * 1000, levels: [0.1, 0.5, 0.2])
    }
}

@MainActor
final class StoreTests: StoreTestCase {
    func testAddTakeWritesPageJSON() throws {
        let take = try addFakeTake(on: "2026-11-28")
        XCTAssertEqual(take.seq, 1)
        XCTAssertEqual(take.file, "ses-1.m4a")
        XCTAssertEqual(take.textStatus, .pending)
        let folder = store.folder(for: "2026-11-28")
        XCTAssertEqual(folder.path, root.appendingPathComponent("Diary/2026/11/2026-11-28").path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("page.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("ses-1.m4a").path))

        let reopened = DiaryStore(root: root)
        XCTAssertEqual(reopened.pages["2026-11-28"], store.pages["2026-11-28"])
        XCTAssertEqual(reopened.pages["2026-11-28"]?.recordings.first?.levels, [0.1, 0.5, 0.2])
    }

    func testSecondTakeGetsSeq2() throws {
        try addFakeTake(on: "2026-11-28")
        let second = try addFakeTake(on: "2026-11-28")
        XCTAssertEqual(second.seq, 2)
        XCTAssertEqual(second.file, "ses-2.m4a")
        XCTAssertEqual(store.pages["2026-11-28"]?.recordings.map(\.seq), [1, 2])
    }

    func testTrashAndRestoreTake() throws {
        let take = try addFakeTake(on: "2026-11-28")
        try store.trashTake(take.id, on: "2026-11-28")
        XCTAssertEqual(store.pages["2026-11-28"]?.recordings.count ?? 0, 0)
        XCTAssertFalse(store.childPages.contains { $0.date == "2026-11-28" })
        XCTAssertEqual(store.trash.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url("ses-1.m4a", on: "2026-11-28").path))
        let trashed = try XCTUnwrap(store.trash.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.trashFolder(trashed.id).appendingPathComponent("ses-1.m4a").path))
        XCTAssertEqual(DiaryStore(root: root).trash.count, 1, "trash survives a relaunch")

        try store.restore(trashed.id)
        XCTAssertTrue(store.trash.isEmpty)
        let restored = try XCTUnwrap(store.pages["2026-11-28"]?.recordings.first)
        XCTAssertEqual(restored.id, take.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url(restored.file, on: "2026-11-28").path))
        XCTAssertTrue(store.childPages.contains { $0.date == "2026-11-28" })
    }

    func testRestoreAfterNewTakeRenumbers() throws {
        let first = try addFakeTake(on: "2026-11-28")
        try store.trashTake(first.id, on: "2026-11-28")
        let second = try addFakeTake(on: "2026-11-28")
        XCTAssertEqual(second.file, "ses-1.m4a", "the slot is free again")
        try store.restore(try XCTUnwrap(store.trash.first).id)
        let recs = try XCTUnwrap(store.pages["2026-11-28"]?.recordings)
        XCTAssertEqual(recs.count, 2)
        let back = try XCTUnwrap(recs.first { $0.id == first.id })
        XCTAssertEqual(back.seq, 2)
        XCTAssertEqual(back.file, "ses-2.m4a")
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url("ses-2.m4a", on: "2026-11-28").path))
    }

    func testPurgeDeletesFile() throws {
        let take = try addFakeTake(on: "2026-11-28")
        try store.trashTake(take.id, on: "2026-11-28")
        let id = try XCTUnwrap(store.trash.first).id
        try store.purge(id)
        XCTAssertTrue(store.trash.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.trashFolder(id).path))
    }

    func testMoveRefusedWhenDateTaken() throws {
        try addFakeTake(on: "2026-11-27")
        try addFakeTake(on: "2026-11-28")
        let before = store.pages
        XCTAssertThrowsError(try store.movePage(from: "2026-11-27", to: "2026-11-28")) { error in
            XCTAssertEqual(error as? DiaryError, .dateTaken)
        }
        XCTAssertEqual(store.pages, before)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url("ses-1.m4a", on: "2026-11-27").path))
    }

    func testMovePageMovesFolder() throws {
        try addFakeTake(on: "2026-11-27")
        store.update("2026-11-27") { $0.title = "Kırmızı balon" }
        try store.movePage(from: "2026-11-27", to: "2026-12-02")
        XCTAssertNil(store.pages["2026-11-27"])
        XCTAssertEqual(store.pages["2026-12-02"]?.title, "Kırmızı balon")
        XCTAssertEqual(store.pages["2026-12-02"]?.date, "2026-12-02")
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url("ses-1.m4a", on: "2026-12-02").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: "2026-11-27").path))
        XCTAssertEqual(DiaryStore(root: root).pages["2026-12-02"]?.title, "Kırmızı balon")
    }

    func testCorrectedTextNeverTouchesMachineText() throws {
        let take = try addFakeTake(on: "2026-11-28")
        store.updateTake(take.id, on: "2026-11-28") { $0.machineText = "kedi kaçtı"; $0.textStatus = .done }
        store.update("2026-11-28") { $0.correctedText = "Kedi bizden kaçtı." }
        let page = try XCTUnwrap(DiaryStore(root: root).pages["2026-11-28"])
        XCTAssertEqual(page.recordings.first?.machineText, "kedi kaçtı")
        XCTAssertEqual(page.machineText, "kedi kaçtı")
        XCTAssertEqual(page.correctedText, "Kedi bizden kaçtı.")
    }

    func testChildTextPrefersCorrection() throws {
        let a = try addFakeTake(on: "2026-11-28")
        let b = try addFakeTake(on: "2026-11-28")
        store.updateTake(a.id, on: "2026-11-28") { $0.machineText = "parka gittik"; $0.textStatus = .done }
        store.updateTake(b.id, on: "2026-11-28") { $0.machineText = "kedi kaçtı"; $0.textStatus = .done }
        XCTAssertEqual(store.pages["2026-11-28"]?.childText, "parka gittik\n\nkedi kaçtı")
        store.update("2026-11-28") { $0.correctedText = "  " }
        XCTAssertEqual(store.pages["2026-11-28"]?.childText, "parka gittik\n\nkedi kaçtı", "blank correction is ignored")
        store.update("2026-11-28") { $0.correctedText = "Parka gittik." }
        XCTAssertEqual(store.pages["2026-11-28"]?.childText, "Parka gittik.")
    }

    func testDisplayTitleFallsBackToDate() {
        XCTAssertEqual(Page(date: "2026-11-28").displayTitle, "28 Kasım")
        XCTAssertEqual(Page(date: "2026-11-28", title: "Parkta sarı yapraklar").displayTitle, "Parkta sarı yapraklar")
    }

    func testRecoverOrphans() throws {
        let folder = store.folder(for: "2026-11-29")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("audio".utf8).write(to: folder.appendingPathComponent("ses-1.m4a"))
        store.reload()
        store.recoverOrphans()
        let rec = try XCTUnwrap(store.pages["2026-11-29"]?.recordings.first)
        XCTAssertEqual(rec.file, "ses-1.m4a")
        XCTAssertEqual(rec.textStatus, .pending)
        XCTAssertEqual(store.pendingTranscriptions().map(\.id), [rec.id])
    }

    func testProfilePersists() throws {
        store.profile = Profile(name: "Mavi", birthDate: DayKey.date(from: "2022-08-20"))
        let reopened = DiaryStore(root: root)
        XCTAssertEqual(reopened.profile.name, "Mavi")
        XCTAssertEqual(reopened.profile.birthDate, DayKey.date(from: "2022-08-20"))
    }

    func testDeletePageRemovesIt() throws {
        try addFakeTake(on: "2026-11-28")
        try store.deletePage("2026-11-28")
        XCTAssertNil(store.pages["2026-11-28"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: "2026-11-28").path))
        let aside = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Silinenler/pages").path)
        XCTAssertEqual(aside.count, 1, "tests never touch the real macOS Trash")
    }
}
