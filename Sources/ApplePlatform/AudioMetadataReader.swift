import AVFoundation
import Foundation

public struct AudioFileMetadata: Sendable {
    public var title: String
    public var artists: [String]
    public var album: String?
    public var duration: TimeInterval
    public var artworkData: Data?
    public var lyrics: String?
    public var releaseYear: Int?
    public var trackNumber: Int?

    public init(
        title: String,
        artists: [String] = [],
        album: String? = nil,
        duration: TimeInterval = 0,
        artworkData: Data? = nil,
        lyrics: String? = nil,
        releaseYear: Int? = nil,
        trackNumber: Int? = nil
    ) {
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.artworkData = artworkData
        self.lyrics = lyrics
        self.releaseYear = releaseYear
        self.trackNumber = trackNumber
    }
}

public enum AudioMetadataReader {
    public static func read(url: URL) async throws -> AudioFileMetadata {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        var metadata = try await asset.load(.commonMetadata)
        for format in try await asset.load(.availableMetadataFormats) {
            metadata.append(contentsOf: try await asset.loadMetadata(for: format))
        }

        let title = try await stringValue(for: .commonIdentifierTitle, in: metadata)
            ?? fallbackTitle(for: url)
        let artistString = try await stringValue(for: .commonIdentifierArtist, in: metadata)
        let album = try await stringValue(for: .commonIdentifierAlbumName, in: metadata)
        let lyrics = try await firstStringValue(
            for: [
                .iTunesMetadataLyrics,
                .id3MetadataUnsynchronizedLyric,
                .id3MetadataSynchronizedLyric
            ],
            in: metadata
        )
        let artwork = try await dataValue(for: .commonIdentifierArtwork, in: metadata)
        let releaseDate = try await firstStringValue(
            for: [.iTunesMetadataReleaseDate, .id3MetadataYear, .id3MetadataOriginalReleaseYear, .quickTimeMetadataYear],
            in: metadata
        )
        let trackValue = try await firstStringValue(
            for: [.iTunesMetadataTrackNumber, .id3MetadataTrackNumber],
            in: metadata
        )

        return AudioFileMetadata(
            title: title,
            artists: splitArtists(artistString),
            album: album,
            duration: duration.isFinite ? duration : 0,
            artworkData: artwork,
            lyrics: lyrics,
            releaseYear: releaseDate.flatMap(firstInteger),
            trackNumber: trackValue.flatMap(firstInteger)
        )
    }

    public static func fallbackTitle(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    private static func splitArtists(_ raw: String?) -> [String] {
        guard let raw else { return [] }
        return raw
            .components(separatedBy: CharacterSet(charactersIn: ",;/"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func firstInteger(in value: String) -> Int? {
        let digits = value.drop(while: { !$0.isNumber }).prefix(while: \.isNumber)
        return Int(digits)
    }

    private static func stringValue(
        for identifier: AVMetadataIdentifier,
        in metadata: [AVMetadataItem]
    ) async throws -> String? {
        guard let item = AVMetadataItem.metadataItems(
            from: metadata,
            filteredByIdentifier: identifier
        ).first else { return nil }
        return try await item.load(.stringValue)
    }

    private static func firstStringValue(
        for identifiers: [AVMetadataIdentifier],
        in metadata: [AVMetadataItem]
    ) async throws -> String? {
        for identifier in identifiers {
            if let value = try await stringValue(for: identifier, in: metadata), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static func dataValue(
        for identifier: AVMetadataIdentifier,
        in metadata: [AVMetadataItem]
    ) async throws -> Data? {
        guard let item = AVMetadataItem.metadataItems(
            from: metadata,
            filteredByIdentifier: identifier
        ).first else { return nil }
        return try await item.load(.dataValue)
    }
}
