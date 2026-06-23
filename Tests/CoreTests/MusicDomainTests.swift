import Foundation
import MusicDomain

let musicDomainTests: [TestCase] = [
    TestCase(name: "user overrides preserve remote metadata") {
        let track = Track(
            source: .netease(id: "42"),
            title: "Remote title",
            artists: [ArtistReference(id: "7", name: "Remote artist")],
            album: AlbumReference(id: "9", title: "Remote album"),
            duration: 180
        )
        let edited = track.applying(
            UserTrackOverrides(title: "My title", artistNames: ["My artist"])
        )
        try expect(edited.displayTitle == "My title", "override title should display")
        try expect(edited.displayArtist == "My artist", "override artist should display")
        try expect(edited.title == "Remote title", "remote title should remain intact")
    },
    TestCase(name: "local files are available offline") {
        let downloaded = Track(
            source: .netease(id: "1"),
            title: "Downloaded",
            localFile: LocalAudioFile(relativePath: "Audio/1.flac", origin: .download)
        )
        let imported = Track(
            source: .local(fingerprint: "abc"),
            title: "Imported",
            localFile: LocalAudioFile(relativePath: "Imports/a.mp3", origin: .import)
        )
        let remote = Track(source: .netease(id: "2"), title: "Remote")
        try expect(downloaded.isAvailableOffline, "download should be offline")
        try expect(imported.isAvailableOffline, "import should be offline")
        try expect(!remote.isAvailableOffline, "remote-only track should not be offline")
    },
    TestCase(name: "source identity remains stable") {
        let first = Track(source: .netease(id: "100"), title: "First")
        let second = Track(source: .netease(id: "100"), title: "Renamed")
        try expect(first.source == second.source, "same source ID should compare equal")
        try expect(first.source.stableKey == "netease:100", "stable key should be namespaced")
    },
    TestCase(name: "track exposes navigable artist and album entities") {
        let track = Track(
            source: .netease(id: "100"),
            title: "Song",
            artists: [ArtistReference(id: "7", name: "Artist")],
            album: AlbumReference(id: "9", title: "Album"),
            artworkURL: URL(string: "https://example.com/cover.jpg")
        )
        try expect(track.linkedArtists.first?.sourceID == "7", "artist links should preserve source IDs")
        try expect(track.linkedArtists.first?.name == "Artist", "artist links should preserve names")
        try expect(track.linkedAlbum?.sourceID == "9", "album link should preserve source ID")
        try expect(track.linkedAlbum?.artists == track.artists, "album link should preserve artist references")
        try expect(track.linkedAlbum?.artworkURL == track.artworkURL, "album link should reuse track artwork")
        try expect(track.linkedArtists.first?.id == track.linkedArtists.first?.id, "artist navigation identity should be stable")
        try expect(track.linkedAlbum?.id == track.linkedAlbum?.id, "album navigation identity should be stable")
    }
]
