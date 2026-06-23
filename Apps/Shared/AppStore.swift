import ApplePlatform
import BackupCore
import Combine
import CryptoKit
import DownloadCore
import Foundation
import GinkoMusicUI
import ImportCore
import LibraryCore
import MusicDomain
import MusicSource
import PlayerCore

@MainActor
final class AppStore: ObservableObject {
    @Published var tracks: [Track] = []
    @Published var playlists: [Playlist] = []
    @Published var favoriteTrackIDs: Set<UUID> = []
    @Published var playbackHistory: [PlaybackHistoryEntry] = []
    @Published var favoriteArtists: [Artist] = []
    @Published var favoriteAlbums: [Album] = []
    @Published var searchResults: [Track] = []
    @Published var searchText = ""
    @Published var isSearching = false
    @Published var errorMessage: String?
    @Published var currentTrack: Track?
    @Published var isPlaying = false
    @Published var queue = PlaybackQueue()
    @Published var playbackMode: PlaybackMode = .sequential
    @Published var playbackTime: TimeInterval = 0
    @Published var playbackDuration: TimeInterval = 0
    @Published var lyrics = LyricsDocument(lines: [])
    @Published var selectedSection: LibrarySection = .home
    @Published var downloadProgress: [UUID: Double] = [:]
    @Published var downloads: [DownloadRecord] = []
    @Published var sleepTimerLabel: String?

    let audioPlayer = AppleAudioPlayer()
    let persistence: PersistentMusicLibrary
    private let downloadManager: BackgroundDownloadManager
    private let credentials = KeychainCredentialStore()
    private var sleepTask: Task<Void, Never>?
    private var activeHistoryEntry: PlaybackHistoryEntry?

    init(persistence: PersistentMusicLibrary? = nil) {
        do {
            downloadManager = BackgroundDownloadManager(
                identifier: "\(Bundle.main.bundleIdentifier ?? "com.ginkomusic").downloads"
            )
            self.persistence = try persistence ?? PersistentMusicLibrary()
            let snapshot = try self.persistence.load()
            tracks = snapshot.tracks
            favoriteTrackIDs = snapshot.favoriteTrackIDs
            playlists = snapshot.playlists
            playbackHistory = snapshot.history
            downloads = snapshot.downloads
            favoriteArtists = snapshot.favoriteArtists
            favoriteAlbums = snapshot.favoriteAlbums
        } catch {
            fatalError("无法打开本地音乐库：\(error.localizedDescription)")
        }
        configureDownloadCallbacks()
        configurePlayerCallbacks()
    }

    enum LibrarySection: String, CaseIterable, Identifiable {
        case home = "首页"
        case search = "搜索"
        case favorites = "喜欢的歌曲"
        case playlists = "歌单"
        case albums = "专辑"
        case artists = "歌手"
        case downloads = "已下载"
        case history = "播放历史"
        case settings = "设置"
        var id: String { rawValue }
    }

    var homeSnapshot: HomeSnapshot {
        var seen: Set<UUID> = []
        let recentlyPlayed = playbackHistory.compactMap { entry -> Track? in
            guard seen.insert(entry.trackID).inserted else { return nil }
            return tracks.first { $0.id == entry.trackID }
        }
        return HomeSnapshot(
            recentlyPlayed: Array(recentlyPlayed.prefix(8)),
            recentlyAdded: Array(tracks.prefix(8)),
            favoriteTracks: Array(tracks.filter { favoriteTrackIDs.contains($0.id) }.prefix(8)),
            tracks: tracks
        )
    }

