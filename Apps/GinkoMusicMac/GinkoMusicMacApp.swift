import GinkoMusicUI
import SwiftUI

@main
struct GinkoMusicMacApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MacRootView(store: store)
                .frame(minWidth: 960, minHeight: 640)
        }
        .commands {
            CommandMenu("播放") {
                Button(store.isPlaying ? "暂停" : "播放") { store.togglePlayback() }
                    .keyboardShortcut(.space, modifiers: [])
            }
            CommandGroup(after: .sidebar) {
                Button("快速搜索") { store.selectedSection = .search }
                    .keyboardShortcut("k", modifiers: .command)
            }
        }
    }
}

struct MacRootView: View {
    @ObservedObject var store: AppStore
    @State private var showInspector = true

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                List(AppStore.LibrarySection.allCases, selection: $store.selectedSection) { section in
                    Label(section.rawValue, systemImage: icon(for: section)).tag(section)
                }
                .navigationTitle("GinkoMusic")
            } detail: {
                NavigationStack {
                    content
                }
                    .inspector(isPresented: $showInspector) {
                        LyricsView(
                            document: store.lyrics,
                            playbackTime: store.playbackTime,
                            seek: { value in store.seek(to: value) }
                        )
                        .inspectorColumnWidth(min: 260, ideal: 320, max: 420)
                    }
            }
            Divider()
            MacPlaybackBar(store: store)
                .padding(10)
        }
        .toolbar {
            ToolbarItem { Button { showInspector.toggle() } label: { Image(systemName: "sidebar.trailing") } }
        }
        .alert("GinkoMusic", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好") {}
        } message: {
            Text(store.errorMessage ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .openGinkoSection)) { note in
            switch note.object as? String {
            case "search": store.selectedSection = .search
            case "downloads": store.selectedSection = .downloads
            case "recent": store.selectedSection = .history
            default: store.selectedSection = .home
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch store.selectedSection {
        case .home: HomeScreen(store: store)
        case .search: SearchScreen(store: store)
        case .settings: SettingsScreen(store: store)
        case .favorites, .playlists, .albums, .artists, .downloads, .history:
            SectionDetailScreen(store: store, section: store.selectedSection)
        }
    }

    private func icon(for section: AppStore.LibrarySection) -> String {
        switch section {
        case .home: "house"
        case .search: "magnifyingglass"
        case .favorites: "heart"
        case .playlists: "music.note.list"
        case .albums: "square.stack"
        case .artists: "music.mic"
        case .downloads: "arrow.down.circle"
        case .history: "clock"
        case .settings: "gear"
        }
    }
}

private struct MacPlaybackBar: View {
    @ObservedObject var store: AppStore

    var body: some View {
        HStack(spacing: 16) {
            ArtworkView(url: store.currentTrack?.artworkURL, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(store.currentTrack?.displayTitle ?? "未在播放")
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(store.currentTrack?.displayArtist ?? "选择一首歌曲")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 180, alignment: .leading)

            Button(action: store.previousTrack) {
                Image(systemName: "backward.fill")
            }
            .disabled(store.currentTrack == nil)

            Button(action: store.togglePlayback) {
                Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title)
            }
            .disabled(store.currentTrack == nil)

            Button(action: { store.nextTrack() }) {
                Image(systemName: "forward.fill")
            }
            .disabled(store.currentTrack == nil)

            VStack(spacing: 3) {
                Slider(
                    value: Binding(
                        get: { min(store.playbackTime, max(store.playbackDuration, 0)) },
                        set: { value in store.seek(to: value) }
                    ),
                    in: 0...max(store.playbackDuration, 1)
                )
                .disabled(store.currentTrack == nil)
                .accessibilityLabel("播放进度")
                HStack {
                    Text(formatTime(store.playbackTime))
                    Spacer()
                    Text(formatTime(store.playbackDuration))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            Button(action: store.cyclePlaybackMode) {
                Label(modeTitle, systemImage: modeIcon)
            }
            .help("点击切换播放模式")
            .fixedSize()
        }
        .buttonStyle(.plain)
    }

    private var modeTitle: String {
        switch store.playbackMode {
        case .sequential: "顺序播放"
        case .repeatAll: "顺序循环"
        case .repeatOne: "单曲循环"
        case .shuffle: "随机播放"
        }
    }

    private var modeIcon: String {
        switch store.playbackMode {
        case .sequential: "arrow.right"
        case .repeatAll: "repeat"
        case .repeatOne: "repeat.1"
        case .shuffle: "shuffle"
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "0:00" }
        return "\(Int(seconds) / 60):\(String(format: "%02d", Int(seconds) % 60))"
    }
}
