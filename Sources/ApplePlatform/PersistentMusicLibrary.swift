import Foundation
import DownloadCore
import MusicDomain
import SwiftData

@Model
public final class StoredTrack {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var sourceKey: String
    public var payload: Data
    public var isFavorite: Bool
    public var addedAt: Date

    public init(track: Track, isFavorite: Bool = false, addedAt: Date = .now) throws {
        id = track.id
        sourceKey = track.source.stableKey
        payload = try JSONEncoder().encode(track)
        self.isFavorite = isFavorite
        self.addedAt = addedAt
    }

    public func update(track: Track) throws {
        sourceKey = track.source.stableKey
        payload = try JSONEncoder().encode(track)
    }

    public func decoded() throws -> Track {
        try JSONDecoder().decode(Track.self, from: payload)
    }
}

@Model
public final class StoredPlaylist {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var createdAt: Date
    public var trackIDs: [UUID]

    public init(playlist: Playlist) {
        id = playlist.id
        name = playlist.name
        createdAt = playlist.createdAt
        trackIDs = playlist.trackIDs
    }

    public var value: Playlist {
        Playlist(id: id, name: name, createdAt: createdAt, trackIDs: trackIDs)
    }
}

@Model
public final class StoredPlaybackHistory {
    @Attribute(.unique) public var id: UUID
    public var payload: Data
    public var startedAt: Date

    public init(entry: PlaybackHistoryEntry) throws {
        id = entry.id
        payload = try JSONEncoder().encode(entry)
        startedAt = entry.startedAt
    }

    public func decoded() throws -> PlaybackHistoryEntry {
        try JSONDecoder().decode(PlaybackHistoryEntry.self, from: payload)
    }
}

@Model
public final class StoredArtist {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var sourceID: String
    public var payload: Data

    public init(artist: Artist) throws {
        id = artist.id
        sourceID = artist.sourceID ?? artist.id.uuidString
        payload = try JSONEncoder().encode(artist)
    }

    public func decoded() throws -> Artist {
        try JSONDecoder().decode(Artist.self, from: payload)
    }
}

@Model
public final class StoredAlbum {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var sourceID: String
    public var payload: Data

    public init(album: Album) throws {
        id = album.id
        sourceID = album.sourceID ?? album.id.uuidString
        payload = try JSONEncoder().encode(album)
    }

    public func decoded() throws -> Album {
        try JSONDecoder().decode(Album.self, from: payload)
    }
}

@Model
public final class StoredDownload {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var trackID: UUID
    public var payload: Data

    public init(record: DownloadRecord) throws {
        id = record.id
        trackID = record.trackID
        payload = try JSONEncoder().encode(record)
    }

    public func update(record: DownloadRecord) throws {
        trackID = record.trackID
        payload = try JSONEncoder().encode(record)
    }

    public func decoded() throws -> DownloadRecord {
        try JSONDecoder().decode(DownloadRecord.self, from: payload)
    }
}

public struct PersistentLibrarySnapshot: Sendable {
    public var tracks: [Track]
    public var favoriteTrackIDs: Set<UUID>
    public var playlists: [Playlist]
    public var history: [PlaybackHistoryEntry]
    public var favoriteArtists: [Artist]
    public var favoriteAlbums: [Album]
    public var downloads: [DownloadRecord]

    public init(
        tracks: [Track],
        favoriteTrackIDs: Set<UUID>,
        playlists: [Playlist],
        history: [PlaybackHistoryEntry],
        favoriteArtists: [Artist] = [],
        favoriteAlbums: [Album] = [],
        downloads: [DownloadRecord] = []
    ) {
        self.tracks = tracks
        self.favoriteTrackIDs = favoriteTrackIDs
        self.playlists = playlists
        self.history = history
        self.favoriteArtists = favoriteArtists
        self.favoriteAlbums = favoriteAlbums
        self.downloads = downloads
    }
}

@MainActor
public final class PersistentMusicLibrary {
    public let container: ModelContainer
    private let context: ModelContext

    public init(inMemory: Bool = false) throws {
        let schema = Schema([
            StoredTrack.self, StoredPlaylist.self, StoredPlaybackHistory.self,
            StoredArtist.self, StoredAlbum.self, StoredDownload.self
        ])
        let configuration = ModelConfiguration(
            "GinkoMusic",
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        container = try ModelContainer(for: schema, configurations: configuration)
        context = container.mainContext
        context.autosaveEnabled = false
    }

    public func load() throws -> PersistentLibrarySnapshot {
        let storedTracks = try context.fetch(FetchDescriptor<StoredTrack>(
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        ))
        let playlists = try context.fetch(FetchDescriptor<StoredPlaylist>(
            sortBy: [SortDescriptor(\.createdAt)]
        )).map(\.value)
        let history = try context.fetch(FetchDescriptor<StoredPlaybackHistory>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )).map { try $0.decoded() }
        let artists = try context.fetch(FetchDescriptor<StoredArtist>()).map { try $0.decoded() }
        let albums = try context.fetch(FetchDescriptor<StoredAlbum>()).map { try $0.decoded() }
        let downloads = try context.fetch(FetchDescriptor<StoredDownload>()).map { try $0.decoded() }

        return PersistentLibrarySnapshot(
            tracks: try storedTracks.map { try $0.decoded() },
            favoriteTrackIDs: Set(storedTracks.filter(\.isFavorite).map(\.id)),
            playlists: playlists,
            history: history,
            favoriteArtists: artists,
            favoriteAlbums: albums,
            downloads: downloads
        )
    }

