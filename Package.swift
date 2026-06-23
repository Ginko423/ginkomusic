// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GinkoMusic",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "MusicDomain", targets: ["MusicDomain"]),
        .library(name: "LibraryCore", targets: ["LibraryCore"]),
        .library(name: "PlayerCore", targets: ["PlayerCore"]),
        .library(name: "DownloadCore", targets: ["DownloadCore"]),
        .library(name: "ImportCore", targets: ["ImportCore"]),
        .library(name: "BackupCore", targets: ["BackupCore"]),
        .library(name: "MusicSource", targets: ["MusicSource"]),
        .library(name: "GinkoMusicUI", targets: ["GinkoMusicUI"]),
        .library(name: "ApplePlatform", targets: ["ApplePlatform"]),
        .executable(name: "CoreTests", targets: ["CoreTests"])
    ],
    targets: [
        .target(name: "MusicDomain"),
        .target(name: "LibraryCore", dependencies: ["MusicDomain"]),
        .target(name: "PlayerCore", dependencies: ["MusicDomain", "LibraryCore"]),
        .target(name: "DownloadCore", dependencies: ["MusicDomain"]),
        .target(name: "ImportCore", dependencies: ["MusicDomain"]),
        .target(name: "BackupCore", dependencies: ["MusicDomain"]),
        .target(name: "MusicSource", dependencies: ["MusicDomain"]),
        .target(
            name: "GinkoMusicUI",
            dependencies: ["MusicDomain", "LibraryCore", "PlayerCore", "DownloadCore"]
        ),
        .target(
            name: "ApplePlatform",
            dependencies: ["MusicDomain", "LibraryCore", "PlayerCore", "DownloadCore", "ImportCore", "BackupCore"]
        ),
        .executableTarget(
            name: "CoreTests",
            dependencies: [
                "MusicDomain", "LibraryCore", "PlayerCore", "DownloadCore",
                "ImportCore", "BackupCore", "MusicSource", "GinkoMusicUI", "ApplePlatform"
            ],
            path: "Tests/CoreTests"
        )
    ]
)
