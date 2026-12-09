import Foundation

public struct NightTiming: Equatable, Sendable {
    /// Local time of day, seconds in 0..<86400.
    public let bedSecOfDay: Int
    public let wakeSecOfDay: Int
    public init(bedSecOfDay: Int, wakeSecOfDay: Int) {
        self.bedSecOfDay = bedSecOfDay
        self.wakeSecOfDay = wakeSecOfDay
    }
}

/// Sleep regularity from bed and wake TIMES (the existing proxy only looks at duration) and a
/// bedtime planner. Both are estimates and use circular statistics so 23:50 and 00:10 are close.
public enum SleepTiming {
    static let day = 86_400
    /// Circular spread at which the score reaches 0.
    static let zeroScoreMinutes = 120.0
    public static let maxDebtCreditMin = 120.0
    public static let maxEffortExtraMin = 30.0

    /// 0...1 (1 = identical times every night). nil with fewer than 4 nights.
    public static func regularity(_ nights: [NightTiming]) -> Double? {
        guard nights.count >= 4 else { return nil }
        let beds = nights.map { Double($0.bedSecOfDay) }
        let mids = nights.map { n -> Double in
            let dur = ((n.wakeSecOfDay - n.bedSecOfDay) % day + day) % day
            return Double((n.bedSecOfDay + dur / 2) % day)
        }
        return (score(beds) + score(mids)) / 2
    }

    private static func score(_ secs: [Double]) -> Double {
        let ang = secs.map { $0 / Double(day) * 2 * .pi }
        let c = ang.map { cos($0) }.reduce(0, +) / Double(ang.count)
        let s = ang.map { sin($0) }.reduce(0, +) / Double(ang.count)
        let r = min(sqrt(c * c + s * s), 1)
        let sigmaMin = r <= 0 ? .infinity : sqrt(-2 * log(r)) * Double(day) / 60 / (2 * .pi)
        return min(max(1 - sigmaMin / zeroScoreMinutes, 0), 1)
    }

    public struct BedtimePlan: Equatable, Sendable {
        public let bedSecOfDay: Int
        public let neededMin: Double
    }

    /// Bedtime = wake target minus (base need + capped debt + effort extra). `dayEffort` is on the 0...21
    /// effort scale; nil adds nothing.
    public static func plan(wakeSecOfDay: Int, baseNeedHours: Double, debtMin: Double,
                            dayEffort: Double?) -> BedtimePlan {
        let extra = dayEffort.map { min(max($0 / 21 * maxEffortExtraMin, 0), maxEffortExtraMin) } ?? 0
        let needed = baseNeedHours * 60 + min(max(debtMin, 0), maxDebtCreditMin) + extra
        let bed = ((wakeSecOfDay - Int((needed * 60).rounded())) % day + day) % day
        return BedtimePlan(bedSecOfDay: bed, neededMin: needed)
    }
}
