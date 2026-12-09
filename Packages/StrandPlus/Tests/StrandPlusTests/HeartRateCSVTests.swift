import XCTest
import WhoopProtocol
@testable import StrandPlus

final class HeartRateCSVTests: XCTestCase {
    func testEmptyIsHeaderOnly() {
        XCTAssertEqual(HeartRateCSV.encode([]), "ts,bpm\n")
    }

    func testSortedAndDeduplicated() {
        let csv = HeartRateCSV.encode([HRSample(ts: 20, bpm: 80), HRSample(ts: 10, bpm: 70), HRSample(ts: 20, bpm: 85)])
        XCTAssertEqual(csv, "ts,bpm\n10,70\n20,85\n")
    }
}
