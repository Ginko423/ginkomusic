import Foundation
import MusicDomain
import SwiftData

@Model
final class StoredTrack {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var sourceKey: String
    var payload: Data
    var isFavorite: Bool
    var addedAt: Date

    init(track: Track, isFavorite: Bool = false, addedAt: Date = .now) throws {
        id = track.id
        sourceKey = track.source.stableKey
        payload = try JSONEncoder().encode(track)
        self.isFavorite = isFavorite
        self.addedAt = addedAt
    }

    func decoded() throws -> Track {
        try JSONDecoder().decode(Track.self, from: payload)
    }
}

@Model
final class StoredPlaylist {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var trackIDs: [UUID]

    init(playlist: Playlist) {
        id = playlist.id
        name = playlist.name
        createdAt = playlist.createdAt
        trackIDs = playlist.trackIDs
    }
}

@Model
final class StoredPlaybackHistory {
    @Attribute(.unique) var id: UUID
    var payload: Data
    var startedAt: Date

    init(entry: PlaybackHistoryEntry) throws {
        id = entry.id
        payload = try JSONEncoder().encode(entry)
        startedAt = entry.startedAt
    }
}

enum GinkoModelContainer {
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([StoredTrack.self, StoredPlaylist.self, StoredPlaybackHistory.self])
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        )
    }
}
