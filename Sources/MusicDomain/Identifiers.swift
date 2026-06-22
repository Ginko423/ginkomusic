import Foundation

public enum MusicSourceIdentity: Hashable, Codable, Sendable {
    case netease(id: String)
    case local(fingerprint: String)

    public var stableKey: String {
        switch self {
        case .netease(let id): "netease:\(id)"
        case .local(let fingerprint): "local:\(fingerprint)"
        }
    }
}

public struct ArtistReference: Hashable, Codable, Sendable {
    public var id: String?
    public var name: String

    public init(id: String? = nil, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AlbumReference: Hashable, Codable, Sendable {
    public var id: String?
    public var title: String

    public init(id: String? = nil, title: String) {
        self.id = id
        self.title = title
    }
}
