import GinkoMusicUI
import MusicDomain
import SwiftUI
import UniformTypeIdentifiers

struct HomeScreen: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(store.homeSnapshot.sections) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(section.title).font(.title2.bold())
                        if section.tracks.isEmpty {
                            ContentUnavailableView("还没有内容", systemImage: "music.note.list")
                                .frame(minHeight: 130)
                        } else {
                            ForEach(section.tracks) { track in
                                TrackRow(track: track) { Task { await store.play(track) } }
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("GinkoMusic")
    }
}

struct SearchScreen: View {
    @ObservedObject var store: AppStore

    var body: some View {
        List {
            if store.isSearching {
                ProgressView().frame(maxWidth: .infinity)
            }
            let groups = SearchGroups(tracks: store.searchResults)
            if !groups.tracks.isEmpty {
                Section("歌曲") {
                    ForEach(groups.tracks) { track in
                        TrackRow(track: track) { Task { await store.play(track) } }
                            .swipeActions {
                                Button("收藏") { Task { await store.favorite(track) } }
                                Button("下载") { Task { await store.download(track) } }
                            }
                    }
                }
                Section("歌手") {
                    ForEach(groups.artists) { artist in
                        Label(artist.name, systemImage: "music.mic")
                    }
                }
                Section("专辑") {
                    ForEach(groups.albums) { album in
                        Label(album.title, systemImage: "square.stack")
                    }
                }
            }
        }
        .searchable(text: $store.searchText, prompt: "歌曲、歌手或专辑")
        .onSubmit(of: .search) { Task { await store.search() } }
        .navigationTitle("搜索")
    }
}

struct LibraryScreen: View {
    @ObservedObject var store: AppStore
    @State private var playlistName = ""
    @State private var editingTrack: Track?

    var body: some View {
        List {
            Section("音乐库") {
                NavigationLink("喜欢的歌曲", value: AppStore.LibrarySection.favorites)
                NavigationLink("歌单", value: AppStore.LibrarySection.playlists)
                NavigationLink("专辑", value: AppStore.LibrarySection.albums)
                NavigationLink("歌手", value: AppStore.LibrarySection.artists)
                NavigationLink("已下载", value: AppStore.LibrarySection.downloads)
                NavigationLink("播放历史", value: AppStore.LibrarySection.history)
            }
            Section("新建歌单") {
                TextField("歌单名称", text: $playlistName)
                Button("创建") {
                    let name = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    Task { await store.createPlaylist(name: name) }
                    playlistName = ""
                }
                ForEach(store.playlists) { playlist in
                    Label("\(playlist.name) · \(playlist.trackIDs.count) 首", systemImage: "music.note.list")
                }
            }
            Section("本机歌曲") {
                ForEach(store.tracks) { track in
                    TrackRow(track: track) { Task { await store.play(track) } }
                        .contextMenu {
                            Button("编辑歌曲信息") { editingTrack = track }
                            ForEach(store.playlists) { playlist in
                                Button("加入 \(playlist.name)") { Task { await store.add(track, to: playlist) } }
                            }
                        }
                }
            }
        }
        .navigationTitle("音乐库")
        .navigationDestination(for: AppStore.LibrarySection.self) { section in
            SectionDetailScreen(store: store, section: section)
        }
        .sheet(item: $editingTrack) { track in
            NavigationStack { TrackEditorView(store: store, track: track) }
        }
    }
}

struct SectionDetailScreen: View {
    @ObservedObject var store: AppStore
    let section: AppStore.LibrarySection

    var body: some View {
        List {
            switch section {
            case .artists:
                ForEach(SearchGroups(tracks: store.tracks).artists) { artist in
                    Label(artist.name, systemImage: "music.mic")
                }
            case .albums:
                ForEach(SearchGroups(tracks: store.tracks).albums) { album in
                    Label(album.title, systemImage: "square.stack")
                }
            case .downloads:
                ForEach(store.tracks.filter(\.isAvailableOffline)) { track in
                    TrackRow(track: track) { Task { await store.play(track) } }
                }
            default:
                ForEach(store.tracks) { track in
                    TrackRow(track: track) { Task { await store.play(track) } }
                }
            }
        }
        .navigationTitle(section.rawValue)
    }
}

struct TrackEditorView: View {
    @ObservedObject var store: AppStore
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var artist: String
    @State private var album: String

    init(store: AppStore, track: Track) {
        self.store = store
        self.track = track
        _title = State(initialValue: track.displayTitle)
        _artist = State(initialValue: track.displayArtist)
        _album = State(initialValue: track.displayAlbum ?? "")
    }

