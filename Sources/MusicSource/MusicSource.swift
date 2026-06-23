import CommonCrypto
import CryptoKit
import Foundation
import MusicDomain

public enum MusicSourceError: Error, Sendable {
    case invalidResponse
    case unavailable
    case cryptoFailure(Int32)
}

public struct StreamResource: Hashable, Sendable {
    public var url: URL
    public var quality: String
    public var size: Int64?
    public var md5: String?

    public init(url: URL, quality: String, size: Int64? = nil, md5: String? = nil) {
        self.url = url
        self.quality = quality
        self.size = size
        self.md5 = md5
    }
}

public struct LyricResource: Hashable, Sendable {
    public var original: String
    public var translation: String?

    public init(original: String, translation: String? = nil) {
        self.original = original
        self.translation = translation
    }
}

public protocol MusicSourceClient: Sendable {
    func search(_ query: String, limit: Int) async throws -> [Track]
    func artist(id: String) async throws -> ArtistDetail
    func album(id: String) async throws -> Album
    func stream(for sourceID: String, quality: String) async throws -> StreamResource
    func lyrics(for sourceID: String) async throws -> String
}

public struct ArtistDetail: Hashable, Sendable {
    public var artist: Artist
    public var hotSongs: [Track]
    public var albums: [Album]

    public init(artist: Artist, hotSongs: [Track], albums: [Album]) {
        self.artist = artist
        self.hotSongs = hotSongs
        self.albums = albums
    }
}

public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension URLSession: HTTPTransport {
    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await data(for: request, delegate: nil)
        guard let http = response as? HTTPURLResponse else { throw MusicSourceError.invalidResponse }
        return (data, http)
    }
}

public enum EAPICrypto {
    private static let key = Data("e82ckenh8dichen8".utf8)
    private static let separator = "36cd479b6b5"

