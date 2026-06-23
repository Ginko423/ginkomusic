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
    public var lyricsRelativePath: String?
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
        lyricsRelativePath: String? = nil,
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
        self.lyricsRelativePath = lyricsRelativePath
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

    public var linkedArtists: [Artist] {
        artists.map {
            Artist(
                id: stableNavigationID("artist:\($0.id ?? $0.name)"),
                sourceID: $0.id,
                name: $0.name
            )
        }
    }

    public var linkedAlbum: Album? {
        guard let album else { return nil }
        return Album(
            id: stableNavigationID("album:\(album.id ?? album.title)"),
            sourceID: album.id,
            title: album.title,
            artists: artists,
            artworkURL: artworkURL
        )
    }

    public func applying(_ overrides: UserTrackOverrides) -> Track {
        var copy = self
        copy.userOverrides = overrides
        return copy
    }
}

private func stableNavigationID(_ value: String) -> UUID {
    func fnv1a(_ bytes: some Sequence<UInt8>, seed: UInt64) -> UInt64 {
        bytes.reduce(seed) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }

    let bytes = Array(value.utf8)
    let high = fnv1a(bytes, seed: 14_695_981_039_346_656_037)
    let low = fnv1a(bytes.reversed(), seed: 10_995_116_282_11)
    let raw = String(format: "%016llx%016llx", high, low)
    let uuid = "\(raw.prefix(8))-\(raw.dropFirst(8).prefix(4))-\(raw.dropFirst(12).prefix(4))-\(raw.dropFirst(16).prefix(4))-\(raw.dropFirst(20))"
    return UUID(uuidString: uuid)!
}

private extension String {
    var nilIfBlank: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
