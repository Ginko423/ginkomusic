import SwiftData
import SwiftUI

@main
struct GinkoMusiciOSApp: App {
    @StateObject private var store = AppStore()
    private let container = try! GinkoModelContainer.make()

    var body: some Scene {
        WindowGroup {
            iPhoneRootView(store: store)
                .modelContainer(container)
        }
    }
}

struct iPhoneRootView: View {
    @ObservedObject var store: AppStore
    @State private var showPlayer = false

    var body: some View {
        TabView {
            NavigationStack { HomeScreen(store: store) }
                .tabItem { Label("首页", systemImage: "house.fill") }
            NavigationStack { SearchScreen(store: store) }
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            NavigationStack { LibraryScreen(store: store) }
                .tabItem { Label("音乐库", systemImage: "square.stack.fill") }
        }
        .safeAreaInset(edge: .bottom) {
            MiniPlayerView(track: store.currentTrack, isPlaying: store.isPlaying, togglePlayback: store.togglePlayback)
                .padding(.horizontal)
                .onTapGesture { showPlayer = true }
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
            case "search": break
            case "downloads": break
            default: break
            }
        }
    }
}
