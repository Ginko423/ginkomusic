import Foundation
import MusicDomain
import GinkoMusicUI

let presentationTests: [TestCase] = [
    TestCase(name: "home snapshot exposes explainable local sections") {
        let recent = Track(source: .local(fingerprint: "r"), title: "Recent")
        let added = Track(source: .local(fingerprint: "a"), title: "Added")
        let downloaded = Track(
            source: .local(fingerprint: "d"),
            title: "Downloaded",
            localFile: .init(relativePath: "d.flac", origin: .download)
        )
        let snapshot = HomeSnapshot(
            recentlyPlayed: [recent],
            recentlyAdded: [added],
            favoriteTracks: [recent],
            tracks: [recent, added, downloaded]
        )
        try expect(
            snapshot.sections.map(\.title) == ["最近播放", "最近添加", "喜欢的歌曲", "已下载"],
            "home should have fixed local sections"
        )
        try expect(snapshot.sections[3].tracks == [downloaded], "download section should filter local files")
    },
    TestCase(name: "search grouping keeps songs artists and albums separate") {
        let track = Track(
            source: .netease(id: "1"),
            title: "Song",
            artists: [.init(id: "2", name: "Artist")],
            album: .init(id: "3", title: "Album")
        )
        let groups = SearchGroups(tracks: [track])
        try expect(groups.artists.map(\.name) == ["Artist"], "artists should group")
        try expect(groups.albums.map(\.title) == ["Album"], "albums should group")
    }
]
