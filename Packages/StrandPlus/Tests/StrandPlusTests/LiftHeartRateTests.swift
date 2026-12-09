import XCTest
import WhoopProtocol
import WhoopStore
@testable import StrandPlus

final class LiftHeartRateTests: XCTestCase {
    let t0 = 1_700_000_000

    func set(_ id: String, start: Int?, end: Int?, rest: Int? = nil, kg: Double? = 100, reps: Int? = 5,
             warmup: Bool = false) -> LiftSetRow {
        LiftSetRow(id: id, deviceId: "d", sessionId: "s", ord: 0, exercise: "squat", primaryMuscle: nil,
                   setIndex: 1, weightKg: kg, reps: reps, rpe: nil, isWarmup: warmup,
                   startTs: start, endTs: end, restSec: rest, note: nil)
    }

    func ramp(from a: Int, to b: Int, start: Int, seconds: Int) -> [HRSample] {
        (0..<seconds).map { HRSample(ts: start + $0, bpm: a + (b - a) * $0 / max(seconds - 1, 1)) }
    }

    func testPeakAndMeanDuringSet() {
        let hr = ramp(from: 110, to: 150, start: t0, seconds: 60)
        let r = PlusLiftHeartRate.perSet([set("a", start: t0, end: t0 + 59)], hr: hr)
        XCTAssertEqual(r[0].peakBPM, 150)
        XCTAssertNotNil(r[0].meanBPM)
    }

    func testRestDrop() {
        var hr = ramp(from: 110, to: 150, start: t0, seconds: 60)
        hr += (0..<90).map { HRSample(ts: t0 + 60 + $0, bpm: 120) }
        let r = PlusLiftHeartRate.perSet([set("a", start: t0, end: t0 + 59, rest: 90)], hr: hr)
        XCTAssertEqual(r[0].restDrop, 30)
    }

    func testMissingTimestampsGiveNil() {
        let r = PlusLiftHeartRate.perSet([set("a", start: nil, end: nil)], hr: ramp(from: 110, to: 150, start: t0, seconds: 60))
        XCTAssertEqual(r[0], SetHeartRate(setId: "a", peakBPM: nil, meanBPM: nil, restDrop: nil))
    }

    func testNoSamplesGiveNil() {
        let r = PlusLiftHeartRate.perSet([set("a", start: t0, end: t0 + 60)], hr: [])
        XCTAssertNil(r[0].peakBPM)
    }

    func testDensityIgnoresWarmups() {
        let sets = [set("w", start: t0, end: t0 + 60, kg: 40, reps: 10, warmup: true),
                    set("a", start: t0 + 300, end: t0 + 360, kg: 100, reps: 5),
                    set("b", start: t0 + 480, end: t0 + 540, kg: 100, reps: 5)]
        // volume 1000 kg over (540 - 300) s = 4 min
        XCTAssertEqual(PlusLiftHeartRate.sessionDensityKgPerMin(sets)!, 250, accuracy: 0.001)
    }

    func testDensityNilWithoutTimes() {
        XCTAssertNil(PlusLiftHeartRate.sessionDensityKgPerMin([set("a", start: nil, end: nil)]))
    }
}
