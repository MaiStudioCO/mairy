import XCTest
@testable import Mairy

final class DayKeyTests: XCTestCase {
    func testTurkishStrings() {
        XCTAssertEqual(DayKey.dayMonth("2026-11-28"), "28 Kasım")
        XCTAssertEqual(DayKey.weekday("2026-11-28"), "Cumartesi")
        XCTAssertEqual(DayKey.monthYear("2026-12-01"), "Aralık 2026")
        XCTAssertEqual(DayKey.longTurkish("2026-11-28"), "28 Kasım 2026")
        XCTAssertEqual(Theme.label("günlüğüm"), "GÜNLÜĞÜM")
        XCTAssertEqual(Theme.label("bitti"), "BİTTİ")
    }

    func testAge() {
        XCTAssertEqual(DayKey.ageYears(birth: DayKey.date(from: "2022-06-15")!, on: "2026-11-28"), 4)
        XCTAssertEqual(DayKey.ageYears(birth: DayKey.date(from: "2022-12-01")!, on: "2026-11-30"), 3)
        XCTAssertNil(DayKey.ageYears(birth: DayKey.date(from: "2027-01-01")!, on: "2026-11-30"))
    }

    func testAddingCrossesMonth() {
        XCTAssertEqual(DayKey.adding(days: 1, to: "2026-11-30"), "2026-12-01")
        XCTAssertEqual(DayKey.adding(days: -1, to: "2026-01-01"), "2025-12-31")
    }
}
