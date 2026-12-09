import XCTest
import WhoopProtocol
import StrandAnalytics
@testable import StrandPlus

final class IntermittentSessionTests: XCTestCase {
    let t0 = 1_700_000_000
    // maxHR 190: zone 4 starts at 152, zone 5 at 171; zone 2 is 114...133.
    let zones = HRZones.zones(maxHR: 190, source: "manual")

    /// 1 Hz series from (seconds, bpm) segments.
    func series(_ segs: [(Int, Int)], start: Int? = nil) -> [HRSample] {
        var t = start ?? t0
        var out: [HRSample] = []
        for (sec, bpm) in segs { for _ in 0..<sec { out.append(HRSample(ts: t, bpm: bpm)); t += 1 } }
        return out
    }

    func testThreeSprintsAreThreeEfforts() {
        let hr = series([(40, 120), (10, 175), (40, 120), (10, 175), (40, 120), (10, 175), (40, 120)])
        let p = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        XCTAssertEqual(p.efforts.count, 3)
        XCTAssertEqual(p.efforts.first?.peakBPM, 175)
    }

    func testShortBurstIsNotAnEffort() {
        let hr = series([(30, 120), (4, 175), (30, 120)])
        XCTAssertTrue(IntermittentSession.analyze(hr, zones: zones, restingHR: 60).efforts.isEmpty)
    }

    func testGapSplitsAnEffort() {
        let a = series([(8, 175)])
        let b = series([(8, 175)], start: t0 + 8 + 60)
        let p = IntermittentSession.analyze(a + b, zones: zones, restingHR: 60)
        XCTAssertEqual(p.efforts.count, 2)
    }

    func testEmptyInput() {
        let p = IntermittentSession.analyze([], zones: zones, restingHR: 60)
        XCTAssertEqual(p.coveredSec, 0)
        XCTAssertTrue(p.efforts.isEmpty)
        XCTAssertEqual(p.load, 0)
        XCTAssertNil(p.meanRecoveryDrop60s)
    }

    func testSingleSample() {
        let p = IntermittentSession.analyze([HRSample(ts: t0, bpm: 120)], zones: zones, restingHR: 60)
        XCTAssertEqual(p.coveredSec, 0)
        XCTAssertTrue(p.efforts.isEmpty)
    }

    func testOutOfRangeBPMIgnored() {
        var hr = series([(60, 120)])
        hr.append(HRSample(ts: t0 + 30, bpm: 255))
        hr.append(HRSample(ts: t0 + 31, bpm: 20))
        let p = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        XCTAssertTrue(p.efforts.isEmpty)
        XCTAssertEqual(p.coveredSec, 59)
    }

    func testShuffledInputGivesSameResult() {
        let hr = series([(40, 120), (10, 175), (80, 130)])
        let a = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        let b = IntermittentSession.analyze(Array(hr.reversed()), zones: zones, restingHR: 60)
        XCTAssertEqual(a, b)
    }

    func testZoneSecondsSumToCoveredSeconds() {
        let hr = series([(20, 100), (20, 120), (20, 160), (20, 180)])
        let p = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        XCTAssertEqual(p.secondsPerZone.reduce(0, +), p.coveredSec)
        XCTAssertEqual(p.secondsPerZone.count, 6)
    }

    func testIsolatedEffortHasRecoveryDrop() {
        let hr = series([(30, 120), (10, 175), (80, 130)])
        let p = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        XCTAssertEqual(p.efforts.count, 1)
        XCTAssertEqual(p.efforts[0].recoveryDrop60s, 45)   // 175 - 130
        XCTAssertEqual(p.meanRecoveryDrop60s, 45)
    }

    func testBackToBackEffortsHaveNoRecoveryDrop() {
        let hr = series([(10, 175), (40, 120), (10, 175), (80, 130)])
        let p = IntermittentSession.analyze(hr, zones: zones, restingHR: 60)
        XCTAssertNil(p.efforts[0].recoveryDrop60s)   // next effort starts inside the window
        XCTAssertEqual(p.efforts[1].recoveryDrop60s, 45)
    }

    func testHarderSessionHasMoreLoad() {
        let easy = IntermittentSession.analyze(series([(300, 110)]), zones: zones, restingHR: 60)
        let hard = IntermittentSession.analyze(series([(300, 170)]), zones: zones, restingHR: 60)
        XCTAssertGreaterThan(hard.load, easy.load)
        XCTAssertGreaterThan(easy.load, 0)
    }
}
