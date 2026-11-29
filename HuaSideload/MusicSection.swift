import SwiftUI

// Features tab: songs for the watch's own music player
struct MusicSection: View {
    @ObservedObject var link: WatchLink
    @State private var pickingMusic = false

    var body: some View {
        Section {
            if let status = link.musicUploadStatus {
                StatusCard(state: .working, title: L("Uploading music", "Müzik yükleniyor"), detail: status, progress: link.watchAppProgress)
            }
            Button { pickingMusic = true } label: {
                Label(L("Add songs from Files…", "Dosyalardan şarkı ekle…"), systemImage: "music.note.list")
            }
            .disabled(link.busy != nil)
            if let storage = link.musicStorage {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("Songs on the watch", "Saatteki şarkılar"))
                        Spacer()
                        Text("\(storage.songs) / \(storage.maxSongs)").foregroundStyle(.secondary).monospacedDigit()
                    }
                    ProgressView(value: Double(min(storage.songs, storage.maxSongs)), total: Double(max(storage.maxSongs, 1)))
                    Text(L("\(storage.freeMB) MB free", "\(storage.freeMB) MB boş")).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            } else {
                Button { link.loadMusicStorage() } label: {
                    Label(L("Check the watch's storage", "Saatin hafızasını kontrol et"), systemImage: "internaldrive")
                }
                .disabled(link.busy != nil)
            }
        } header: {
            HStack {
                Text(L("Music for the watch", "Saat için müzik"))
                Spacer()
                if link.musicStorage != nil {
                    Button { link.loadMusicStorage() } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(link.busy != nil)
                        .accessibilityLabel(L("Refresh", "Yenile"))
                }
            }
        } footer: {
            Text(L("Plays on the watch without the phone. MP3, M4A, FLAC, WAV…; not Spotify or Apple Music songs.",
                   "Saatte telefonsuz çalar. MP3, M4A, FLAC, WAV…; Spotify ve Apple Music şarkıları olmaz."))
        }
        .fileImporter(isPresented: $pickingMusic, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { link.uploadMusic(urls) }
        }
    }
}
