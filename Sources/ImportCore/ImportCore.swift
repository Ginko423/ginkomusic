import CryptoKit
import Foundation
import MusicDomain

public enum AudioImportFormat: String, Codable, Sendable {
    case mp3, m4a, aac, flac, alac, wav

    public init?(filename: String) {
        guard let ext = filename.split(separator: ".").last else { return nil }
        self.init(rawValue: ext.lowercased())
    }
}

public enum ImportStoragePolicy: String, Codable, Sendable {
    case copyIntoLibrary
    case referenceOriginal
}

public struct ImportCandidate: Hashable, Sendable {
    public var url: URL
    public var fingerprint: String
    public var fileSize: Int64
    public var storagePolicy: ImportStoragePolicy

    public init(
        url: URL,
        fingerprint: String,
        fileSize: Int64,
        storagePolicy: ImportStoragePolicy = .copyIntoLibrary
    ) {
        self.url = url
        self.fingerprint = fingerprint
        self.fileSize = fileSize
        self.storagePolicy = storagePolicy
    }
}

public enum DuplicateDetector {
    public static func areDuplicates(_ lhs: ImportCandidate, _ rhs: ImportCandidate) -> Bool {
        lhs.fingerprint == rhs.fingerprint && lhs.fileSize == rhs.fileSize
    }
}

public enum FileFingerprint {
    public static func make(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        let head = try handle.read(upToCount: 256 * 1024) ?? Data()
        let tailOffset = size > 256 * 1024 ? size - 256 * 1024 : 0
        try handle.seek(toOffset: tailOffset)
        let tail = try handle.read(upToCount: 256 * 1024) ?? Data()
        var material = Data("\(size):".utf8)
        material.append(head)
        material.append(tail)
        return SHA256.hash(data: material).map { String(format: "%02x", $0) }.joined()
    }
}
