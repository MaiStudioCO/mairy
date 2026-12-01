import XCTest
@testable import Mairy

final class RecorderTests: XCTestCase {
    func testLimitPhases() {
        XCTAssertEqual(TakeLimit.phase(10), .normal)
        XCTAssertEqual(TakeLimit.phase(269.9), .normal)
        XCTAssertEqual(TakeLimit.phase(270), .warning)
        XCTAssertEqual(TakeLimit.phase(299), .warning)
        XCTAssertEqual(TakeLimit.phase(300), .stop)
    }

    func testBarsResample() {
        XCTAssertEqual([Float]().bars(3), [0.15, 0.15, 0.15])
        XCTAssertEqual(([0.1, 0.9, 0.2, 0.4] as [Float]).bars(2), [0.9, 0.4])
    }
}
