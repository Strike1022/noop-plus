import XCTest
@testable import StrandPlus

final class SleepTimingTests: XCTestCase {
    func night(_ bedH: Double, _ wakeH: Double) -> NightTiming {
        NightTiming(bedSecOfDay: Int(bedH * 3600) % 86_400, wakeSecOfDay: Int(wakeH * 3600) % 86_400)
    }

    func testIdenticalNightsAreFullyRegular() {
        let n = Array(repeating: night(23, 7), count: 7)
        XCTAssertEqual(SleepTiming.regularity(n)!, 1.0, accuracy: 0.001)
    }

    func testScatteredNightsAreIrregular() {
        let n = [night(21, 4), night(2, 11), night(21, 4), night(2, 11), night(21, 4)]
        XCTAssertLessThan(SleepTiming.regularity(n)!, 0.5)
    }

    func testMidnightWrapCountsAsClose() {
        let n = [night(23 + 50.0 / 60, 7), night(0 + 10.0 / 60, 7.33), night(23 + 50.0 / 60, 7), night(0 + 10.0 / 60, 7.33)]
        XCTAssertGreaterThan(SleepTiming.regularity(n)!, 0.85)
    }

    func testTooFewNightsGivesNil() {
        XCTAssertNil(SleepTiming.regularity(Array(repeating: night(23, 7), count: 3)))
        XCTAssertNil(SleepTiming.regularity([]))
    }

    func testPlanBaseCase() {
        let p = SleepTiming.plan(wakeSecOfDay: 7 * 3600, baseNeedHours: 8, debtMin: 0, dayEffort: nil)
        XCTAssertEqual(p.bedSecOfDay, 23 * 3600)
        XCTAssertEqual(p.neededMin, 480)
    }

    func testDebtCreditIsCapped() {
        let p = SleepTiming.plan(wakeSecOfDay: 7 * 3600, baseNeedHours: 8, debtMin: 300, dayEffort: nil)
        XCTAssertEqual(p.neededMin, 600)
        XCTAssertEqual(p.bedSecOfDay, 21 * 3600)
    }

    func testEffortAddsAtMostThirtyMinutes() {
        let p = SleepTiming.plan(wakeSecOfDay: 7 * 3600, baseNeedHours: 8, debtMin: 0, dayEffort: 21)
        XCTAssertEqual(p.neededMin, 510)
        XCTAssertEqual(p.bedSecOfDay, 22 * 3600 + 30 * 60)
        XCTAssertEqual(SleepTiming.plan(wakeSecOfDay: 0, baseNeedHours: 8, debtMin: 0, dayEffort: 99).neededMin, 510)
    }

    func testPlanWrapsPastMidnightWithoutNegatives() {
        let p = SleepTiming.plan(wakeSecOfDay: 3600, baseNeedHours: 8, debtMin: 0, dayEffort: nil)
        XCTAssertEqual(p.bedSecOfDay, 17 * 3600)
        XCTAssertTrue((0..<86_400).contains(p.bedSecOfDay))
    }
}
