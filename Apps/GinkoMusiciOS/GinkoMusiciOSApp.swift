import GinkoMusicUI
import SwiftUI

@main
struct GinkoMusiciOSApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            iPhoneRootView(store: store)
        }
    }
}

struct iPhoneRootView: View {
    @ObservedObject var store: AppStore
    @State private var showPlayer = false
    @State private var selectedTab = 0
    @State private var libraryPath: [AppStore.LibrarySection] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { HomeScreen(store: store) }
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(0)
            NavigationStack { SearchScreen(store: store) }
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(1)
            NavigationStack(path: $libraryPath) { LibraryScreen(store: store) }
                .tabItem { Label("音乐库", systemImage: "square.stack.fill") }
                .tag(2)
        }
        .safeAreaInset(edge: .bottom) {
            if store.currentTrack != nil {
                MiniPlayerView(
                    track: store.currentTrack,
                    isPlaying: store.isPlaying,
                    elapsedTime: store.playbackTime,
                    duration: store.playbackDuration,
                    togglePlayback: store.togglePlayback
                )
                .padding(.horizontal)
                .onTapGesture { showPlayer = true }
            }
        }
        .sheet(isPresented: $showPlayer) {
            NavigationStack { NowPlayingScreen(store: store) }
                .presentationDetents([.large])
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
            guard let section = note.object as? String else { return }
            switch section {
            case "search": selectedTab = 1
            case "downloads":
                store.selectedSection = .downloads
                selectedTab = 2
                libraryPath = [.downloads]
            case "recent":
                selectedTab = 2
                libraryPath = [.history]
            default: selectedTab = 0
            }
        }
    }
}
