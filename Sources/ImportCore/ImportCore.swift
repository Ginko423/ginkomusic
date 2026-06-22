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
