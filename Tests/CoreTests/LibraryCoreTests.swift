import Foundation
import MusicDomain
import LibraryCore

let libraryCoreTests: [TestCase] = [
    TestCase(name: "favorite and download states are independent") {
        let library = InMemoryMusicLibrary()
        let track = Track(source: .netease(id: "1"), title: "One")
        await library.upsert(track)
        await library.setFavorite(trackID: track.id, isFavorite: true)
        let isFavorite = await library.isFavorite(trackID: track.id)
        let remoteTrack = await library.track(id: track.id)
        try expect(isFavorite, "track should be favorite")
        try expect(!(remoteTrack?.isAvailableOffline ?? true), "favorite should not imply download")
        let local = Track(
            id: track.id,
            source: track.source,
            title: track.title,
            localFile: LocalAudioFile(relativePath: "1.mp3", origin: .download)
        )
        await library.upsert(local)
        await library.setFavorite(trackID: track.id, isFavorite: false)
        let isStillFavorite = await library.isFavorite(trackID: track.id)
        let localTrack = await library.track(id: track.id)
        try expect(!isStillFavorite, "unfavorite should change favorite only")
        try expect(localTrack?.isAvailableOffline ?? false, "download should remain")
    },
    TestCase(name: "playlist order and uniqueness are preserved") {
        let library = InMemoryMusicLibrary()
        let first = Track(source: .local(fingerprint: "a"), title: "A")
        let second = Track(source: .local(fingerprint: "b"), title: "B")
        await library.upsert(first)
        await library.upsert(second)
        let playlist = await library.createPlaylist(name: "Mix")
        await library.add(trackID: first.id, to: playlist.id)
        await library.add(trackID: second.id, to: playlist.id)
        await library.add(trackID: first.id, to: playlist.id)
        let stored = await library.playlist(id: playlist.id)
        try expect(stored?.trackIDs == [first.id, second.id], "duplicates should be ignored")
    },
    TestCase(name: "history is newest first and clearable") {
        let library = InMemoryMusicLibrary()
        let id = UUID()
        await library.record(PlaybackHistoryEntry(trackID: id, startedAt: Date(timeIntervalSince1970: 1)))
        await library.record(PlaybackHistoryEntry(trackID: id, startedAt: Date(timeIntervalSince1970: 2)))
        let history = await library.history()
        try expect(history.map(\.startedAt) == [
            Date(timeIntervalSince1970: 2),
            Date(timeIntervalSince1970: 1)
        ], "history should sort newest first")
        await library.clearHistory()
        let cleared = await library.history()
        try expect(cleared.isEmpty, "history should clear")
    }
]