    func search() async {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let musicU = try? credentials.loadMusicU()
            let client = LiveNeteaseMusicSourceClient(
                transport: .shared,
                configuration: NeteaseClientConfiguration(musicU: musicU)
            )
            searchResults = try await client.search(query, limit: 30).map(canonicalTrack)
            errorMessage = nil
        } catch {
            errorMessage = "搜索失败：\(error.localizedDescription)"
        }
    }

    func play(_ track: Track, in collection: [Track]? = nil) async {
        finalizeActivePlayback(completed: false)
        var playableTrack = canonicalTrack(track)
        currentTrack = playableTrack
        let inferredCollection = searchResults.contains(where: { $0.source == track.source })
            ? searchResults
            : tracks
        var queueTracks = (collection ?? inferredCollection).map(canonicalTrack)
        if queueTracks.isEmpty {
            queueTracks = [playableTrack]
        } else if !queueTracks.contains(where: { $0.source == playableTrack.source }) {
            queueTracks.insert(playableTrack, at: 0)
        }
        queue = PlaybackQueue(
            tracks: queueTracks,
            currentIndex: queueTracks.firstIndex(where: { $0.source == playableTrack.source })
        )
        do {
            try persistence.upsert(track: playableTrack)
            updateTrackInMemory(playableTrack)
            if let lyricsPath = playableTrack.lyricsRelativePath {
                lyrics = try loadLyrics(relativePath: lyricsPath)
            } else {
                lyrics = LyricsDocument(lines: [])
            }
            let url: URL
            if let local = playableTrack.localFile {
                url = libraryURL(for: local.relativePath)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    throw CocoaError(.fileNoSuchFile)
                }
            } else {
                guard case .netease(let sourceID) = playableTrack.source else { return }
                let client = try sourceClient()
                let quality = UserDefaults.standard.string(forKey: "onlineQuality") ?? "lossless"
                url = try await client.stream(for: sourceID, quality: quality).url
                let lyricResource = try? await client.lyricResource(for: sourceID)
                lyrics = LyricsParser.parse(
                    original: lyricResource?.original ?? "",
                    translation: lyricResource?.translation
                )
                if let lyricResource, !lyricResource.original.isEmpty {
                    playableTrack.lyricsRelativePath = try saveLyricsDocument(
                        lyrics,
                        trackID: playableTrack.id
                    )
                    try persistence.upsert(track: playableTrack)
                    updateTrackInMemory(playableTrack)
                    currentTrack = playableTrack
                }
            }
            audioPlayer.load(track: playableTrack, url: url)
            isPlaying = true
            let entry = PlaybackHistoryEntry(trackID: playableTrack.id)
            try persistence.record(history: entry)
            playbackHistory.insert(entry, at: 0)
            activeHistoryEntry = entry
        } catch {
            errorMessage = "播放失败：\(error.localizedDescription)"
        }
    }

    func togglePlayback() {
        if isPlaying { audioPlayer.pause() } else { audioPlayer.play() }
    }

    func nextTrack(manual: Bool = true) {
        let next = manual
            ? queue.advanceManually(mode: playbackMode)
            : queue.advance(mode: playbackMode)
        guard let next else {
            audioPlayer.pause()
            isPlaying = false
            return
        }
        let currentQueue = queue.tracks
        Task { await play(next, in: currentQueue) }
    }

    func previousTrack() {
        if playbackTime > 5 {
            seek(to: 0)
        } else if let previous = queue.previous() {
            let currentQueue = queue.tracks
            Task { await play(previous, in: currentQueue) }
        }
    }

    func seek(to seconds: TimeInterval) {
        audioPlayer.seek(to: seconds)
        playbackTime = seconds
    }

    func cyclePlaybackMode() {
        switch playbackMode {
        case .sequential: playbackMode = .repeatAll
        case .repeatAll: playbackMode = .repeatOne
        case .repeatOne: playbackMode = .shuffle
        case .shuffle: playbackMode = .sequential
        }
    }

    func setPlaybackMode(_ mode: PlaybackMode) {
        playbackMode = mode
    }

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        guard let minutes else {
            sleepTimerLabel = nil
            return
        }
        sleepTimerLabel = "\(minutes) 分钟"
        sleepTask = Task {
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            audioPlayer.pause()
            isPlaying = false
            sleepTimerLabel = nil
        }
    }

    func setSleepTimerAtEndOfTrack() {
        sleepTask?.cancel()
        sleepTimerLabel = "本曲结束"
    }

    func favorite(_ track: Track) async {
        let track = canonicalTrack(track)
        do {
            let isFavorite = !favoriteTrackIDs.contains(track.id)
            try persistence.upsert(track: track, favorite: isFavorite)
            if isFavorite {
                favoriteTrackIDs.insert(track.id)
            } else {
                favoriteTrackIDs.remove(track.id)
            }
            if !tracks.contains(where: { $0.id == track.id }) {
                tracks.append(track)
            }
        } catch {
            errorMessage = "收藏失败：\(error.localizedDescription)"
        }
    }

    func favorite(_ artist: Artist) {
        do {
            if favoriteArtists.contains(where: { sameSource($0, artist) }) {
                try persistence.unfavorite(artist: artist)
                favoriteArtists.removeAll { sameSource($0, artist) }
            } else {
                try persistence.favorite(artist: artist)
                favoriteArtists.append(artist)
            }
        } catch {
            errorMessage = "收藏歌手失败：\(error.localizedDescription)"
        }
    }

    func favorite(_ album: Album) {
        do {
            if favoriteAlbums.contains(where: { sameSource($0, album) }) {
                try persistence.unfavorite(album: album)
                favoriteAlbums.removeAll { sameSource($0, album) }
            } else {
                try persistence.favorite(album: album)
                favoriteAlbums.append(album)
            }
        } catch {
            errorMessage = "收藏专辑失败：\(error.localizedDescription)"
        }
    }

    func loadArtist(_ artist: Artist) async throws -> ArtistDetail {
        guard let id = artist.sourceID else {
            return ArtistDetail(artist: artist, hotSongs: [], albums: [])
        }
        return try await sourceClient().artist(id: id)
    }

    func loadAlbum(_ album: Album) async throws -> Album {
        guard let id = album.sourceID else { return album }
        return try await sourceClient().album(id: id)
    }

    func createPlaylist(name: String) async {
        do {
            let playlist = Playlist(name: name)
            try persistence.upsert(playlist: playlist)
            playlists.append(playlist)
        } catch {
            errorMessage = "创建歌单失败：\(error.localizedDescription)"
        }
    }

    func add(_ track: Track, to playlist: Playlist) async {
        let track = canonicalTrack(track)
        do {
            try persistence.upsert(track: track)
            updateTrackInMemory(track)
            var updated = playlist
            if !updated.trackIDs.contains(track.id) {
                updated.trackIDs.append(track.id)
            }
            try persistence.upsert(playlist: updated)
            if let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
                playlists[index] = updated
            }
        } catch {
            errorMessage = "加入歌单失败：\(error.localizedDescription)"
        }
    }

    func remove(_ track: Track, from playlist: Playlist) {
        do {
            var updated = playlist
            updated.trackIDs.removeAll { $0 == track.id }
            try persistence.upsert(playlist: updated)
            if let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
                playlists[index] = updated
            }
        } catch {
            errorMessage = "移出歌单失败：\(error.localizedDescription)"
        }
    }

    func deletePlaylist(_ playlist: Playlist) {
        do {
            try persistence.deletePlaylist(id: playlist.id)
            playlists.removeAll { $0.id == playlist.id }
        } catch {
            errorMessage = "删除歌单失败：\(error.localizedDescription)"
        }
    }

    func downloadAll(_ tracks: [Track]) {
        Task {
            for track in tracks where !track.isAvailableOffline {
                await download(track)
            }
        }
    }

    func editTrack(_ track: Track, overrides: UserTrackOverrides) async {
        let edited = track.applying(overrides)
        do {
            try persistence.upsert(track: edited)
            if let index = tracks.firstIndex(where: { $0.id == track.id }) {
                tracks[index] = edited
            }
            if let index = searchResults.firstIndex(where: { $0.id == track.id }) {
                searchResults[index] = edited
            }
        } catch {
            errorMessage = "保存歌曲信息失败：\(error.localizedDescription)"
        }
    }

    func lyricsText(for track: Track) -> String {
        guard let path = track.lyricsRelativePath else { return "" }
        if path.hasSuffix(".json"),
           let document = try? loadLyrics(relativePath: path) {
            return document.lines.map { line in
                let minutes = Int(line.time) / 60
                let seconds = line.time.truncatingRemainder(dividingBy: 60)
                return String(format: "[%02d:%05.2f]%@", minutes, seconds, line.text)
            }.joined(separator: "\n")
        }
        return (try? String(contentsOf: libraryURL(for: path), encoding: .utf8)) ?? ""
    }

    func saveEditedLyrics(_ text: String, for track: Track) async {
        do {
            var edited = tracks.first(where: { $0.id == track.id }) ?? track
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let path = edited.lyricsRelativePath {
                    try? FileManager.default.removeItem(at: libraryURL(for: path))
                }
                edited.lyricsRelativePath = nil
            } else {
                edited.lyricsRelativePath = try saveLyrics(text, trackID: track.id)
            }
            try persistence.upsert(track: edited)
            updateTrackInMemory(edited)
            if currentTrack?.id == edited.id {
                currentTrack = edited
                lyrics = LyricsParser.parse(original: text)
            }
        } catch {
            errorMessage = "保存歌词失败：\(error.localizedDescription)"
        }
    }

    func saveEditedArtwork(_ data: Data, for track: Track) async {
        do {
            var edited = tracks.first(where: { $0.id == track.id }) ?? track
            edited.artworkURL = try saveArtwork(data, trackID: track.id)
            try persistence.upsert(track: edited)
            updateTrackInMemory(edited)
            if currentTrack?.id == edited.id {
                currentTrack = edited
            }
        } catch {
            errorMessage = "保存封面失败：\(error.localizedDescription)"
        }
    }

    func download(_ track: Track) async {
        let track = canonicalTrack(track)
        guard case .netease(let sourceID) = track.source else { return }
        do {
            let musicU = try? credentials.loadMusicU()
            let client = LiveNeteaseMusicSourceClient(
                transport: .shared,
                configuration: NeteaseClientConfiguration(musicU: musicU)
            )
            let quality = UserDefaults.standard.string(forKey: "downloadQuality") ?? "lossless"
            let requestedQuality = audioQuality(from: quality)
            let resource = try await resolveStream(
                client: client,
                sourceID: sourceID,
                requested: requestedQuality
            )
            let directory = try audioDirectory()
            let fileName = "\(track.id.uuidString).\(resource.url.pathExtension.isEmpty ? "mp3" : resource.url.pathExtension)"
            let fileURL = directory.appendingPathComponent(fileName)
            var record = DownloadRecord(
                trackID: track.id,
                requestedQuality: requestedQuality
            )
            record.resolvedQuality = audioQuality(from: resource.quality)
            record.expectedChecksum = resource.md5?.lowercased()
            record.relativePath = "Audio/\(fileName)"
            try record.apply(.start(totalBytes: resource.size ?? 0))
            downloads.removeAll { $0.trackID == track.id }
            downloads.append(record)
            try persistence.upsert(track: track)
            try persistence.upsert(download: record)
            downloadManager.start(id: record.id, url: resource.url, destination: fileURL)
        } catch {
            errorMessage = "下载失败：\(error.localizedDescription)"
        }
    }

    func pauseDownload(_ record: DownloadRecord) {
        downloadManager.pause(id: record.id)
    }

    func resumeDownload(_ record: DownloadRecord) {
        guard let track = tracks.first(where: { $0.id == record.trackID }),
              case .netease(let sourceID) = track.source else { return }
        Task {
            do {
                let musicU = try? credentials.loadMusicU()
                let quality = UserDefaults.standard.string(forKey: "downloadQuality") ?? "lossless"
                let client = LiveNeteaseMusicSourceClient(
                    transport: .shared,
                    configuration: NeteaseClientConfiguration(musicU: musicU)
                )
                let resource = try await resolveStream(
                    client: client,
                    sourceID: sourceID,
                    requested: audioQuality(from: quality)
                )
                guard let relativePath = record.relativePath else { return }
                var resumed = record
                try resumed.apply(.start(totalBytes: record.totalBytes ?? resource.size ?? 0))
                if let index = downloads.firstIndex(where: { $0.id == record.id }) {
                    downloads[index] = resumed
                }
                try persistence.upsert(download: resumed)
                downloadManager.start(
                    id: record.id,
                    url: resource.url,
                    destination: libraryURL(for: relativePath),
                    resumeData: record.resumeData
                )
            } catch {
                errorMessage = "继续下载失败：\(error.localizedDescription)"
            }
        }
    }

    func deleteDownload(_ record: DownloadRecord) {
        do {
            downloadManager.cancel(id: record.id)
            if let path = record.relativePath {
                try? FileManager.default.removeItem(at: libraryURL(for: path))
            }
            try persistence.deleteDownload(recordID: record.id)
            downloads.removeAll { $0.id == record.id }
            downloadProgress[record.trackID] = nil
            if let index = tracks.firstIndex(where: { $0.id == record.trackID }) {
                tracks[index].localFile = nil
                try persistence.upsert(track: tracks[index])
            }
        } catch {
            errorMessage = "删除下载失败：\(error.localizedDescription)"
        }
    }

    func importFiles(_ urls: [URL]) async {
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let fingerprint = try FileFingerprint.make(for: url)
                guard !tracks.contains(where: { $0.source == .local(fingerprint: fingerprint) }) else {
                    continue
                }
                let metadata = try await AudioMetadataReader.read(url: url)
                let directory = try audioDirectory().deletingLastPathComponent().appendingPathComponent("Imports", isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
                try FileManager.default.copyItem(at: url, to: destination)
                let trackID = UUID()
                let artworkURL = try metadata.artworkData.map { try saveArtwork($0, trackID: trackID) }
                let lyricsPath = try metadata.lyrics.map { try saveLyrics($0, trackID: trackID) }
                let track = Track(
                    id: trackID,
                    source: .local(fingerprint: fingerprint),
                    title: metadata.title,
                    artists: metadata.artists.map { ArtistReference(name: $0) },
                    album: metadata.album.map { AlbumReference(title: $0) },
                    duration: metadata.duration,
                    artworkURL: artworkURL,
                    localFile: LocalAudioFile(relativePath: "Imports/\(destination.lastPathComponent)", origin: .import),
                    lyricsRelativePath: lyricsPath,
                    userOverrides: UserTrackOverrides(
                        releaseYear: metadata.releaseYear,
                        trackNumber: metadata.trackNumber
                    )
                )
                try persistence.upsert(track: track)
                tracks.append(track)
            } catch {
                errorMessage = "导入失败：\(error.localizedDescription)"
            }
        }
    }

    func backupData(password: String?) throws -> Data {
        let backup = MusicBackup(
            tracks: tracks,
            playlists: playlists,
            history: playbackHistory,
            favoriteTrackIDs: favoriteTrackIDs,
            favoriteArtists: favoriteArtists,
            favoriteAlbums: favoriteAlbums
        )
        if let password, !password.isEmpty {
            return try EncryptedBackupCodec.encrypt(backup, password: password)
        }
        return try BackupCodec.encode(backup)
    }

    func restore(data: Data, password: String?) async throws {
        let backup: MusicBackup
        if let password, !password.isEmpty {
            backup = try EncryptedBackupCodec.decrypt(data, password: password)
        } else {
            backup = try BackupCodec.decode(data)
        }
        tracks = RestorePlanner.merge(existing: tracks, incoming: backup.tracks)
        playlists = backup.playlists
        playbackHistory = backup.history
        favoriteTrackIDs.formUnion(backup.favoriteTrackIDs)
        favoriteArtists = mergeBySourceID(existing: favoriteArtists, incoming: backup.favoriteArtists)
        favoriteAlbums = mergeBySourceID(existing: favoriteAlbums, incoming: backup.favoriteAlbums)
        try persistence.replace(with: PersistentLibrarySnapshot(
            tracks: tracks,
            favoriteTrackIDs: favoriteTrackIDs,
            playlists: playlists,
            history: playbackHistory,
            favoriteArtists: favoriteArtists,
            favoriteAlbums: favoriteAlbums,
            downloads: downloads
        ))
    }

    func saveMusicU(_ value: String) {
        do {
            if value.isEmpty {
                try credentials.deleteMusicU()
            } else {
                try credentials.saveMusicU(value)
            }
            errorMessage = nil
        } catch {
            errorMessage = "凭据保存失败"
        }
    }

    private func libraryURL(for relativePath: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(relativePath)
    }

    private func audioDirectory() throws -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audio", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func saveLyrics(_ lyrics: String, trackID: UUID) throws -> String {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lyrics", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = "\(trackID.uuidString).lrc"
        try lyrics.write(to: directory.appendingPathComponent(filename), atomically: true, encoding: .utf8)
        return "Lyrics/\(filename)"
    }

    private func saveLyricsDocument(_ document: LyricsDocument, trackID: UUID) throws -> String {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lyrics", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = "\(trackID.uuidString).json"
        let data = try JSONEncoder().encode(document)
        try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
        return "Lyrics/\(filename)"
    }

    private func loadLyrics(relativePath: String) throws -> LyricsDocument {
        let url = libraryURL(for: relativePath)
        if relativePath.hasSuffix(".json") {
            return try JSONDecoder().decode(LyricsDocument.self, from: Data(contentsOf: url))
        }
        return LyricsParser.parse(original: try String(contentsOf: url, encoding: .utf8))
    }

    private func saveArtwork(_ data: Data, trackID: UUID) throws -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Artwork", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(trackID.uuidString).jpg")
        try data.write(to: url, options: .atomic)
        return url
    }

    private func updateTrackInMemory(_ track: Track) {
        if let index = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[index] = track
        } else {
            tracks.append(track)
        }
        if let index = searchResults.firstIndex(where: { $0.id == track.id }) {
            searchResults[index] = track
        }
    }

    private func canonicalTrack(_ incoming: Track) -> Track {
        guard let existing = tracks.first(where: { $0.source == incoming.source }) else {
            return incoming
        }
        var canonical = incoming
        canonical.id = existing.id
        canonical.localFile = existing.localFile
        canonical.lyricsRelativePath = existing.lyricsRelativePath
        canonical.userOverrides = existing.userOverrides
        if canonical.artworkURL == nil {
            canonical.artworkURL = existing.artworkURL
        }
        return canonical
    }

    private func configureDownloadCallbacks() {
        downloadManager.onProgress = { [weak self] id, received, total in
            Task { @MainActor in
                guard let self, let index = self.downloads.firstIndex(where: { $0.id == id }) else { return }
                self.downloads[index].receivedBytes = received
                self.downloads[index].totalBytes = total > 0 ? total : self.downloads[index].totalBytes
                let denominator = max(total, 1)
                self.downloadProgress[self.downloads[index].trackID] = Double(received) / Double(denominator)
                try? self.persistence.upsert(download: self.downloads[index])
            }
        }
        downloadManager.onResumeData = { [weak self] id, data in
            Task { @MainActor in
                guard let self, let index = self.downloads.firstIndex(where: { $0.id == id }) else { return }
                try? self.downloads[index].apply(.pause(resumeData: data))
                try? self.persistence.upsert(download: self.downloads[index])
            }
        }
        downloadManager.onCompletion = { [weak self] id, result in
            Task { @MainActor in
                guard let self, let index = self.downloads.firstIndex(where: { $0.id == id }) else { return }
                switch result {
                case .success(let url):
                    do {
                        try self.downloads[index].apply(.finish)
                        if let expected = self.downloads[index].expectedChecksum,
                           try self.md5(for: url) != expected.lowercased() {
                            try self.downloads[index].apply(.checksumMismatch)
                            try? FileManager.default.removeItem(at: url)
                            try self.persistence.upsert(download: self.downloads[index])
                            self.errorMessage = "下载校验失败，请重试"
                            return
                        }
                        let relativePath = "Audio/\(url.lastPathComponent)"
                        try self.downloads[index].apply(.verified(relativePath: relativePath))
                        try self.persistence.upsert(download: self.downloads[index])
                        if let trackIndex = self.tracks.firstIndex(where: { $0.id == self.downloads[index].trackID }) {
                            self.tracks[trackIndex].localFile = LocalAudioFile(
                                relativePath: relativePath,
                                origin: .download
                            )
                            try self.persistence.upsert(track: self.tracks[trackIndex])
                        }
                        self.downloadProgress[self.downloads[index].trackID] = nil
                    } catch {
                        self.errorMessage = "下载完成处理失败：\(error.localizedDescription)"
                    }
                case .failure(let error):
                    try? self.downloads[index].apply(.fail(message: error.localizedDescription))
                    try? self.persistence.upsert(download: self.downloads[index])
                    self.errorMessage = "下载失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func configurePlayerCallbacks() {
        audioPlayer.onPlaybackChanged = { [weak self] playing in
            self?.isPlaying = playing
        }
        audioPlayer.onTimeChanged = { [weak self] elapsed, duration in
            self?.playbackTime = elapsed
            self?.playbackDuration = duration
        }
        audioPlayer.onError = { [weak self] error in
            self?.errorMessage = "播放失败：\(error.localizedDescription)"
        }
        audioPlayer.onNext = { [weak self] in self?.nextTrack() }
        audioPlayer.onPrevious = { [weak self] in self?.previousTrack() }
        audioPlayer.onEnded = { [weak self] in
            guard let self else { return }
            self.finalizeActivePlayback(completed: true)
            if self.sleepTimerLabel == "本曲结束" {
                self.setSleepTimer(minutes: nil)
                return
            }
            self.nextTrack(manual: false)
        }
    }

    private func finalizeActivePlayback(completed: Bool) {
        guard var entry = activeHistoryEntry else { return }
        let duration = max(playbackDuration, currentTrack?.duration ?? 0)
        entry.completionRatio = completed ? 1 : (duration > 0 ? min(playbackTime / duration, 1) : 0)
        entry.completedAt = completed ? .now : nil
        try? persistence.record(history: entry)
        if let index = playbackHistory.firstIndex(where: { $0.id == entry.id }) {
            playbackHistory[index] = entry
        }
        activeHistoryEntry = nil
    }

    private func audioQuality(from rawValue: String) -> AudioQuality {
        switch rawValue.lowercased() {
        case "hires": .hiRes
        case "lossless": .lossless
        case "higher", "high": .high
        default: .standard
        }
    }

    private func sourceQuality(for quality: AudioQuality) -> String {
        switch quality {
        case .standard: "standard"
        case .high: "higher"
        case .lossless: "lossless"
        case .hiRes: "hires"
        }
    }

    private func resolveStream(
        client: LiveNeteaseMusicSourceClient,
        sourceID: String,
        requested: AudioQuality
    ) async throws -> StreamResource {
        var lastError: Error?
        for quality in requested.fallbackOrder {
            do {
                return try await client.stream(for: sourceID, quality: sourceQuality(for: quality))
            } catch {
                lastError = error
            }
        }
        throw lastError ?? MusicSourceError.unavailable
    }

    private func md5(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = Insecure.MD5()
        while let data = try handle.read(upToCount: 1_048_576), !data.isEmpty {
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func sourceClient() throws -> LiveNeteaseMusicSourceClient {
        LiveNeteaseMusicSourceClient(
            transport: .shared,
            configuration: NeteaseClientConfiguration(musicU: try? credentials.loadMusicU())
        )
    }

    private func mergeBySourceID<T>(
        existing: [T],
        incoming: [T],
        sourceID: (T) -> String?
    ) -> [T] {
        var result = existing
        for value in incoming where !result.contains(where: { sourceID($0) == sourceID(value) }) {
            result.append(value)
        }
        return result
    }

    private func mergeBySourceID(existing: [Artist], incoming: [Artist]) -> [Artist] {
        mergeBySourceID(existing: existing, incoming: incoming, sourceID: \.sourceID)
    }

    private func mergeBySourceID(existing: [Album], incoming: [Album]) -> [Album] {
        mergeBySourceID(existing: existing, incoming: incoming, sourceID: \.sourceID)
    }

    private func sameSource(_ lhs: Artist, _ rhs: Artist) -> Bool {
        (lhs.sourceID ?? lhs.id.uuidString) == (rhs.sourceID ?? rhs.id.uuidString)
    }

    private func sameSource(_ lhs: Album, _ rhs: Album) -> Bool {
        (lhs.sourceID ?? lhs.id.uuidString) == (rhs.sourceID ?? rhs.id.uuidString)
    }
}
