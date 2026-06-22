# GinkoMusic V1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a testable shared Swift music-player core plus native iPhone and macOS SwiftUI shells for the confirmed personal music application.

**Architecture:** A Swift Package owns dependency-free domain and service modules. Platform applications consume those modules and provide SwiftData, AVFoundation, Keychain, App Intents, and SwiftUI adapters. Third-party music-source behavior is hidden behind `MusicSourceClient`.

**Tech Stack:** Swift 6, Swift Package Manager, SwiftUI, SwiftData, AVFoundation, MediaPlayer, CryptoKit/CommonCrypto-compatible primitives, XCTest/Swift Testing.

---

## File map

- `Package.swift`: shared package products and test targets.
- `Sources/MusicDomain/*`: stable value types and errors.
- `Sources/MusicSource/*`: source protocol, EAPI crypto/request construction, response decoding.
- `Sources/LibraryCore/*`: repository protocol and in-memory implementation used by tests/previews.
- `Sources/PlayerCore/*`: queue state machine, modes, history accounting, timer.
- `Sources/DownloadCore/*`: task state machine, quality fallback, checksums and file records.
- `Sources/ImportCore/*`: supported formats, duplicate matching and import plans.
- `Sources/BackupCore/*`: versioned archive manifest and merge planner.
- `Sources/GinkoMusicUI/*`: shared screen models and reusable SwiftUI views.
- `Apps/GinkoMusiciOS/*`: iPhone lifecycle, tab shell and platform adapters.
- `Apps/GinkoMusicMac/*`: Mac lifecycle, split-view shell, commands and platform adapters.
- `Tests/*`: one target per shared module.

### Task 1: Package and domain foundation

- [ ] Write failing tests for source identifiers, user metadata overrides and local availability.
- [ ] Run `swift test` and confirm missing domain types cause failure.
- [ ] Add `Package.swift` and focused `MusicDomain` model files.
- [ ] Run `swift test` and confirm domain tests pass.

### Task 2: Library behavior

- [ ] Write failing tests for independent favorite/download state, ordered playlists and history.
- [ ] Implement `MusicLibraryRepository` and actor-backed in-memory repository.
- [ ] Verify duplicate playlist insertion, removal and history ordering.

### Task 3: Player state machine

- [ ] Write failing queue tests for sequential, repeat-one and deterministic shuffle behavior.
- [ ] Implement queue mutation, next/previous selection and sleep timer state.
- [ ] Add playback completion accounting and verify history thresholds.

### Task 4: Lyrics

- [ ] Write failing tests for LRC timestamps, translation pairing and active-line lookup.
- [ ] Implement resilient LRC parsing with malformed-line tolerance.
- [ ] Verify clicking a lyric exposes the expected seek time.

### Task 5: Download lifecycle

- [ ] Write failing tests for legal state transitions, resume offsets and quality fallback.
- [ ] Implement `DownloadRecord`, reducer-style transitions and checksum verification.
- [ ] Verify deleting a file leaves favorite/library membership unchanged.

### Task 6: Import planning

- [ ] Write failing tests for supported extensions and duplicate identity matching.
- [ ] Implement import candidate, metadata and conflict decisions.
- [ ] Verify imported files can use copied or referenced storage policy.

### Task 7: Backup and restore

- [ ] Write failing round-trip tests for versioned JSON manifests.
- [ ] Implement export options, merge/replace planning and conflict resolution.
- [ ] Verify audio exclusion is the default and secrets are never represented.

### Task 8: Music source and EAPI

- [ ] Add known MD5/AES request-vector tests before production crypto code.
- [ ] Implement EAPI request framing and centralized client configuration.
- [ ] Add fixture decoding tests for search, detail, URL and lyric payloads.
- [ ] Implement `NeteaseMusicSourceClient` with injectable transport and one URL refresh retry.

### Task 9: Shared presentation models

- [ ] Write tests for home sections, library filters and search grouping.
- [ ] Implement observable view models independent of platform navigation.
- [ ] Add shared artwork, track row, empty state, mini-player and now-playing views.

### Task 10: iPhone shell

- [ ] Create the iOS 17 app lifecycle and dependency container.
- [ ] Implement Home/Search/Library tabs, mini player and full-screen player.
- [ ] Add background audio session, lock-screen metadata, route picker and App Intents adapters.

### Task 11: macOS shell

- [ ] Create the macOS 14 app lifecycle and dependency container.
- [ ] Implement sidebar, content/detail columns, queue/lyrics inspector and bottom player.
- [ ] Add menu commands, media keys and `⌘K` search.

### Task 12: Persistent Apple adapters

- [ ] Add SwiftData entities and repository conformance.
- [ ] Add Keychain credential store and secure logging redaction.
- [ ] Add URLSession background downloader, bookmark-backed import access and AVFoundation engine.

### Task 13: Verification

- [ ] Run the complete shared test suite.
- [ ] Build every Swift package product in release mode.
- [ ] In a full Xcode environment, build the iOS 17 simulator and macOS 14 schemes.
- [ ] Run UI smoke tests and audit the requirement checklist against the design specification.
