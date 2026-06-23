import Foundation
import MusicDomain

public enum PlaybackMode: String, Codable, Sendable {
    case sequential
    case repeatOne
    case repeatAll
    case shuffle
}

public struct PlaybackQueue: Sendable {
    public var tracks: [Track]
    public var currentIndex: Int?

    public init(tracks: [Track] = [], currentIndex: Int? = nil) {
        self.tracks = tracks
        self.currentIndex = currentIndex
    }

    public var current: Track? {
        guard let currentIndex, tracks.indices.contains(currentIndex) else { return nil }
        return tracks[currentIndex]
    }

    @discardableResult
    public mutating func advance(mode: PlaybackMode, randomIndex: ((Range<Int>) -> Int)? = nil) -> Track? {
        guard !tracks.isEmpty else { return nil }
        let index = currentIndex ?? 0
        switch mode {
        case .repeatOne:
            currentIndex = min(index, tracks.count - 1)
        case .repeatAll:
            currentIndex = (index + 1) % tracks.count
        case .sequential:
            guard index + 1 < tracks.count else {
                currentIndex = nil
                return nil
            }
            currentIndex = index + 1
        case .shuffle:
            let chooser = randomIndex ?? { Int.random(in: $0) }
            if tracks.count == 1 {
                currentIndex = 0
            } else {
                var next = chooser(0..<tracks.count)
                if next == index {
                    next = (next + 1) % tracks.count
                }
                currentIndex = next
            }
        }
        return current
    }

    @discardableResult
    public mutating func advanceManually(
        mode: PlaybackMode,
        randomIndex: ((Range<Int>) -> Int)? = nil
    ) -> Track? {
        advance(
            mode: mode == .repeatOne ? .repeatAll : mode,
            randomIndex: randomIndex
        )
    }

    @discardableResult
    public mutating func previous() -> Track? {
        guard !tracks.isEmpty else { return nil }
        let index = currentIndex ?? 0
        currentIndex = max(index - 1, 0)
        return current
    }

    public mutating func move(fromOffsets: IndexSet, toOffset: Int) {
        let moving = fromOffsets.sorted().map { tracks[$0] }
        for index in fromOffsets.sorted(by: >) {
            tracks.remove(at: index)
        }
        let removedBeforeDestination = fromOffsets.filter { $0 < toOffset }.count
        tracks.insert(contentsOf: moving, at: max(0, toOffset - removedBeforeDestination))
        if let currentTrack = current {
            currentIndex = tracks.firstIndex(where: { $0.id == currentTrack.id })
        }
    }
}

public enum SleepTimer: Hashable, Sendable {
    case endOfTrack
    case deadline(Date)

    public static func minutes(_ value: Int, startedAt: Date = .now) -> SleepTimer {
        .deadline(startedAt.addingTimeInterval(TimeInterval(value * 60)))
    }

    public func shouldStop(now: Date, trackDidEnd: Bool) -> Bool {
        switch self {
        case .endOfTrack:
            trackDidEnd
        case .deadline(let date):
            now >= date
        }
    }
}

public struct LyricsLine: Identifiable, Hashable, Codable, Sendable {
    public var id: TimeInterval { time }
    public var time: TimeInterval
    public var text: String
    public var translation: String?

    public init(time: TimeInterval, text: String, translation: String? = nil) {
        self.time = time
        self.text = text
        self.translation = translation
    }
}

public struct LyricsDocument: Hashable, Codable, Sendable {
    public var lines: [LyricsLine]

    public init(lines: [LyricsLine]) {
        self.lines = lines.sorted { $0.time < $1.time }
    }

    public func activeLine(at time: TimeInterval) -> LyricsLine? {
        lines.last { $0.time <= time }
    }
}

public enum LyricsParser {
    public static func parse(original: String, translation: String? = nil) -> LyricsDocument {
        let translated = Dictionary(uniqueKeysWithValues: parseLines(translation ?? "").map { ($0.time, $0.text) })
        let lines = parseLines(original).map {
            LyricsLine(time: $0.time, text: $0.text, translation: translated[$0.time])
        }
        return LyricsDocument(lines: lines)
    }

    private static func parseLines(_ input: String) -> [(time: TimeInterval, text: String)] {
        input.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = String(rawLine)
            guard line.first == "[", let close = line.firstIndex(of: "]") else { return nil }
            let timestamp = String(line[line.index(after: line.startIndex)..<close])
            let components = timestamp.split(separator: ":", maxSplits: 1).compactMap { Double($0) }
            guard components.count == 2 else { return nil }
            let text = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            return (components[0] * 60 + components[1], text)
        }
    }
}
