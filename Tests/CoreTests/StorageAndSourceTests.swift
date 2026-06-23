import ApplePlatform
import Foundation
import MusicDomain
import DownloadCore
import ImportCore
import BackupCore
import MusicSource

let storageAndSourceTests: [TestCase] = [
    TestCase(name: "download state transitions and quality fallback") {
        let id = UUID()
        var record = DownloadRecord(trackID: id, requestedQuality: .hiRes)
        record.expectedChecksum = "abc123"
        try record.apply(.start(totalBytes: 100))
        try record.apply(.progress(receivedBytes: 40))
        try record.apply(.pause(resumeData: Data([1, 2])))
        try expect(record.state == .paused, "download should pause")
        try expect(record.receivedBytes == 40, "progress should persist")
        try expect(record.expectedChecksum == "abc123", "download should preserve expected checksum")
        try expect(AudioQuality.hiRes.fallbackOrder == [.hiRes, .lossless, .high, .standard], "quality should degrade predictably")
    },
    TestCase(name: "import recognizes formats and duplicate identities") {
        try expect(AudioImportFormat(filename: "song.FLAC") == .flac, "FLAC should be supported case-insensitively")
        try expect(AudioImportFormat(filename: "notes.txt") == nil, "text should be rejected")
        let first = ImportCandidate(url: URL(fileURLWithPath: "/a.mp3"), fingerprint: "same", fileSize: 10)
        let second = ImportCandidate(url: URL(fileURLWithPath: "/b.mp3"), fingerprint: "same", fileSize: 10)
        try expect(DuplicateDetector.areDuplicates(first, second), "matching fingerprint and size should duplicate")
    },
    TestCase(name: "file fingerprint changes when media content changes") {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("one.mp3")
        let second = directory.appendingPathComponent("two.mp3")
        try Data("alpha".utf8).write(to: first)
        try Data("beta".utf8).write(to: second)
        let firstFingerprint = try FileFingerprint.make(for: first)
        let secondFingerprint = try FileFingerprint.make(for: second)
        try expect(firstFingerprint != secondFingerprint, "different file content should not deduplicate")
        try expect(
            AudioMetadataReader.fallbackTitle(for: first) == "one",
            "metadata fallback should use filename"
        )
    },
    TestCase(name: "backup defaults to metadata and round trips") {
        let track = Track(source: .netease(id: "8"), title: "Eight")
        let archive = MusicBackup(tracks: [track], playlists: [], history: [])
        let data = try BackupCodec.encode(archive)
        let decoded = try BackupCodec.decode(data)
        try expect(decoded.tracks == [track], "backup should round trip")
        try expect(!BackupOptions.default.includeAudio, "audio should be opt-in")
    },
    TestCase(name: "restore merge keeps local edits") {
        let id = UUID()
        let existing = Track(id: id, source: .netease(id: "9"), title: "Remote", userOverrides: .init(title: "Mine"))
        let incoming = Track(id: id, source: .netease(id: "9"), title: "Updated")
        let merged = RestorePlanner.merge(existing: [existing], incoming: [incoming])
        try expect(merged[0].displayTitle == "Mine", "local override should win")
        try expect(merged[0].title == "Updated", "remote metadata should refresh")
    },
    TestCase(name: "password protected backup decrypts only with correct password") {
        let backup = MusicBackup(
            tracks: [Track(source: .local(fingerprint: "secret"), title: "Secret")],
            playlists: [],
            history: []
        )
        let encrypted = try EncryptedBackupCodec.encrypt(backup, password: "correct horse")
        let decoded = try EncryptedBackupCodec.decrypt(encrypted, password: "correct horse")
        try expect(decoded.tracks.first?.title == "Secret", "correct password should decrypt")
        var rejected = false
        do {
            _ = try EncryptedBackupCodec.decrypt(encrypted, password: "wrong")
        } catch {
            rejected = true
        }
        try expect(rejected, "wrong password must be rejected")
    },
    TestCase(name: "EAPI framing uses stable MD5 and AES round trip") {
        try expect(EAPICrypto.md5Hex("hello") == "5d41402abc4b2a76b9719d911017c592", "MD5 vector should match")
        let framed = EAPICrypto.frame(path: "/api/test", json: "{\"id\":1}")
        try expect(framed.contains("-36cd479b6b5-"), "frame should include separator")
        let encrypted = try EAPICrypto.encrypt(framed)
        let decrypted = try EAPICrypto.decrypt(encrypted)
        try expect(decrypted == framed, "AES ECB should round trip")
    },
    TestCase(name: "search response maps into domain tracks") {
        let json = """
        {"code":200,"result":{"songs":[{"id":42,"name":"Song","duration":123000,"artists":[{"id":7,"name":"Artist"}],"album":{"id":9,"name":"Album","picUrl":"https://example.com/a.jpg"}}]}}
        """
        let result = try NeteaseDecoder.decodeSearch(Data(json.utf8))
        try expect(result.first?.source.stableKey == "netease:42", "source ID should map")
        try expect(result.first?.duration == 123, "milliseconds should become seconds")
    },
    TestCase(name: "artist and album payloads map to detail models") {
        let artistJSON = """
        {"artist":{"id":7,"name":"Artist","briefDesc":"Bio","picUrl":"https://example.com/artist.jpg"},"hotSongs":[]}
        """
        let albumJSON = """
        {"album":{"id":9,"name":"Album","publishTime":0,"picUrl":"https://example.com/album.jpg","artists":[{"id":7,"name":"Artist"}],"songs":[]}}
        """
        let artist = try NeteaseDecoder.decodeArtist(Data(artistJSON.utf8))
        let album = try NeteaseDecoder.decodeAlbum(Data(albumJSON.utf8))
        try expect(artist.artist.name == "Artist", "artist detail should decode")
        try expect(album.title == "Album", "album detail should decode")
    },
    TestCase(name: "netease client retries one transient request") {
        let transport = FlakyTransport()
        let client = NeteaseMusicSourceClient(transport: transport)
        let results = try await client.search("Song", limit: 1)
        try expect(results.first?.title == "Song", "retry should eventually decode result")
        let attempts = await transport.attempts
        try expect(attempts == 2, "one retry should make two attempts")
    },
    TestCase(name: "optional live netease search smoke test") {
        guard ProcessInfo.processInfo.environment["GINKO_LIVE_TEST"] == "1" else { return }
        let client = LiveNeteaseMusicSourceClient(transport: .shared)
        let results = try await client.search("晴天", limit: 1)
        try expect(!results.isEmpty, "live search should return at least one result")
        guard case .netease(let sourceID) = results[0].source else {
            throw TestFailure(description: "live result should use netease identity")
        }
        let lyrics = try await client.lyrics(for: sourceID)
        let stream = try await client.stream(for: sourceID, quality: "standard")
        try expect(!lyrics.isEmpty, "live lyrics should not be empty")
        try expect(stream.url.scheme == "https", "stream URL should be upgraded to HTTPS")
        var probe = URLRequest(url: stream.url)
        probe.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        let (_, response) = try await URLSession.shared.data(for: probe)
        let status = response.statusCode
        try expect(status == 200 || status == 206, "HTTPS stream endpoint should accept byte ranges")
        if let artistID = results[0].artists.first?.id {
            let artist = try await client.artist(id: artistID)
            try expect(!artist.artist.name.isEmpty, "artist detail should load")
        }
        if let albumID = results[0].album?.id {
            let album = try await client.album(id: albumID)
            try expect(!album.title.isEmpty, "album detail should load")
        }
    }
]

private actor FlakyTransport: HTTPTransport {
    private(set) var attempts = 0

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        attempts += 1
        if attempts == 1 { throw URLError(.timedOut) }
        let json = """
        {"code":200,"result":{"songs":[{"id":42,"name":"Song","duration":1000,"artists":[],"album":{"id":9,"name":"Album","picUrl":null}}]}}
        """
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data(json.utf8), response)
    }
}
