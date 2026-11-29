import SwiftUI
import Charts

// Health tab: live heart rate plus what the watch measured (today's activity, heart rate and SpO2 over 24 hours)
struct HealthSections: View {
    @ObservedObject var link: WatchLink

    private var heartSamples: [(Date, Int)] {
        link.healthSamples.compactMap { s in s.heartRate.flatMap { $0 > 0 && $0 < 250 ? (s.time, $0) : nil } }
    }
    // Gaps over 15 minutes (watch off the wrist) split the line instead of drawing a straight bridge
    private var heartSegments: [(time: Date, bpm: Int, segment: Int)] {
        var segment = 0
        var previous: Date?
        return heartSamples.map { time, bpm in
            if let previous, time.timeIntervalSince(previous) > 15 * 60 { segment += 1 }
            previous = time
            return (time, bpm, segment)
        }
    }
    private var spo2Samples: [(Date, Int)] {
        link.healthSamples.compactMap { s in s.spo2.flatMap { $0 >= 70 && $0 <= 100 ? (s.time, $0) : nil } }
    }
    private var restingHeartRate: Int? { link.healthSamples.last { ($0.restingHeartRate ?? 0) > 0 }?.restingHeartRate }

    var body: some View {
        HeartRateSection(link: link)

        Section {
            if let totals = link.healthTotals {
                HStack {
                    tile(L("Steps", "Adım"), "\(totals.steps)", "figure.walk", .green)
                    tile(L("Calories", "Kalori"), "\(totals.calories >= 10_000 ? totals.calories / 1000 : totals.calories)", "flame.fill", .orange)
                    tile("km", String(format: "%.1f", Double(totals.distance) / 1000), "location.fill", .blue)
                }
            } else {
                placeholder
            }
        } header: {
            Text(L("Today", "Bugün"))
        }

        Section {
            if heartSamples.isEmpty {
                placeholder
            } else {
                summary(heartSamples.map(\.1), unit: "BPM", extra: restingHeartRate.map { L("Resting \($0)", "Dinlenme \($0)") })
                Chart(heartSegments, id: \.time) { point in
                    LineMark(x: .value("", point.time), y: .value("BPM", point.bpm), series: .value("", point.segment))
                        .foregroundStyle(.red)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: ((heartSamples.map(\.1).min() ?? 40) - 10)...((heartSamples.map(\.1).max() ?? 120) + 10))
                .frame(height: 140)
            }
        } header: {
            Text(L("Heart rate · 24 h", "Nabız · 24 saat"))
        }

        Section {
            if spo2Samples.isEmpty {
                placeholder
            } else {
                summary(spo2Samples.map(\.1), unit: "%", extra: nil)
                Chart(spo2Samples, id: \.0) { time, value in
                    PointMark(x: .value("", time), y: .value("%", value))
                        .foregroundStyle(.cyan)
                }
                .chartYScale(domain: 85...100)
                .frame(height: 120)
            }
        } header: {
            Text(L("Blood oxygen · 24 h", "Kan oksijeni · 24 saat"))
        } footer: {
            Text(footerText)
        }
    }

    private var footerText: String {
        if link.healthLoading { return L("Reading from the watch…", "Saatten okunuyor…") }
        if let error = link.healthError { return error }
        if let updated = link.healthUpdated {
            return L("Updated \(updated.formatted(date: .omitted, time: .shortened)). Pull down to refresh.",
                     "\(updated.formatted(date: .omitted, time: .shortened)) itibarıyla. Yenilemek için aşağı çek.")
        }
        return ""
    }

    @ViewBuilder private var placeholder: some View {
        if link.healthLoading {
            HStack { ProgressView(); Text(L("Reading from the watch…", "Saatten okunuyor…")).foregroundStyle(.secondary) }
        } else {
            Text(L("No data yet", "Henüz veri yok")).foregroundStyle(.secondary)
        }
    }

    private func tile(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.title3.weight(.bold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func summary(_ values: [Int], unit: String, extra: String?) -> some View {
        let average = values.reduce(0, +) / max(values.count, 1)
        return HStack(alignment: .firstTextBaseline) {
            Text("\(values.last ?? 0)").font(.largeTitle.weight(.bold)).monospacedDigit()
            Text(unit).foregroundStyle(.secondary)
            Spacer()
            VStack(alignment: .trailing) {
                Text(L("min \(values.min() ?? 0) · avg \(average) · max \(values.max() ?? 0)",
                       "en az \(values.min() ?? 0) · ort \(average) · en çok \(values.max() ?? 0)"))
                if let extra { Text(extra) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