    public func upsert(track: Track, favorite: Bool? = nil) throws {
        let id = track.id
        var descriptor = FetchDescriptor<StoredTrack>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            try existing.update(track: track)
            if let favorite { existing.isFavorite = favorite }
        } else {
            let sourceKey = track.source.stableKey
            var sourceDescriptor = FetchDescriptor<StoredTrack>(
                predicate: #Predicate { $0.sourceKey == sourceKey }
            )
            sourceDescriptor.fetchLimit = 1
            if let existing = try context.fetch(sourceDescriptor).first {
                var canonical = track
                canonical.id = existing.id
                try existing.update(track: canonical)
                if let favorite { existing.isFavorite = favorite }
            } else {
                context.insert(try StoredTrack(track: track, isFavorite: favorite ?? false))
            }
        }
        try save()
    }

    public func setFavorite(trackID: UUID, isFavorite: Bool) throws {
        var descriptor = FetchDescriptor<StoredTrack>(predicate: #Predicate { $0.id == trackID })
        descriptor.fetchLimit = 1
        guard let track = try context.fetch(descriptor).first else { return }
        track.isFavorite = isFavorite
        try save()
    }

    public func upsert(playlist: Playlist) throws {
        let id = playlist.id
        var descriptor = FetchDescriptor<StoredPlaylist>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            existing.name = playlist.name
            existing.trackIDs = playlist.trackIDs
        } else {
            context.insert(StoredPlaylist(playlist: playlist))
        }
        try save()
    }

    public func deletePlaylist(id: UUID) throws {
        let playlistID = id
        try context.delete(model: StoredPlaylist.self, where: #Predicate { $0.id == playlistID })
        try save()
    }

    public func record(history entry: PlaybackHistoryEntry) throws {
        let id = entry.id
        var descriptor = FetchDescriptor<StoredPlaybackHistory>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            existing.payload = try JSONEncoder().encode(entry)
            existing.startedAt = entry.startedAt
        } else {
            context.insert(try StoredPlaybackHistory(entry: entry))
        }
        try save()
    }

    public func favorite(artist: Artist) throws {
        let sourceID = artist.sourceID ?? artist.id.uuidString
        var descriptor = FetchDescriptor<StoredArtist>(predicate: #Predicate { $0.sourceID == sourceID })
        descriptor.fetchLimit = 1
        if try context.fetch(descriptor).isEmpty {
            context.insert(try StoredArtist(artist: artist))
            try save()
        }
    }

    public func unfavorite(artist: Artist) throws {
        let sourceID = artist.sourceID ?? artist.id.uuidString
        try context.delete(model: StoredArtist.self, where: #Predicate { $0.sourceID == sourceID })
        try save()
    }

    public func favorite(album: Album) throws {
        let sourceID = album.sourceID ?? album.id.uuidString
        var descriptor = FetchDescriptor<StoredAlbum>(predicate: #Predicate { $0.sourceID == sourceID })
        descriptor.fetchLimit = 1
        if try context.fetch(descriptor).isEmpty {
            context.insert(try StoredAlbum(album: album))
            try save()
        }
    }

    public func unfavorite(album: Album) throws {
        let sourceID = album.sourceID ?? album.id.uuidString
        try context.delete(model: StoredAlbum.self, where: #Predicate { $0.sourceID == sourceID })
        try save()
    }

    public func upsert(download record: DownloadRecord) throws {
        let id = record.id
        var descriptor = FetchDescriptor<StoredDownload>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            try existing.update(record: record)
        } else {
            context.insert(try StoredDownload(record: record))
        }
        try save()
    }

    public func deleteDownload(recordID: UUID) throws {
        let id = recordID
        try context.delete(model: StoredDownload.self, where: #Predicate { $0.id == id })
        try save()
    }

    public func replace(with snapshot: PersistentLibrarySnapshot) throws {
        try context.delete(model: StoredTrack.self)
        try context.delete(model: StoredPlaylist.self)
        try context.delete(model: StoredPlaybackHistory.self)
        try context.delete(model: StoredArtist.self)
        try context.delete(model: StoredAlbum.self)
        try context.delete(model: StoredDownload.self)
        for track in snapshot.tracks {
            context.insert(try StoredTrack(
                track: track,
                isFavorite: snapshot.favoriteTrackIDs.contains(track.id)
            ))
        }
        snapshot.playlists.forEach { context.insert(StoredPlaylist(playlist: $0)) }
        for entry in snapshot.history {
            context.insert(try StoredPlaybackHistory(entry: entry))
        }
        for artist in snapshot.favoriteArtists {
            context.insert(try StoredArtist(artist: artist))
        }
        for album in snapshot.favoriteAlbums {
            context.insert(try StoredAlbum(album: album))
        }
        for download in snapshot.downloads {
            context.insert(try StoredDownload(record: download))
        }
        try save()
    }

    private func save() throws {
        if context.hasChanges {
            try context.save()
        }
    }
}
