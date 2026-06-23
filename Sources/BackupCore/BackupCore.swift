import CryptoKit
import Foundation
import MusicDomain

public struct BackupOptions: Hashable, Codable, Sendable {
    public var includeArtwork: Bool
    public var includeLyrics: Bool
    public var includeAudio: Bool

    public static let `default` = BackupOptions(includeArtwork: true, includeLyrics: true, includeAudio: false)

    public init(includeArtwork: Bool, includeLyrics: Bool, includeAudio: Bool) {
        self.includeArtwork = includeArtwork
        self.includeLyrics = includeLyrics
        self.includeAudio = includeAudio
    }
}

public struct MusicBackup: Hashable, Codable, Sendable {
    public var schemaVersion: Int
    public var createdAt: Date
    public var tracks: [Track]
    public var playlists: [Playlist]
    public var history: [PlaybackHistoryEntry]
    public var favoriteTrackIDs: Set<UUID>
    public var favoriteArtists: [Artist]
    public var favoriteAlbums: [Album]

    public init(
        schemaVersion: Int = 1,
        createdAt: Date = .now,
        tracks: [Track],
        playlists: [Playlist],
        history: [PlaybackHistoryEntry],
        favoriteTrackIDs: Set<UUID> = [],
        favoriteArtists: [Artist] = [],
        favoriteAlbums: [Album] = []
    ) {
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.tracks = tracks
        self.playlists = playlists
        self.history = history
        self.favoriteTrackIDs = favoriteTrackIDs
        self.favoriteArtists = favoriteArtists
        self.favoriteAlbums = favoriteAlbums
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, createdAt, tracks, playlists, history, favoriteTrackIDs
        case favoriteArtists, favoriteAlbums
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        tracks = try container.decode([Track].self, forKey: .tracks)
        playlists = try container.decode([Playlist].self, forKey: .playlists)
        history = try container.decode([PlaybackHistoryEntry].self, forKey: .history)
        favoriteTrackIDs = try container.decodeIfPresent(Set<UUID>.self, forKey: .favoriteTrackIDs) ?? []
        favoriteArtists = try container.decodeIfPresent([Artist].self, forKey: .favoriteArtists) ?? []
        favoriteAlbums = try container.decodeIfPresent([Album].self, forKey: .favoriteAlbums) ?? []
    }
}

public enum BackupCodec {
    public static func encode(_ backup: MusicBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(backup)
    }

    public static func decode(_ data: Data) throws -> MusicBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(MusicBackup.self, from: data)
    }
}

public enum RestorePlanner {
    public static func merge(existing: [Track], incoming: [Track]) -> [Track] {
        var values = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        for remote in incoming {
            if let local = values[remote.id] {
                var merged = remote
                merged.userOverrides = local.userOverrides
                merged.localFile = local.localFile ?? remote.localFile
                values[remote.id] = merged
            } else {
                values[remote.id] = remote
            }
        }
        return values.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }
}

public enum EncryptedBackupCodec {
    private static let magic = Data("GINKOBK1".utf8)

    public static func encrypt(_ backup: MusicBackup, password: String) throws -> Data {
        let plaintext = try BackupCodec.encode(backup)
        let salt = randomData(count: 16)
        let key = deriveKey(password: password, salt: salt)
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else { throw BackupEncryptionError.invalidPayload }
        return magic + salt + combined
    }

    public static func decrypt(_ data: Data, password: String) throws -> MusicBackup {
        guard data.count > magic.count + 16, data.prefix(magic.count) == magic else {
            throw BackupEncryptionError.invalidPayload
        }
        let saltStart = magic.count
        let saltEnd = saltStart + 16
        let salt = data[saltStart..<saltEnd]
        let combined = data[saltEnd...]
        let box = try AES.GCM.SealedBox(combined: combined)
        let plaintext = try AES.GCM.open(box, using: deriveKey(password: password, salt: Data(salt)))
        return try BackupCodec.decode(plaintext)
    }

    private static func deriveKey(password: String, salt: Data) -> SymmetricKey {
        var material = salt
        material.append(Data(password.utf8))
        for _ in 0..<10_000 {
            material = Data(SHA256.hash(data: material))
        }
        return SymmetricKey(data: material)
    }

    private static func randomData(count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }
}

public enum BackupEncryptionError: Error {
    case invalidPayload
}