    var body: some View {
        Form {
            TextField("标题", text: $title)
            TextField("歌手", text: $artist)
            TextField("专辑", text: $album)
            Button("保存") {
                Task {
                    await store.editTrack(
                        track,
                        overrides: UserTrackOverrides(
                            title: title,
                            artistNames: artist.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
                            albumTitle: album
                        )
                    )
                    dismiss()
                }
            }
        }
        .padding()
        .navigationTitle("编辑歌曲信息")
    }
}

struct NowPlayingScreen: View {
    @ObservedObject var store: AppStore
    @State private var mode = 0

    var body: some View {
        VStack(spacing: 24) {
            Picker("显示", selection: $mode) {
                Text("封面").tag(0)
                Text("歌词").tag(1)
                Text("队列").tag(2)
            }
            .pickerStyle(.segmented)
            if mode == 0 {
                Spacer()
                ArtworkView(url: store.currentTrack?.artworkURL, size: 280)
                Text(store.currentTrack?.displayTitle ?? "未在播放").font(.title.bold())
                Text(store.currentTrack?.displayArtist ?? "").foregroundStyle(.secondary)
                Spacer()
            } else if mode == 1 {
                LyricsView(document: store.lyrics, playbackTime: store.audioPlayer.elapsedTime) {
                    store.audioPlayer.seek(to: $0)
                }
            } else {
                List(store.queue.tracks) { TrackRow(track: $0) { Task { await store.play($0) } } }
            }
            Button(action: store.togglePlayback) {
                Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 58))
            }
            .buttonStyle(.plain)
            HStack {
                SystemRoutePicker()
                    .frame(width: 44, height: 44)
                Menu {
                    Button("15 分钟") { store.setSleepTimer(minutes: 15) }
                    Button("30 分钟") { store.setSleepTimer(minutes: 30) }
                    Button("45 分钟") { store.setSleepTimer(minutes: 45) }
                    Button("60 分钟") { store.setSleepTimer(minutes: 60) }
                    Button("关闭") { store.setSleepTimer(minutes: nil) }
                } label: {
                    Label(store.sleepTimerLabel ?? "睡眠定时器", systemImage: "moon.zzz")
                }
            }
        }
        .padding()
        .navigationTitle("正在播放")
    }
}

struct SettingsScreen: View {
    @ObservedObject var store: AppStore
    @State private var musicU = ""
    @AppStorage("onlineQuality") private var onlineQuality = "lossless"
    @AppStorage("downloadQuality") private var downloadQuality = "lossless"
    @AppStorage("crossfade") private var crossfade = 0.0
    @AppStorage("normalizeVolume") private var normalizeVolume = true
    @State private var importingAudio = false
    @State private var importingBackup = false
    @State private var exportingBackup = false
    @State private var backupPassword = ""
    @State private var backupDocument = BackupFileDocument(data: Data())

    var body: some View {
        Form {
            Section("网易云") {
                SecureField("MUSIC_U（可选）", text: $musicU)
                Button("保存凭据") { store.saveMusicU(musicU) }
            }
            Section("播放") {
                Picker("在线播放音质", selection: $onlineQuality) {
                    Text("标准").tag("standard")
                    Text("高音质").tag("higher")
                    Text("无损").tag("lossless")
                    Text("Hi-Res").tag("hires")
                }
                Picker("下载音质", selection: $downloadQuality) {
                    Text("标准").tag("standard")
                    Text("高音质").tag("higher")
                    Text("无损").tag("lossless")
                    Text("Hi-Res").tag("hires")
                }
                Toggle("音量均衡", isOn: $normalizeVolume)
                Slider(value: $crossfade, in: 0...12, step: 1) {
                    Text("淡入淡出")
                }
            }
            Section("数据") {
                SecureField("备份密码（可选）", text: $backupPassword)
                Button("导入本地音频…") { importingAudio = true }
                Button("导出音乐库备份…") {
                    do {
                        backupDocument = BackupFileDocument(data: try store.backupData(password: backupPassword))
                        exportingBackup = true
                    } catch {
                        store.errorMessage = "备份失败"
                    }
                }
                Button("恢复音乐库备份…") { importingBackup = true }
            }
        }
        .navigationTitle("设置")
        .fileImporter(
            isPresented: $importingAudio,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { Task { await store.importFiles(urls) } }
        }
        .fileImporter(
            isPresented: $importingBackup,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do { try await store.restore(data: Data(contentsOf: url), password: backupPassword) }
                catch { store.errorMessage = "恢复失败：密码错误或备份损坏" }
            }
        }
        .fileExporter(
            isPresented: $exportingBackup,
            document: backupDocument,
            contentType: .data,
            defaultFilename: "GinkoMusic-Backup"
        ) { _ in }
    }
}

struct BackupFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
