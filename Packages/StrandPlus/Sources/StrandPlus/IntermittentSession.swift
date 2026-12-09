import Foundation
import WhoopProtocol
import StrandAnalytics

/// One high-intensity effort (HR in zone 4 or 5), found from the heart-rate stream only.
public struct HighEffort: Equatable, Sendable {
    public let start: Int
    public let end: Int
    public let peakBPM: Int
    /// Peak minus the median BPM 55-65 s after the effort ended. nil when that window has fewer than
    /// 3 samples or overlaps the next effort (recovery was interrupted, so there is nothing honest to say).
    public let recoveryDrop60s: Int?
}

public struct IntermittentProfile: Equatable, Sendable {
    /// Seconds covered by data (gaps longer than `maxGapSec` are NOT counted).
    public let coveredSec: Int
    /// Seconds per zone, indices 0...5 (0 = below zone 1). Sums to `coveredSec`.
    public let secondsPerZone: [Int]
    public let efforts: [HighEffort]
    public let meanRecoveryDrop60s: Double?
    /// Banister-style TRIMP, an ESTIMATE. Only comparable with other values from this function.
    public let load: Double
}

/// HR-only analysis of intermittent sport (football): repeated hard efforts and how fast HR comes down.
/// shortcut: HR lags real effort by ~10-20 s and there is no GPS/accelerometer, so these are
/// heart-rate efforts, not sprints; upgrade when reliable motion data exists on the 5.0.
public enum IntermittentSession {
    public static let minEffortSec = 6
    public static let maxGapSec = 30
    static let validBPM = 30...250

    public static func analyze(_ hr: [HRSample], zones: HRZoneSet, restingHR: Double) -> IntermittentProfile {
        let s = clean(hr)
        var perZone = [Int](repeating: 0, count: 6)
        var covered = 0
        var load = 0.0
        let span = zones.maxHR - restingHR
        if s.count >= 2 {
            for i in 0..<(s.count - 1) {
                let dt = s[i + 1].ts - s[i].ts
                guard dt <= maxGapSec else { continue }
                perZone[zones.zoneNumber(forBPM: Double(s[i].bpm))] += dt
                covered += dt
                if span > 0 {
                    let r = min(max((Double(s[i].bpm) - restingHR) / span, 0), 1)
                    load += Double(dt) / 60.0 * r * 0.64 * exp(1.92 * r)
                }
            }
        }
        let efforts = findEfforts(s, zones: zones)
        let drops = efforts.compactMap { $0.recoveryDrop60s }
        let mean = drops.isEmpty ? nil : Double(drops.reduce(0, +)) / Double(drops.count)
        return IntermittentProfile(coveredSec: covered, secondsPerZone: perZone, efforts: efforts,
                                   meanRecoveryDrop60s: mean, load: load)
    }

    /// Valid BPM only, sorted by time, one sample per second (highest BPM wins a tie).
    static func clean(_ hr: [HRSample]) -> [HRSample] {
        let sorted = hr.filter { validBPM.contains($0.bpm) }
            .sorted { $0.ts == $1.ts ? $0.bpm < $1.bpm : $0.ts < $1.ts }
        var out: [HRSample] = []
        for x in sorted {
            if let last = out.last, last.ts == x.ts { out[out.count - 1] = x } else { out.append(x) }
        }
        return out
    }

    private static func findEfforts(_ s: [HRSample], zones: HRZoneSet) -> [HighEffort] {
        var runs: [(a: Int, b: Int)] = []   // inclusive index ranges
        var i = 0
        while i < s.count {
            guard zones.zoneNumber(forBPM: Double(s[i].bpm)) >= 4 else { i += 1; continue }
            var j = i
            while j + 1 < s.count,
                  s[j + 1].ts - s[j].ts <= maxGapSec,
                  zones.zoneNumber(forBPM: Double(s[j + 1].bpm)) >= 4 { j += 1 }
            if s[j].ts - s[i].ts + 1 >= minEffortSec { runs.append((i, j)) }
            i = j + 1
        }
        return runs.enumerated().map { k, r in
            let end = s[r.b].ts
            let peak = s[r.a...r.b].map { $0.bpm }.max() ?? s[r.a].bpm
            let nextStart = k + 1 < runs.count ? s[runs[k + 1].a].ts : Int.max
            return HighEffort(start: s[r.a].ts, end: end, peakBPM: peak,
                              recoveryDrop60s: recovery(s, end: end, peak: peak, nextStart: nextStart))
        }
    }

    private static func recovery(_ s: [HRSample], end: Int, peak: Int, nextStart: Int) -> Int? {
        guard nextStart > end + 65 else { return nil }
        let w = s.filter { $0.ts >= end + 55 && $0.ts <= end + 65 }.map { $0.bpm }.sorted()
        guard w.count >= 3 else { return nil }
        return peak - w[w.count / 2]
    }
}
