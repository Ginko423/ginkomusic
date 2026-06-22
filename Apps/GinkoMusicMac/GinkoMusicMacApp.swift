import SwiftData
import SwiftUI

@main
struct GinkoMusicMacApp: App {
    @StateObject private var store = AppStore()
    private let container = try! GinkoModelContainer.make()

    var body: some Scene {
        WindowGroup {
            MacRootView(store: store)
                .modelContainer(container)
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
                content
                    .inspector(isPresented: $showInspector) {
                        LyricsView(
                            document: store.lyrics,
                            playbackTime: store.audioPlayer.elapsedTime,
                            seek: store.audioPlayer.seek
                        )
                        .inspectorColumnWidth(min: 260, ideal: 320, max: 420)
                    }
            }
            Divider()
            MiniPlayerView(track: store.currentTrack, isPlaying: store.isPlaying, togglePlayback: store.togglePlayback)
                .padding(10)
        }
        .toolbar {
            ToolbarItem { Button { showInspector.toggle() } label: { Image(systemName: "sidebar.trailing") } }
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
        default: LibraryScreen(store: store)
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