    public static func md5Hex(_ value: String) -> String {
        Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func frame(path: String, json: String) -> String {
        let digest = md5Hex("nobody\(path)use\(json)md5forencrypt")
        return "\(path)-\(separator)-\(json)-\(separator)-\(digest)"
    }

    public static func encrypt(_ value: String) throws -> Data {
        try crypt(Data(value.utf8), operation: CCOperation(kCCEncrypt), usePadding: true)
    }

    public static func decrypt(_ data: Data) throws -> String {
        let decrypted = try crypt(data, operation: CCOperation(kCCDecrypt), usePadding: true)
        guard let result = String(data: decrypted, encoding: .utf8) else { throw MusicSourceError.invalidResponse }
        return result
    }

    public static func formBody(path: String, json: String) throws -> Data {
        let encrypted = try encrypt(frame(path: path, json: json))
        return Data("params=\(encrypted.map { String(format: "%02X", $0) }.joined())".utf8)
    }

    private static func crypt(_ input: Data, operation: CCOperation, usePadding: Bool) throws -> Data {
        var output = Data(count: input.count + kCCBlockSizeAES128)
        let outputCapacity = output.count
        var moved = 0
        let options = CCOptions(kCCOptionECBMode | (usePadding ? kCCOptionPKCS7Padding : 0))
        let status = output.withUnsafeMutableBytes { outputBytes in
            input.withUnsafeBytes { inputBytes in
                key.withUnsafeBytes { keyBytes in
                    CCCrypt(
                        operation,
                        CCAlgorithm(kCCAlgorithmAES),
                        options,
                        keyBytes.baseAddress,
                        key.count,
                        nil,
                        inputBytes.baseAddress,
                        input.count,
                        outputBytes.baseAddress,
                        outputCapacity,
                        &moved
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw MusicSourceError.cryptoFailure(status) }
        output.removeSubrange(moved..<output.count)
        return output
    }
}

public enum NeteaseDecoder {
    public static func decodeSearch(_ data: Data) throws -> [Track] {
        let response = try JSONDecoder().decode(SearchResponse.self, from: data)
        return response.result.songs.map { song in
            Track(
                source: .netease(id: String(song.id)),
                title: song.name,
                artists: song.artists.map { ArtistReference(id: String($0.id), name: $0.name) },
                album: AlbumReference(id: String(song.album.id), title: song.album.name),
                duration: TimeInterval(song.duration) / 1000,
                artworkURL: song.album.picUrl.flatMap(URL.init(string:))
            )
        }
    }

    public static func decodeArtist(_ data: Data, albumsData: Data? = nil) throws -> ArtistDetail {
        let response = try JSONDecoder().decode(ArtistResponse.self, from: data)
        let item = response.artist
        let albums = try albumsData.map {
            try JSONDecoder().decode(ArtistAlbumsResponse.self, from: $0).hotAlbums
        } ?? []
        return ArtistDetail(
            artist: Artist(
                sourceID: String(item.id),
                name: item.name,
                biography: item.briefDesc,
                artworkURL: item.picUrl.flatMap(URL.init(string:))
            ),
            hotSongs: response.hotSongs.map(mapSong),
            albums: albums.map {
                Album(
                    sourceID: String($0.id),
                    title: $0.name,
                    artists: [ArtistReference(id: String(item.id), name: item.name)],
                    artworkURL: $0.picUrl.flatMap(URL.init(string:))
                )
            }
        )
    }

    public static func decodeAlbum(_ data: Data) throws -> Album {
        let response = try JSONDecoder().decode(AlbumResponse.self, from: data)
        return Album(
            sourceID: String(response.album.id),
            title: response.album.name,
            artists: response.album.artists.map { ArtistReference(id: String($0.id), name: $0.name) },
            releaseDate: Date(timeIntervalSince1970: TimeInterval(response.album.publishTime) / 1000),
            artworkURL: response.album.picUrl.flatMap(URL.init(string:)),
            tracks: response.album.songs.map(mapSong)
        )
    }

    private static func mapSong(_ song: SongDTO) -> Track {
        Track(
            source: .netease(id: String(song.id)),
            title: song.name,
            artists: song.artists.map { ArtistReference(id: String($0.id), name: $0.name) },
            album: song.album.map { AlbumReference(id: String($0.id), title: $0.name) },
            duration: TimeInterval(song.duration) / 1000,
            artworkURL: song.album?.picUrl.flatMap(URL.init(string:))
        )
    }

    private struct SearchResponse: Decodable {
        let result: Result
        struct Result: Decodable { let songs: [Song] }
        struct Song: Decodable {
            let id: Int
            let name: String
            let duration: Int
            let artists: [Artist]
            let album: Album
        }
        struct Artist: Decodable { let id: Int; let name: String }
        struct Album: Decodable { let id: Int; let name: String; let picUrl: String? }
    }

    private struct SongDTO: Decodable {
        let id: Int
        let name: String
        let duration: Int
        let artists: [PersonDTO]
        let album: AlbumDTO?
    }

    private struct PersonDTO: Decodable { let id: Int; let name: String }
    private struct AlbumDTO: Decodable { let id: Int; let name: String; let picUrl: String? }

    private struct ArtistResponse: Decodable {
        let artist: ArtistDTO
        let hotSongs: [SongDTO]
        struct ArtistDTO: Decodable {
            let id: Int
            let name: String
            let briefDesc: String?
            let picUrl: String?
        }
    }

    private struct ArtistAlbumsResponse: Decodable {
        let hotAlbums: [AlbumDTO]
    }

    private struct AlbumResponse: Decodable {
        let album: AlbumPayload
        struct AlbumPayload: Decodable {
            let id: Int
            let name: String
            let publishTime: Int64
            let picUrl: String?
            let artists: [PersonDTO]
            let songs: [SongDTO]
        }
    }
}

public struct NeteaseClientConfiguration: Hashable, Sendable {
    public var baseURL: URL
    public var appVersion: String
    public var userAgent: String
    public var musicU: String?

    public init(
        baseURL: URL = URL(string: "https://music.163.com")!,
        appVersion: String = "9.3.40",
        userAgent: String = "NeteaseMusic/9.3.40 Android",
        musicU: String? = nil
    ) {
        self.baseURL = baseURL
        self.appVersion = appVersion
        self.userAgent = userAgent
        self.musicU = musicU
    }
}

public actor NeteaseMusicSourceClient<Transport: HTTPTransport>: MusicSourceClient {
    private let transport: Transport
    private let configuration: NeteaseClientConfiguration

    public init(transport: Transport, configuration: NeteaseClientConfiguration = .init()) {
        self.transport = transport
        self.configuration = configuration
    }

    public func search(_ query: String, limit: Int = 30) async throws -> [Track] {
        let json = #"{"s":"\#(escape(query))","limit":\#(limit),"offset":0,"type":1}"#
        let data = try await request(path: "/api/v1/search/song/get", json: json)
        return try NeteaseDecoder.decodeSearch(data)
    }

    public func artist(id: String) async throws -> ArtistDetail {
        let data = try await get(path: "/api/artist/\(id)")
        let albums = try await get(path: "/api/artist/albums/\(id)?offset=0&limit=100")
        return try NeteaseDecoder.decodeArtist(data, albumsData: albums)
    }

    public func album(id: String) async throws -> Album {
        let data = try await get(path: "/api/album/\(id)")
        return try NeteaseDecoder.decodeAlbum(data)
    }

    public func stream(for sourceID: String, quality: String) async throws -> StreamResource {
        let json = #"{"ids":"[\"\#(sourceID)\"]","level":"\#(escape(quality))","encodeType":"mp3"}"#
        let data = try await request(path: "/api/song/enhance/player/url/v1", json: json)
        let response = try JSONDecoder().decode(StreamResponse.self, from: data)
        guard let item = response.data.first, let rawURL = URL(string: item.url ?? "") else {
            throw MusicSourceError.unavailable
        }
        var components = URLComponents(url: rawURL, resolvingAgainstBaseURL: false)
        if components?.scheme == "http" {
            components?.scheme = "https"
        }
        guard let url = components?.url else { throw MusicSourceError.invalidResponse }
        return StreamResource(url: url, quality: item.level ?? quality, size: item.size, md5: item.md5)
    }

    public func lyrics(for sourceID: String) async throws -> String {
        try await lyricResource(for: sourceID).original
    }

    public func lyricResource(for sourceID: String) async throws -> LyricResource {
        let json = #"{"id":\#(sourceID),"lv":-1,"kv":-1,"tv":-1,"yv":-1}"#
        let data = try await request(path: "/api/song/lyric", json: json)
        let response = try JSONDecoder().decode(LyricResponse.self, from: data)
        return LyricResource(
            original: response.lrc?.lyric ?? "",
            translation: response.tlyric?.lyric
        )
    }

    private func request(path: String, json: String) async throws -> Data {
        let endpointPath = path.replacingOccurrences(of: "/api/", with: "/eapi/")
        var request = URLRequest(url: configuration.baseURL.appendingPathComponent(endpointPath))
        request.httpMethod = "POST"
        request.httpBody = try EAPICrypto.formBody(path: path, json: json)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(configuration.userAgent, forHTTPHeaderField: "User-Agent")
        var cookies = "appver=\(configuration.appVersion); os=Android"
        if let musicU = configuration.musicU { cookies += "; MUSIC_U=\(musicU)" }
        request.setValue(cookies, forHTTPHeaderField: "Cookie")
        var lastError: Error?
        for _ in 0..<2 {
            do {
                let (data, response) = try await transport.data(for: request)
                guard (200..<300).contains(response.statusCode) else {
                    throw MusicSourceError.invalidResponse
                }
                return data
            } catch {
                lastError = error
            }
        }
        throw lastError ?? MusicSourceError.invalidResponse
    }

    private func get(path: String) async throws -> Data {
        guard let url = URL(string: path, relativeTo: configuration.baseURL) else {
            throw MusicSourceError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.setValue(configuration.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await transport.data(for: request)
        guard (200..<300).contains(response.statusCode) else { throw MusicSourceError.invalidResponse }
        return data
    }

    private func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private struct StreamResponse: Decodable {
        let data: [Item]
        struct Item: Decodable {
            let url: String?
            let level: String?
            let size: Int64?
            let md5: String?
        }
    }

    private struct LyricResponse: Decodable {
        let lrc: LRC?
        let tlyric: LRC?
        struct LRC: Decodable { let lyric: String }
    }
}

public typealias LiveNeteaseMusicSourceClient = NeteaseMusicSourceClient<URLSession>
