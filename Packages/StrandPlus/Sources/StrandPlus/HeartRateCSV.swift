import Foundation
import WhoopProtocol

/// Diagnostic export: `ts,bpm` per line, sorted by time, one row per timestamp (last wins).
public enum HeartRateCSV {
    public static func encode(_ hr: [HRSample]) -> String {
        var byTs: [Int: Int] = [:]
        for s in hr { byTs[s.ts] = s.bpm }
        let rows = byTs.keys.sorted().map { "\($0),\(byTs[$0]!)" }
        return (["ts,bpm"] + rows).joined(separator: "\n") + "\n"
    }
}
