import XCTest
@testable import StrandPlus

final class SmokeTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(StrandPlus.version, "0.1.0")
    }
}
