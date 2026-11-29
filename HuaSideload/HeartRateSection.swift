import SwiftUI

// Features tab: live heart rate from the watch, one pulse per heartbeat
struct HeartRateSection: View {
    @ObservedObject var link: WatchLink

    var body: some View {
        Section {
            HStack(spacing: 16) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.red)
                    .symbolEffect(.bounce, value: link.heartBeatCount)
                VStack(alignment: .leading, spacing: 2) {
                    Text(link.heartRate.map(String.init) ?? "--")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.default, value: link.heartRate)
                    Text(statusText).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 4)

            Button(link.heartStreaming ? L("Stop", "Durdur") : L("Start live heart rate", "Canlı nabzı başlat"),
                   systemImage: link.heartStreaming ? "stop.fill" : "waveform.path.ecg") {
                link.setHeartStreaming(!link.heartStreaming)
            }
        } header: {
            Text(L("Live heart rate", "Canlı nabız"))
        } footer: {
            Text(L("Wear the watch snugly and keep your arm still.", "Saati sıkıca tak, kolunu sabit tut."))
        }
    }

    private var statusText: String {
        guard link.heartStreaming else { return L("BPM · stopped", "BPM · durdu") }
        if let rr = link.lastRR { return L("BPM · last beat gap \(rr) ms", "BPM · son atış aralığı \(rr) ms") }
        return L("BPM · waiting for the watch…", "BPM · saat bekleniyor…")
    }
}
