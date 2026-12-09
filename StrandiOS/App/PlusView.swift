#if os(iOS)
import SwiftUI
import StrandDesign
import WhoopProtocol
import WhoopStore
import StrandAnalytics
import StrandPlus

/// NOOP Plus: last workout (football / any), last lift session, sleep timing and a CSV export.
/// Every number here is an estimate computed on-device from the heart-rate stream.
struct PlusView: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore

    @State private var loaded = false
    @State private var workoutText: [String] = []
    @State private var liftText: [String] = []
    @State private var sleepText: [String] = []
    @State private var csvURL: URL?
    @State private var preparing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: "NOOP Plus").font(.largeTitle.bold()).foregroundStyle(StrandPalette.textPrimary)
                Text(verbatim: "Estimativas feitas no aparelho a partir do batimento. Não são medição nem diagnóstico.")
                    .font(.footnote).foregroundStyle(StrandPalette.textSecondary)
                card("Último treino", workoutText, empty: "Sem treino recente com batimento gravado.")
                card("Última musculação", liftText, empty: "Sem sessão de musculação registrada.")
                card("Sono", sleepText, empty: "Sem noites suficientes (preciso de 4).")
                exportCard
            }
            .padding(16)
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        .task { if !loaded { await load() } }
    }

    private func card(_ title: String, _ lines: [String], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title).font(.headline).foregroundStyle(StrandPalette.textPrimary)
            if !loaded {
                ProgressView()
            } else if lines.isEmpty {
                Text(verbatim: empty).font(.subheadline).foregroundStyle(StrandPalette.textTertiary)
            } else {
                ForEach(lines, id: \.self) { Text(verbatim: $0).font(.subheadline).foregroundStyle(StrandPalette.textSecondary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "Exportar batimento (7 dias)").font(.headline).foregroundStyle(StrandPalette.textPrimary)
            Text(verbatim: "CSV com ts,bpm para ajustar os cálculos com seus dados reais.")
                .font(.footnote).foregroundStyle(StrandPalette.textTertiary)
            if let url = csvURL {
                ShareLink(item: url) {
                    Label { Text(verbatim: "Compartilhar CSV") } icon: { Image(systemName: "square.and.arrow.up") }
                }
            } else {
                Button { Task { await prepareCSV() } } label: { Text(verbatim: preparing ? "Preparando..." : "Preparar CSV") }
                    .disabled(preparing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Loading

    private func load() async {
        let nights = await repo.allSleepSessions(days: 14)
        let rhr = nights.last(where: { $0.restingHr != nil })?.restingHr.map(Double.init) ?? 60
        workoutText = await workoutLines(restingHR: rhr)
        liftText = await liftLines()
        sleepText = sleepLines(nights)
        loaded = true
    }

    private func workoutLines(restingHR: Double) async -> [String] {
        let rows = await repo.workoutRows(days: 30)
        guard let w = rows.filter({ $0.endTs - $0.startTs >= 600 }).max(by: { $0.startTs < $1.startTs }) else { return [] }
        let hr = await repo.hrSamples(from: w.startTs - 60, to: w.endTs + 130, limit: 30_000)
        guard !hr.isEmpty else { return [] }
        let p = IntermittentSession.analyze(hr, zones: profile.hrZoneSet, restingHR: restingHR)
        var out = ["\(w.sport) · \(Self.dateText(w.startTs)) · \((w.endTs - w.startTs) / 60) min"]
        out.append("Esforços intensos (zona 4-5): \(p.efforts.count)")
        if let r = p.meanRecoveryDrop60s { out.append("Queda média do BPM em 1 min: \(Int(r.rounded())) bpm") }
        let z = p.secondsPerZone
        out.append("Minutos por zona: " + (1...5).map { "Z\($0) \(z[$0] / 60)" }.joined(separator: " · "))
        out.append("Carga (estimativa): \(Int(p.load.rounded()))")
        return out
    }

    private func liftLines() async -> [String] {
        guard let store = await repo.storeHandle() else { return [] }
        let now = Int(Date().timeIntervalSince1970)
        let sessions = ((try? await store.liftSessions(deviceId: repo.deviceId, fromTs: now - 60 * 86_400, toTs: now)) ?? [])
            .filter { $0.endTs != nil }
        guard let s = sessions.max(by: { $0.startTs < $1.startTs }), let end = s.endTs,
              let sets = try? await store.liftSets(sessionId: s.id), !sets.isEmpty else { return [] }
        let hr = await repo.hrSamples(from: s.startTs - 60, to: end + 130, limit: 30_000)
        let per = PlusLiftHeartRate.perSet(sets, hr: hr)
        let peaks = per.compactMap { $0.peakBPM }
        let drops = per.compactMap { $0.restDrop }
        var out = ["\(Self.dateText(s.startTs)) · \(sets.count) séries"]
        if let m = peaks.max() { out.append("Pico de BPM em uma série: \(m)") }
        if !drops.isEmpty { out.append("Queda média do BPM no descanso: \(drops.reduce(0, +) / drops.count) bpm") }
        if let d = PlusLiftHeartRate.sessionDensityKgPerMin(sets) { out.append("Densidade: \(Int(d.rounded())) kg/min") }
        return out
    }

    private func sleepLines(_ sessions: [CachedSleepSession]) -> [String] {
        let nights = sessions.filter { $0.endTs - $0.effectiveStartTs >= 3 * 3600 }
        let timings = nights.map { NightTiming(bedSecOfDay: Self.secOfDay($0.effectiveStartTs),
                                                wakeSecOfDay: Self.secOfDay($0.endTs)) }
        guard let reg = SleepTiming.regularity(timings), let last = timings.last else { return [] }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        let series: [(day: String, totalSleepMin: Double?)] = nights.map { (day: fmt.string(from: Date(timeIntervalSince1970: TimeInterval($0.endTs))),
                                   totalSleepMin: Double($0.endTs - $0.effectiveStartTs) / 60) }
        let debt = SleepDebt.ledger(series: series)
        let plan = SleepTiming.plan(wakeSecOfDay: last.wakeSecOfDay,
                                    baseNeedHours: AnalyticsEngine.Rest.defaultNeedHours,
                                    debtMin: debt.isDebt ? debt.magnitudeMin : 0, dayEffort: nil)
        return ["Regularidade de horários: \(Int((reg * 100).rounded()))%",
                "Dívida de sono (tempo na cama, estimativa): \(Int(debt.magnitudeMin.rounded())) min",
                "Para acordar às \(Self.clock(last.wakeSecOfDay)), durma por volta de \(Self.clock(plan.bedSecOfDay)) (precisa de ~\(Int(plan.neededMin / 60)) h \(Int(plan.neededMin) % 60) min)"]
    }

    private func prepareCSV() async {
        preparing = true
        defer { preparing = false }
        let now = Int(Date().timeIntervalSince1970)
        let hr = await repo.hrSamples(from: now - 7 * 86_400, to: now, limit: 700_000)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("noop-plus-bpm.csv")
        guard (try? HeartRateCSV.encode(hr).write(to: url, atomically: true, encoding: .utf8)) != nil else { return }
        csvURL = url
    }

    // MARK: - Formatting

    private static func secOfDay(_ ts: Int) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(ts)))
        return (c.hour ?? 0) * 3600 + (c.minute ?? 0) * 60
    }

    private static func clock(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 3600, (sec % 3600) / 60)
    }

    private static func dateText(_ ts: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "dd/MM HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
#endif
