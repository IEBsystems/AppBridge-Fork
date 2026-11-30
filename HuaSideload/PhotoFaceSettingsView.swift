import SwiftUI

// Layout of the Gallery face, applied to the photo already on the watch. Values found by trying them on a GT 3 SE.
struct PhotoFaceSettingsView: View {
    @ObservedObject var link: WatchLink
    @State private var draft: PhotoWatchFace.Settings?

    // Face style 6 shows the photo only; the style before hiding comes back when the time is shown again
    static let photoOnlyStyle = PhotoWatchFace.photoOnlyStyle
    @AppStorage("photoFaceVisibleStyle") private var visibleStyle = 4

    private static let layouts: [(Int, String, String)] = [
        (1, "Time on top", "Saat üstte"),
        (2, "Time at the bottom", "Saat altta"),
        (3, "Time on top, value at the bottom", "Saat üstte, bilgi altta"),
    ]
    private static let values: [(Int, String, String, String)] = [
        (8, "Nothing", "Hiçbiri", "minus"),
        (1, "Steps", "Adım", "figure.walk"),
        (2, "Stand", "Ayakta kalma", "figure.stand"),
        (3, "Exercise", "Egzersiz süresi", "stopwatch"),
        (4, "Heart rate", "Nabız", "heart"),
        (5, "Stress", "Stres", "waveform.path"),
        (6, "Calories", "Kalori", "flame"),
        (7, "Battery", "Pil", "battery.75percent"),
    ]

    var body: some View {
        List {
            if let current = draft {
                Section(L("Show", "Göster")) {
                    row(L("Photo with the time", "Fotoğraf ve saat"), icon: "clock", selected: current.style != Self.photoOnlyStyle) {
                        update { if $0.style == Self.photoOnlyStyle { $0.style = visibleStyle } }
                    }
                    row(L("Photo only", "Sadece fotoğraf"), icon: "photo", selected: current.style == Self.photoOnlyStyle) {
                        update {
                            if $0.style != Self.photoOnlyStyle { visibleStyle = $0.style }
                            $0.style = Self.photoOnlyStyle
                        }
                    }
                }
                if current.style != Self.photoOnlyStyle {
                    Section(L("Layout", "Düzen")) {
                        ForEach(Self.layouts, id: \.0) { value, en, tr in
                            row(L(en, tr), icon: nil, selected: current.photo.layout == value) { update { $0.photo.layout = value } }
                        }
                    }
                    Section(L("Time style", "Saat stili")) {
                        // Face style 1...5 change how the time looks; 0 is refused, 6 and up hide it (photo only)
                        ForEach(1..<6, id: \.self) { value in
                            row(L("Style \(value)", "Stil \(value)"), icon: nil, selected: current.style == value) {
                                visibleStyle = value
                                update { $0.style = value }
                            }
                        }
                    }
                    Section(L("Shown with the time", "Saatle birlikte")) {
                        ForEach(Self.values, id: \.0) { value, en, tr, icon in
                            row(L(en, tr), icon: icon, selected: current.valueType == value) { update { $0.valueType = value } }
                        }
                    }
                }
                if current.photoNames.isEmpty {
                    Text(L("Send a photo first.", "Önce bir fotoğraf gönder.")).foregroundStyle(.secondary)
                }
            } else {
                HStack { ProgressView(); Text(L("Reading from the watch…", "Saatten okunuyor…")).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(L("Face layout", "Kadran düzeni"))
        .disabled(link.busy != nil && draft != nil)
        .onAppear {
            if let current = link.photoFaceSettings { draft = current }
            link.loadPhotoFaceSettings()
        }
        .onChange(of: link.photoFaceSettings) { _, new in if let new { draft = new } }
    }

    // Changes take effect on the watch right away
    private func update(_ change: (inout PhotoWatchFace.Settings) -> Void) {
        guard var settings = draft, !settings.photoNames.isEmpty else { return }
        change(&settings)
        settings.photo.portrait = 0   // anything else brings back the factory photo
        draft = settings
        link.applyPhotoFaceSettings(settings)
    }

    private func row(_ title: String, icon: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                if let icon { Image(systemName: icon).frame(width: 24).foregroundStyle(.secondary) }
                Text(title).foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
        }
    }
}
