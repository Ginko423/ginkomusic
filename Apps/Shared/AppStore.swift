import ApplePlatform
import BackupCore
import Combine
import Foundation
import GinkoMusicUI
import LibraryCore
import MusicDomain
import MusicSource
import PlayerCore

@MainActor
final class AppStore: ObservableObject {
    @Published var tracks: [Track] = []
    @Published var playlists: [Playlist] = []
    @Published var searchResults: [Track] = []
    @Published var searchText = ""
    @Published var isSearching = false
    @Published var errorMessage: String?
    @Published var currentTrack: Track?
    @Published var isPlaying = false
    @Published var queue = PlaybackQueue()
    @Published var lyrics = LyricsDocument(lines: [])
    @Published var selectedSection: LibrarySection = .home
    @Published var downloadProgress: [UUID: Double] = [:]
    @Published var sleepTimerLabel: String?

    let library = InMemoryMusicLibrary()
    let audioPlayer = AppleAudioPlayer()
    private let credentials = KeychainCredentialStore()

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
        HomeSnapshot(
            recentlyPlayed: Array(tracks.prefix(8)),
            recentlyAdded: Array(tracks.reversed().prefix(8)),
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
            let musicU = try credentials.loadMusicU()
            let client = LiveNeteaseMusicSourceClient(
                transport: .shared,
                configuration: NeteaseClientConfiguration(musicU: musicU)
            )
            searchResults = try await client.search(query, limit: 30)
            errorMessage = nil
        } catch {
            errorMessage = "搜索失败：\(error.localizedDescription)"
        }
    }

    func play(_ track: Track) async {
        currentTrack = track
        queue = PlaybackQueue(tracks: searchResults.isEmpty ? tracks : searchResults)
        queue.currentIndex = queue.tracks.firstIndex(where: { $0.id == track.id })
        do {
            let url: URL
            if let local = track.localFile {
                url = libraryURL(for: local.relativePath)
            } else {
                guard case .netease(let sourceID) = track.source else { return }
                let musicU = try credentials.loadMusicU()
                let client = LiveNeteaseMusicSourceClient(
                    transport: .shared,
                    configuration: NeteaseClientConfiguration(musicU: musicU)
                )
                url = try await client.stream(for: sourceID, quality: "lossless").url
                let rawLyrics = try? await client.lyrics(for: sourceID)
                lyrics = LyricsParser.parse(original: rawLyrics ?? "")
            }
            audioPlayer.load(track: track, url: url)
            isPlaying = true
            await library.record(PlaybackHistoryEntry(trackID: track.id))
        } catch {
            errorMessage = "播放失败：\(error.localizedDescription)"
        }
    }

    func togglePlayback() {
        if isPlaying { audioPlayer.pause() } else { audioPlayer.play() }
        isPlaying.toggle()
    }

    func setSleepTimer(minutes: Int?) {
        guard let minutes else {
            sleepTimerLabel = nil
            return
        }
        sleepTimerLabel = "\(minutes) 分钟"
        Task {
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            audioPlayer.pause()
            isPlaying = false
            sleepTimerLabel = nil
        }
    }

    func favorite(_ track: Track) async {
        await library.upsert(track)
        await library.setFavorite(trackID: track.id, isFavorite: true)
        if !tracks.contains(where: { $0.id == track.id }) {
            tracks.append(track)
        }
    }

    func createPlaylist(name: String) async {
        let playlist = await library.createPlaylist(name: name)
        playlists.append(playlist)
    }

    func add(_ track: Track, to playlist: Playlist) async {
        await library.upsert(track)
        await library.add(trackID: track.id, to: playlist.id)
        if let updated = await library.playlist(id: playlist.id),
           let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
            playlists[index] = updated
        }
    }

    func editTrack(_ track: Track, overrides: UserTrackOverrides) async {
        let edited = track.applying(overrides)
        await library.upsert(edited)
        if let index = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[index] = edited
        }
        if let index = searchResults.firstIndex(where: { $0.id == track.id }) {
            searchResults[index] = edited
        }
    }

    func download(_ track: Track) async {
        guard case .netease(let sourceID) = track.source else { return }
        do {
            downloadProgress[track.id] = 0.05
            let musicU = try credentials.loadMusicU()
            let client = LiveNeteaseMusicSourceClient(
                transport: .shared,
                configuration: NeteaseClientConfiguration(musicU: musicU)
            )
            let resource = try await client.stream(for: sourceID, quality: "lossless")
            let (data, _) = try await URLSession.shared.data(from: resource.url)
            downloadProgress[track.id] = 0.85
            let directory = try audioDirectory()
            let fileName = "\(track.id.uuidString).\(resource.url.pathExtension.isEmpty ? "mp3" : resource.url.pathExtension)"
            let fileURL = directory.appendingPathComponent(fileName)
            try data.write(to: fileURL, options: .atomic)
            var saved = track
            saved.localFile = LocalAudioFile(relativePath: "Audio/\(fileName)", origin: .download)
            await library.upsert(saved)
            if let index = tracks.firstIndex(where: { $0.id == track.id }) {
                tracks[index] = saved
            } else {
                tracks.append(saved)
            }
            downloadProgress[track.id] = nil
        } catch {
            downloadProgress[track.id] = nil
            errorMessage = "下载失败：\(error.localizedDescription)"
        }
    }

    func importFiles(_ urls: [URL]) async {
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let values = try url.resourceValues(forKeys: [.fileSizeKey])
                let directory = try audioDirectory().deletingLastPathComponent().appendingPathComponent("Imports", isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
                try FileManager.default.copyItem(at: url, to: destination)
                let fingerprint = "\(url.lastPathComponent):\(values.fileSize ?? 0)"
                let track = Track(
                    source: .local(fingerprint: fingerprint),
                    title: url.deletingPathExtension().lastPathComponent,
                    localFile: LocalAudioFile(relativePath: "Imports/\(destination.lastPathComponent)", origin: .import)
                )
                await library.upsert(track)
                tracks.append(track)
            } catch {
                errorMessage = "导入失败：\(error.localizedDescription)"
            }
        }
    }

    func backupData(password: String?) throws -> Data {
        let backup = MusicBackup(tracks: tracks, playlists: [], history: [])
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
        for track in tracks { await library.upsert(track) }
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
}
