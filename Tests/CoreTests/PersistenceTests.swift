import ApplePlatform
import DownloadCore
import Foundation
import MusicDomain

let persistenceTests: [TestCase] = [
    TestCase(name: "SwiftData library reloads tracks playlists favorites and history") {
        let library = try await MainActor.run { try PersistentMusicLibrary(inMemory: true) }
        let track = Track(source: .local(fingerprint: "persistent"), title: "Persistent")
        let playlist = Playlist(name: "Saved", trackIDs: [track.id])
        let history = PlaybackHistoryEntry(trackID: track.id, completionRatio: 0.75)
        let artist = Artist(sourceID: "artist", name: "Artist")
        let album = Album(sourceID: "album", title: "Album")
        let download = DownloadRecord(trackID: track.id, requestedQuality: .lossless)

        try await MainActor.run {
            try library.upsert(track: track, favorite: true)
            try library.upsert(playlist: playlist)
            try library.record(history: history)
            try library.favorite(artist: artist)
            try library.favorite(album: album)
            try library.upsert(download: download)
        }

        let snapshot = try await MainActor.run { try library.load() }
        try expect(snapshot.tracks == [track], "track should reload from SwiftData")
        try expect(snapshot.favoriteTrackIDs == [track.id], "favorite should reload")
        try expect(snapshot.playlists == [playlist], "playlist should reload")
        try expect(snapshot.history == [history], "history should reload")
        try expect(snapshot.favoriteArtists == [artist], "artist favorite should reload")
        try expect(snapshot.favoriteAlbums == [album], "album favorite should reload")
        try expect(snapshot.downloads == [download], "download task should reload")
    },
    TestCase(name: "SwiftData track updates preserve favorite state") {
        let library = try await MainActor.run { try PersistentMusicLibrary(inMemory: true) }
        let track = Track(source: .netease(id: "11"), title: "Before")
        try await MainActor.run { try library.upsert(track: track, favorite: true) }
        var edited = track
        edited.userOverrides = UserTrackOverrides(title: "After")
        try await MainActor.run { try library.upsert(track: edited) }

        let snapshot = try await MainActor.run { try library.load() }
        try expect(snapshot.tracks.first?.displayTitle == "After", "metadata should update")
        try expect(snapshot.favoriteTrackIDs.contains(track.id), "favorite must survive update")
    },
    TestCase(name: "SwiftData deduplicates tracks by source identity") {
        let library = try await MainActor.run { try PersistentMusicLibrary(inMemory: true) }
        let first = Track(source: .netease(id: "same-source"), title: "First")
        let duplicate = Track(source: .netease(id: "same-source"), title: "Updated")
        try await MainActor.run {
            try library.upsert(track: first, favorite: true)
            try library.upsert(track: duplicate)
        }

        let snapshot = try await MainActor.run { try library.load() }
        try expect(snapshot.tracks.count == 1, "same source should not create duplicates")
        try expect(snapshot.tracks[0].id == first.id, "stable local id should be preserved")
        try expect(snapshot.tracks[0].title == "Updated", "metadata should update")
        try expect(snapshot.favoriteTrackIDs.contains(first.id), "favorite should remain attached")
    }
]
