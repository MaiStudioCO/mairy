import XCTest
@testable import Mairy

final class SearchTests: XCTestCase {
    func page() -> Page {
        var p = Page(date: "2026-11-28", title: "Parkta Sarı Yapraklar")
        p.recordings = [Recording(seq: 1, file: "ses-1.m4a", recordedAt: Date(), durationMs: 1000,
                                  machineText: "kedi bizden kaçtı", textStatus: .done)]
        p.correctedText = "Işık vardı."
        p.parentNote = "Hayalî not: anneanne"
        return p
    }

    func testSearchFoldsTurkish() {
        XCTAssertTrue(PageSearch.matches(page(), "kacti"))
        XCTAssertTrue(PageSearch.matches(page(), "SARI"))
        XCTAssertTrue(PageSearch.matches(page(), "isik"))
        XCTAssertTrue(PageSearch.matches(page(), "ANNEANNE"))
        XCTAssertTrue(PageSearch.matches(page(), "  "))
        XCTAssertFalse(PageSearch.matches(page(), "balon"))
    }
}
