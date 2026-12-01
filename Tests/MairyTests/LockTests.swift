import XCTest
@testable import Mairy

final class LockTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testLockedByDefault() {
        XCTAssertFalse(ParentLock().isUnlocked(at: t0))
    }

    func testUnlockLastsTenMinutes() {
        var lock = ParentLock()
        lock.unlock(at: t0)
        XCTAssertTrue(lock.isUnlocked(at: t0.addingTimeInterval(599)))
        XCTAssertFalse(lock.isUnlocked(at: t0.addingTimeInterval(600)))
    }

    func testActivityExtends() {
        var lock = ParentLock()
        lock.unlock(at: t0)
        lock.touch(at: t0.addingTimeInterval(300))
        XCTAssertTrue(lock.isUnlocked(at: t0.addingTimeInterval(899)))
        XCTAssertFalse(lock.isUnlocked(at: t0.addingTimeInterval(900)))
    }

    func testTouchWhileLockedDoesNotUnlock() {
        var lock = ParentLock()
        lock.touch(at: t0)
        XCTAssertFalse(lock.isUnlocked(at: t0))
        lock.unlock(at: t0)
        lock.touch(at: t0.addingTimeInterval(700)) // already expired
        XCTAssertFalse(lock.isUnlocked(at: t0.addingTimeInterval(701)))
        lock.unlock(at: t0)
        lock.lock()
        XCTAssertFalse(lock.isUnlocked(at: t0))
    }
}

final class UpdaterTests: XCTestCase {
    func testVersionOrdering() {
        XCTAssertTrue(Updater.isNewer("1.0.1", than: "1.0.0"))
        XCTAssertFalse(Updater.isNewer("1.0.0", than: "1.0.0"))
        XCTAssertTrue(Updater.isNewer("1.10.0", than: "1.9.9"))
        XCTAssertFalse(Updater.isNewer("0.9.0", than: "1.0.0"))
    }
}

@MainActor
final class AppModelTests: StoreTestCase {
    func makeApp() -> AppModel {
        AppModel(store: store, defaults: UserDefaults(suiteName: "mairy-test-\(UUID())")!)
    }

    func testTakeBelongsToStartDay() throws {
        let app = makeApp()
        let next = store.nextTakeURL(on: "2026-11-30")
        try Data("audio".utf8).write(to: next.url)
        let started = DayKey.date(from: "2026-11-30")!.addingTimeInterval(23 * 3600 + 59 * 60)
        let take = FinishedTake(url: next.url, seq: next.seq, day: "2026-11-30", started: started, duration: 120, levels: [0.2])
        let rec = try app.addFinished(take)
        XCTAssertEqual(store.pages["2026-11-30"]?.recordings.map(\.id), [rec.id])
        XCTAssertNil(store.pages["2026-12-01"])
        XCTAssertEqual(rec.durationMs, 120_000)
    }

    func testFinishOnQuitKeepsPartialTake() throws {
        let app = makeApp()
        let day = app.todayKey
        let next = store.nextTakeURL(on: day)
        try Data("partial audio".utf8).write(to: next.url)
        _ = try app.addFinished(FinishedTake(url: next.url, seq: next.seq, day: day, started: Date(), duration: 4, levels: []))
        let reopened = DiaryStore(root: root)
        XCTAssertEqual(reopened.pages[day]?.recordings.first?.file, "ses-1.m4a")
        XCTAssertTrue(FileManager.default.fileExists(atPath: reopened.url("ses-1.m4a", on: day).path))
    }

    func testCancelledTakeGoesToTrash() throws {
        let app = makeApp()
        let day = app.todayKey
        let next = store.nextTakeURL(on: day)
        try Data("audio".utf8).write(to: next.url)
        app.fileCancelled(FinishedTake(url: next.url, seq: next.seq, day: day, started: Date(), duration: 3, levels: []))
        XCTAssertNil(store.pages[day])
        XCTAssertEqual(store.trash.count, 1)
    }
}
