import Foundation
import WhoopProtocol
import WhoopStore
import StrandAnalytics

public struct SetHeartRate: Equatable, Sendable {
    public let setId: String
    public let peakBPM: Int?
    public let meanBPM: Double?
    /// Peak minus the median BPM over the last 10 s of the rest taken after the set. nil when unknown.
    public let restDrop: Int?
}

/// Heart rate per logged set. Needs the set's own timestamps; sets without them give nil, never 0.
public enum PlusLiftHeartRate {
    static let validBPM = 30...250

    public static func perSet(_ sets: [LiftSetRow], hr: [HRSample]) -> [SetHeartRate] {
        let valid = hr.filter { validBPM.contains($0.bpm) }
        return sets.map { set in
            guard let a = set.startTs, let b = set.endTs, b > a else {
                return SetHeartRate(setId: set.id, peakBPM: nil, meanBPM: nil, restDrop: nil)
            }
            let inSet = valid.filter { $0.ts >= a && $0.ts <= b }.map { $0.bpm }
            guard let peak = inSet.max() else {
                return SetHeartRate(setId: set.id, peakBPM: nil, meanBPM: nil, restDrop: nil)
            }
            let mean = Double(inSet.reduce(0, +)) / Double(inSet.count)
            var drop: Int?
            if let rest = set.restSec, rest > 0 {
                let tail = valid.filter { $0.ts >= b + rest - 10 && $0.ts <= b + rest }.map { $0.bpm }.sorted()
                if tail.count >= 2 { drop = peak - tail[tail.count / 2] }
            }
            return SetHeartRate(setId: set.id, peakBPM: peak, meanBPM: mean, restDrop: drop)
        }
    }

    /// Working volume (kg) per minute between the first start and last end of the working sets.
    public static func sessionDensityKgPerMin(_ sets: [LiftSetRow]) -> Double? {
        guard let volume = LiftMetrics.volumeLoadKg(sets) else { return nil }
        let timed = sets.filter { !$0.isWarmup && $0.startTs != nil && $0.endTs != nil }
        guard let first = timed.compactMap({ $0.startTs }).min(),
              let last = timed.compactMap({ $0.endTs }).max(), last > first else { return nil }
        return volume / (Double(last - first) / 60.0)
    }
}
