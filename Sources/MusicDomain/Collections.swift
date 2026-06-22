import Foundation

public struct Artist: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var sourceID: String?
    public var name: String
    public var biography: String?
    public var artworkURL: URL?

    public init(id: UUID = UUID(), sourceID: String? = nil, name: String, biography: String? = nil, artworkURL: URL? = nil) {
        self.id = id
        self.sourceID = sourceID
        self.name = name
        self.biography = biography
        self.artworkURL = artworkURL
    }
}

public struct Album: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var sourceID: String?
    public var title: String
    public var artists: [ArtistReference]
    public var releaseDate: Date?
    public var artworkURL: URL?
    public var tracks: [Track]

    public init(
        id: UUID = UUID(),
        sourceID: String? = nil,
        title: String,
        artists: [ArtistReference] = [],
        releaseDate: Date? = nil,
        artworkURL: URL? = nil,
        tracks: [Track] = []
    ) {
        self.id = id
        self.sourceID = sourceID
        self.title = title
        self.artists = artists
        self.releaseDate = releaseDate
        self.artworkURL = artworkURL
        self.tracks = tracks
    }
}

public struct Playlist: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var trackIDs: [UUID]

    public init(id: UUID = UUID(), name: String, createdAt: Date = .now, trackIDs: [UUID] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.trackIDs = trackIDs
    }
}

public struct PlaybackHistoryEntry: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var trackID: UUID
    public var startedAt: Date
    public var completedAt: Date?
    public var completionRatio: Double

    public init(
        id: UUID = UUID(),
        trackID: UUID,
        startedAt: Date = .now,
        completedAt: Date? = nil,
        completionRatio: Double = 0
    ) {
        self.id = id
        self.trackID = trackID
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.completionRatio = min(max(completionRatio, 0), 1)
    }
}
