import Foundation
import MusicDomain

public protocol MusicLibraryRepository: Sendable {
    func upsert(_ track: Track) async
    func track(id: UUID) async -> Track?
    func tracks() async -> [Track]
    func setFavorite(trackID: UUID, isFavorite: Bool) async
    func isFavorite(trackID: UUID) async -> Bool
    func favoriteTracks() async -> [Track]
    func createPlaylist(name: String) async -> Playlist
    func playlist(id: UUID) async -> Playlist?
    func playlists() async -> [Playlist]
    func add(trackID: UUID, to playlistID: UUID) async
    func remove(trackID: UUID, from playlistID: UUID) async
    func record(_ entry: PlaybackHistoryEntry) async
    func history() async -> [PlaybackHistoryEntry]
    func clearHistory() async
}

public actor InMemoryMusicLibrary: MusicLibraryRepository {
    private var trackStore: [UUID: Track] = [:]
    private var favoriteIDs: Set<UUID> = []
    private var playlistStore: [UUID: Playlist] = [:]
    private var historyStore: [PlaybackHistoryEntry] = []

    public init() {}

    public func upsert(_ track: Track) {
        trackStore[track.id] = track
    }

    public func track(id: UUID) -> Track? {
        trackStore[id]
    }

    public func tracks() -> [Track] {
        Array(trackStore.values)
    }

    public func setFavorite(trackID: UUID, isFavorite: Bool) {
        if isFavorite {
            favoriteIDs.insert(trackID)
        } else {
            favoriteIDs.remove(trackID)
        }
    }

    public func isFavorite(trackID: UUID) -> Bool {
        favoriteIDs.contains(trackID)
    }

    public func favoriteTracks() -> [Track] {
        favoriteIDs.compactMap { trackStore[$0] }
    }

    public func createPlaylist(name: String) -> Playlist {
        let playlist = Playlist(name: name)
        playlistStore[playlist.id] = playlist
        return playlist
    }

    public func playlist(id: UUID) -> Playlist? {
        playlistStore[id]
    }

    public func playlists() -> [Playlist] {
        playlistStore.values.sorted { $0.createdAt < $1.createdAt }
    }

    public func add(trackID: UUID, to playlistID: UUID) {
        guard trackStore[trackID] != nil, var playlist = playlistStore[playlistID] else { return }
        guard !playlist.trackIDs.contains(trackID) else { return }
        playlist.trackIDs.append(trackID)
        playlistStore[playlistID] = playlist
    }

    public func remove(trackID: UUID, from playlistID: UUID) {
        guard var playlist = playlistStore[playlistID] else { return }
        playlist.trackIDs.removeAll { $0 == trackID }
        playlistStore[playlistID] = playlist
    }

    public func record(_ entry: PlaybackHistoryEntry) {
        historyStore.append(entry)
    }

    public func history() -> [PlaybackHistoryEntry] {
        historyStore.sorted { $0.startedAt > $1.startedAt }
    }

    public func clearHistory() {
        historyStore.removeAll()
    }
}
