import Foundation

public struct LocalAudioFile: Hashable, Codable, Sendable {
    public enum Origin: String, Codable, Sendable {
        case download
        case `import`
    }

    public var relativePath: String
    public var origin: Origin

    public init(relativePath: String, origin: Origin) {
        self.relativePath = relativePath
        self.origin = origin
    }
}

public struct UserTrackOverrides: Hashable, Codable, Sendable {
    public var title: String?
    public var artistNames: [String]?
    public var albumTitle: String?
    public var releaseYear: Int?
    public var trackNumber: Int?

    public init(
        title: String? = nil,
        artistNames: [String]? = nil,
        albumTitle: String? = nil,
        releaseYear: Int? = nil,
        trackNumber: Int? = nil
    ) {
        self.title = title
        self.artistNames = artistNames
        self.albumTitle = albumTitle
        self.releaseYear = releaseYear
        self.trackNumber = trackNumber
    }
}

public struct Track: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var source: MusicSourceIdentity
    public var title: String
    public var artists: [ArtistReference]
    public var album: AlbumReference?
    public var duration: TimeInterval
    public var artworkURL: URL?
    public var localFile: LocalAudioFile?
    public var userOverrides: UserTrackOverrides

    public init(
        id: UUID = UUID(),
        source: MusicSourceIdentity,
        title: String,
        artists: [ArtistReference] = [],
        album: AlbumReference? = nil,
        duration: TimeInterval = 0,
        artworkURL: URL? = nil,
        localFile: LocalAudioFile? = nil,
        userOverrides: UserTrackOverrides = .init()
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.artworkURL = artworkURL
        self.localFile = localFile
        self.userOverrides = userOverrides
    }

    public var displayTitle: String {
        userOverrides.title?.nilIfBlank ?? title
    }

    public var displayArtist: String {
        let names = userOverrides.artistNames?.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            ?? artists.map(\.name)
        return names.joined(separator: ", ")
    }

    public var displayAlbum: String? {
        userOverrides.albumTitle?.nilIfBlank ?? album?.title
    }

    public var isAvailableOffline: Bool {
        localFile != nil
    }

    public func applying(_ overrides: UserTrackOverrides) -> Track {
        var copy = self
        copy.userOverrides = overrides
        return copy
    }
}

private extension String {
    var nilIfBlank: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
