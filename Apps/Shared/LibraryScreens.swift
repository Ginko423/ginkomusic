import DownloadCore
import GinkoMusicUI
import MusicDomain
import MusicSource
import PlayerCore
import SwiftUI
import UniformTypeIdentifiers

struct NavigableTrackRow: View {
    @ObservedObject var store: AppStore
    let track: Track
    var queue: [Track]? = nil

    var body: some View {
        HStack(spacing: 12) {
            Button { Task { await store.play(track, in: queue) } } label: {
                ArtworkView(url: track.artworkURL, size: 44)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Button(track.displayTitle) {
                    Task { await store.play(track, in: queue) }
                }
                .buttonStyle(.plain)
                .fontWeight(.medium)
                .lineLimit(1)

                HStack(spacing: 5) {
                    ForEach(Array(track.linkedArtists.prefix(2).enumerated()), id: \.element.id) { index, artist in
                        if index > 0 { Text("·").foregroundStyle(.tertiary) }
                        NavigationLink(value: artist) {
                            Text(artist.name)
                        }
                        .buttonStyle(.plain)
                    }
                    if let album = track.linkedAlbum {
                        Text("·").foregroundStyle(.tertiary)
                        NavigationLink(value: album) {
                            Text(album.title)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer()
            if track.isAvailableOffline {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("已下载")
            }
        }
        .contentShape(Rectangle())
    }
}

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
                                NavigableTrackRow(store: store, track: track, queue: section.tracks)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("GinkoMusic")
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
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
                        HStack {
                            NavigableTrackRow(store: store, track: track, queue: groups.tracks)
                            Menu {
                                Button(store.favoriteTrackIDs.contains(track.id) ? "取消收藏" : "收藏歌曲") {
                                    Task { await store.favorite(track) }
                                }
                                Button("下载") { Task { await store.download(track) } }
                                if !store.playlists.isEmpty {
                                    Divider()
                                    ForEach(store.playlists) { playlist in
                                        Button("加入 \(playlist.name)") {
                                            Task { await store.add(track, to: playlist) }
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .menuStyle(.borderlessButton)
                        }
                            .swipeActions {
                                Button(store.favoriteTrackIDs.contains(track.id) ? "取消收藏" : "收藏") {
                                    Task { await store.favorite(track) }
                                }
                                Button("下载") { Task { await store.download(track) } }
                            }
                            .contextMenu {
                                Button(store.favoriteTrackIDs.contains(track.id) ? "取消收藏" : "收藏歌曲") {
                                    Task { await store.favorite(track) }
                                }
                                Button("下载") { Task { await store.download(track) } }
                            }
                    }
                }
                Section("歌手") {
                    ForEach(groups.artists) { artist in
                        NavigationLink(value: artist) {
                            Label(artist.name, systemImage: "music.mic")
                        }
                    }
                }
                Section("专辑") {
                    ForEach(groups.albums) { album in
                        NavigationLink(value: album) {
                            Label(album.title, systemImage: "square.stack")
                        }
                    }
                }
            }
        }
        .searchable(text: $store.searchText, prompt: "歌曲、歌手或专辑")
        .onSubmit(of: .search) { Task { await store.search() } }
        .navigationTitle("搜索")
        .toolbar {
            Button("搜索") { Task { await store.search() } }
                .disabled(store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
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
                NavigationLink("设置", value: AppStore.LibrarySection.settings)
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
                    NavigationLink(value: playlist) {
                        Label("\(playlist.name) · \(playlist.trackIDs.count) 首", systemImage: "music.note.list")
                    }
                }
            }
            Section("本机歌曲") {
                ForEach(store.tracks) { track in
                    NavigableTrackRow(store: store, track: track, queue: store.tracks)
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
        .navigationDestination(for: Playlist.self) {
            PlaylistDetailScreen(store: store, playlist: $0)
        }
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
        .sheet(item: $editingTrack) { track in
            NavigationStack { TrackEditorView(store: store, track: track) }
        }
    }
}

struct SectionDetailScreen: View {
    @ObservedObject var store: AppStore
    let section: AppStore.LibrarySection
    @State private var playlistName = ""

    var body: some View {
        Group {
            if section == .settings {
                SettingsScreen(store: store)
            } else {
                List {
                    switch section {
                    case .favorites:
                        ForEach(store.tracks.filter { store.favoriteTrackIDs.contains($0.id) }) { track in
                            NavigableTrackRow(
                                store: store,
                                track: track,
                                queue: store.tracks.filter { store.favoriteTrackIDs.contains($0.id) }
                            )
                        }
                    case .artists:
                        ForEach(store.favoriteArtists) { artist in
                            NavigationLink(value: artist) {
                                Label(artist.name, systemImage: "music.mic")
                            }
                        }
                    case .albums:
                        ForEach(store.favoriteAlbums) { album in
                            NavigationLink(value: album) {
                                Label(album.title, systemImage: "square.stack")
                            }
                        }
                    case .downloads:
                        ForEach(store.downloads) { record in
                            DownloadRow(store: store, record: record)
                        }
                    case .history:
                        ForEach(store.playbackHistory) { entry in
                            if let track = store.tracks.first(where: { $0.id == entry.trackID }) {
                                NavigableTrackRow(
                                    store: store,
                                    track: track,
                                    queue: store.playbackHistory.compactMap { entry in
                                        store.tracks.first { $0.id == entry.trackID }
                                    }
                                )
                            }
                        }
                    case .playlists:
                        Section("新建歌单") {
                            TextField("歌单名称", text: $playlistName)
                            Button("创建") {
                                let name = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !name.isEmpty else { return }
                                Task { await store.createPlaylist(name: name) }
                                playlistName = ""
                            }
                        }
                        Section("我的歌单") {
                        ForEach(store.playlists) { playlist in
                            NavigationLink(playlist.name, value: playlist)
                        }
                        }
                    default:
                        ForEach(store.tracks) { track in
                            NavigableTrackRow(store: store, track: track, queue: store.tracks)
                        }
                    }
                }
            }
        }
        .navigationTitle(section.rawValue)
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
        .navigationDestination(for: Playlist.self) {
            PlaylistDetailScreen(store: store, playlist: $0)
        }
    }
}

struct DownloadRow: View {
    @ObservedObject var store: AppStore
    let record: DownloadRecord

    private var track: Track? {
        store.tracks.first { $0.id == record.trackID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let track {
                NavigableTrackRow(
                    store: store,
                    track: track,
                    queue: record.state == .completed ? store.tracks.filter(\.isAvailableOffline) : store.tracks
                )
            }
            HStack {
                Text(statusText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if record.state == .downloading {
                    Button("暂停") { store.pauseDownload(record) }
                } else if record.state == .paused || record.state == .failed {
                    Button("继续") { store.resumeDownload(record) }
                }
                Button("删除", role: .destructive) { store.deleteDownload(record) }
            }
            if record.state == .downloading {
                ProgressView(value: progress)
            }
        }
        .padding(.vertical, 4)
    }

    private var progress: Double {
        guard let total = record.totalBytes, total > 0 else { return 0 }
        return min(Double(record.receivedBytes) / Double(total), 1)
    }

    private var statusText: String {
        switch record.state {
        case .queued: "等待下载"
        case .downloading: "\(Int(progress * 100))%"
        case .paused: "已暂停"
        case .verifying: "正在校验"
        case .completed: "已下载"
        case .failed: "失败"
        case .damaged: "文件损坏"
        }
    }
}

struct PlaylistDetailScreen: View {
    @ObservedObject var store: AppStore
    let playlist: Playlist

    private var currentPlaylist: Playlist {
        store.playlists.first(where: { $0.id == playlist.id }) ?? playlist
    }

    var tracks: [Track] {
        currentPlaylist.trackIDs.compactMap { id in store.tracks.first { $0.id == id } }
    }

    var body: some View {
        List(tracks) { track in
            NavigableTrackRow(store: store, track: track, queue: tracks)
                .swipeActions {
                    Button("移出", role: .destructive) { store.remove(track, from: currentPlaylist) }
                }
        }
        .navigationTitle(playlist.name)
        .toolbar {
            if let first = tracks.first {
                Button("播放") { Task { await store.play(first, in: tracks) } }
            }
            Button("下载全部") { store.downloadAll(tracks) }
            Button("删除歌单", role: .destructive) { store.deletePlaylist(playlist) }
        }
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
    }
}

struct ArtistDetailScreen: View {
    @ObservedObject var store: AppStore
    let artist: Artist
    @State private var detail: ArtistDetail?
    @State private var loading = true

    var body: some View {
        List {
            Section {
                HStack(spacing: 18) {
                    ArtworkView(url: detail?.artist.artworkURL ?? artist.artworkURL, size: 96)
                    VStack(alignment: .leading) {
                        Text(detail?.artist.name ?? artist.name).font(.title.bold())
                        if let biography = detail?.artist.biography, !biography.isEmpty {
                            Text(biography).foregroundStyle(.secondary).lineLimit(4)
                        }
                        Button(
                            store.favoriteArtists.contains(where: {
                                ($0.sourceID ?? $0.id.uuidString) == ((detail?.artist ?? artist).sourceID ?? (detail?.artist ?? artist).id.uuidString)
                            }) ? "取消关注" : "关注歌手"
                        ) { store.favorite(detail?.artist ?? artist) }
                    }
                }
            }
            if loading {
                ProgressView()
            }
            if let detail {
                Section("热门歌曲") {
                    ForEach(detail.hotSongs) { track in
                        NavigableTrackRow(store: store, track: track, queue: detail.hotSongs)
                    }
                }
                Section("专辑") {
                    ForEach(detail.albums) { album in
                        NavigationLink(value: album) { Text(album.title) }
                    }
                }
            }
        }
        .navigationTitle(artist.name)
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
        .task {
            do { detail = try await store.loadArtist(artist) }
            catch { store.errorMessage = "加载歌手失败：\(error.localizedDescription)" }
            loading = false
        }
    }
}

struct AlbumDetailScreen: View {
    @ObservedObject var store: AppStore
    let album: Album
    @State private var detail: Album?
    @State private var loading = true

    var body: some View {
        List {
            Section {
                HStack(spacing: 18) {
                    ArtworkView(url: detail?.artworkURL ?? album.artworkURL, size: 96)
                    VStack(alignment: .leading) {
                        Text(detail?.title ?? album.title).font(.title.bold())
                        Text((detail ?? album).artists.map(\.name).joined(separator: ", "))
                            .foregroundStyle(.secondary)
                        Button(
                            store.favoriteAlbums.contains(where: {
                                ($0.sourceID ?? $0.id.uuidString) == ((detail ?? album).sourceID ?? (detail ?? album).id.uuidString)
                            }) ? "取消收藏" : "收藏专辑"
                        ) { store.favorite(detail ?? album) }
                    }
                }
            }
            if loading {
                ProgressView()
            }
            ForEach((detail ?? album).tracks) { track in
                NavigableTrackRow(store: store, track: track, queue: (detail ?? album).tracks)
                    .contextMenu {
                        Button("下载") { Task { await store.download(track) } }
                    }
            }
        }
        .navigationTitle(album.title)
        .toolbar {
            Button("下载全部") { store.downloadAll((detail ?? album).tracks) }
        }
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
        .task {
            do { detail = try await store.loadAlbum(album) }
            catch { store.errorMessage = "加载专辑失败：\(error.localizedDescription)" }
            loading = false
        }
    }
}

struct TrackEditorView: View {
    @ObservedObject var store: AppStore
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var artist: String
    @State private var album: String
    @State private var year: String
    @State private var trackNumber: String
    @State private var lyrics: String
    @State private var importingArtwork = false

    init(store: AppStore, track: Track) {
        self.store = store
        self.track = track
        _title = State(initialValue: track.displayTitle)
        _artist = State(initialValue: track.displayArtist)
        _album = State(initialValue: track.displayAlbum ?? "")
        _year = State(initialValue: track.userOverrides.releaseYear.map(String.init) ?? "")
        _trackNumber = State(initialValue: track.userOverrides.trackNumber.map(String.init) ?? "")
        _lyrics = State(initialValue: store.lyricsText(for: track))
    }

    var body: some View {
        Form {
            TextField("标题", text: $title)
            TextField("歌手", text: $artist)
            TextField("专辑", text: $album)
            TextField("年份", text: $year)
            TextField("曲目编号", text: $trackNumber)
            Button("更换封面…") { importingArtwork = true }
            Section("歌词（支持 LRC 时间轴）") {
                TextEditor(text: $lyrics)
                    .frame(minHeight: 180)
                    .font(.system(.body, design: .monospaced))
            }
            Button("保存") {
                Task {
                    await store.editTrack(
                        track,
                        overrides: UserTrackOverrides(
                            title: title,
                            artistNames: artist.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
                            albumTitle: album,
                            releaseYear: Int(year),
                            trackNumber: Int(trackNumber)
                        )
                    )
                    await store.saveEditedLyrics(lyrics, for: track)
                    dismiss()
                }
            }
        }
        .padding()
        .navigationTitle("编辑歌曲信息")
        .fileImporter(
            isPresented: $importingArtwork,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do { await store.saveEditedArtwork(try Data(contentsOf: url), for: track) }
                catch { store.errorMessage = "读取封面失败：\(error.localizedDescription)" }
            }
        }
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
                if let track = store.currentTrack {
                    HStack {
                        ForEach(track.linkedArtists) { artist in
                            NavigationLink(value: artist) { Text(artist.name) }
                        }
                        if let album = track.linkedAlbum {
                            Text("·").foregroundStyle(.tertiary)
                            NavigationLink(value: album) { Text(album.title) }
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                Spacer()
            } else if mode == 1 {
                LyricsView(document: store.lyrics, playbackTime: store.playbackTime) {
                    store.seek(to: $0)
                }
            } else {
                List(store.queue.tracks) { track in
                    NavigableTrackRow(store: store, track: track, queue: store.queue.tracks)
                }
            }
            VStack(spacing: 8) {
                Slider(
                    value: Binding(
                        get: { min(store.playbackTime, max(store.playbackDuration, 0)) },
                        set: { value in store.seek(to: value) }
                    ),
                    in: 0...max(store.playbackDuration, 1)
                )
                HStack {
                    Text(formatTime(store.playbackTime))
                    Spacer()
                    Text("-\(formatTime(max(store.playbackDuration - store.playbackTime, 0)))")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            HStack(spacing: 34) {
                Menu {
                    playbackModeButton("顺序播放", mode: .sequential)
                    playbackModeButton("顺序循环", mode: .repeatAll)
                    playbackModeButton("单曲循环", mode: .repeatOne)
                    playbackModeButton("随机播放", mode: .shuffle)
                } label: {
                    Image(systemName: playbackModeIcon)
                }
                .accessibilityLabel(playbackModeTitle)
                Button(action: store.previousTrack) {
                    Image(systemName: "backward.fill")
                }
                Button(action: store.togglePlayback) {
                    Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 58))
                }
                Button(action: { store.nextTrack() }) {
                    Image(systemName: "forward.fill")
                }
                Button(action: { mode = 2 }) {
                    Image(systemName: "list.bullet")
                }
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
                    Button("本曲结束") { store.setSleepTimerAtEndOfTrack() }
                    Button("关闭") { store.setSleepTimer(minutes: nil) }
                } label: {
                    Label(store.sleepTimerLabel ?? "睡眠定时器", systemImage: "moon.zzz")
                }
            }
        }
        .padding()
        .navigationTitle("正在播放")
        .navigationDestination(for: Artist.self) {
            ArtistDetailScreen(store: store, artist: $0)
        }
        .navigationDestination(for: Album.self) {
            AlbumDetailScreen(store: store, album: $0)
        }
    }

    private func playbackModeButton(_ title: String, mode: PlaybackMode) -> some View {
        Button {
            store.setPlaybackMode(mode)
        } label: {
            if store.playbackMode == mode {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private var playbackModeTitle: String {
        switch store.playbackMode {
        case .sequential: "顺序播放"
        case .repeatAll: "顺序循环"
        case .repeatOne: "单曲循环"
        case .shuffle: "随机播放"
        }
    }

    private var playbackModeIcon: String {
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
