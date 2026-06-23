import Foundation
import MusicDomain

public struct HomeSection: Identifiable, Hashable, Sendable {
    public var id: String { title }
    public var title: String
    public var tracks: [Track]

    public init(title: String, tracks: [Track]) {
        self.title = title
        self.tracks = tracks
    }
}

public struct HomeSnapshot: Hashable, Sendable {
    public var sections: [HomeSection]

    public init(
        recentlyPlayed: [Track],
        recentlyAdded: [Track],
        favoriteTracks: [Track] = [],
        tracks: [Track]
    ) {
        sections = [
            HomeSection(title: "最近播放", tracks: recentlyPlayed),
            HomeSection(title: "最近添加", tracks: recentlyAdded),
            HomeSection(title: "喜欢的歌曲", tracks: favoriteTracks),
            HomeSection(title: "已下载", tracks: tracks.filter(\.isAvailableOffline))
        ]
    }
}

public struct SearchGroups: Sendable {
    public var tracks: [Track]
    public var artists: [Artist]
    public var albums: [Album]

    public init(tracks: [Track]) {
        self.tracks = tracks
        var artistNames: Set<String> = []
        var albumNames: Set<String> = []
        artists = tracks.flatMap(\.artists).compactMap {
            guard artistNames.insert($0.name).inserted else { return nil }
            return Artist(sourceID: $0.id, name: $0.name)
        }
        albums = tracks.compactMap {
            guard let album = $0.album, albumNames.insert(album.title).inserted else { return nil }
            return Album(sourceID: album.id, title: album.title, artists: $0.artists)
        }
    }
}
