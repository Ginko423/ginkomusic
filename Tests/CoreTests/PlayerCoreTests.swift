import Foundation
import MusicDomain
import PlayerCore

let playerCoreTests: [TestCase] = [
    TestCase(name: "queue advances and repeat one stays") {
        let a = Track(source: .local(fingerprint: "a"), title: "A")
        let b = Track(source: .local(fingerprint: "b"), title: "B")
        var queue = PlaybackQueue(tracks: [a, b], currentIndex: 0)
        try expect(queue.advance(mode: .sequential)?.id == b.id, "sequential should advance")
        queue.currentIndex = 0
        try expect(queue.advance(mode: .repeatOne)?.id == a.id, "repeat one should stay")
    },
    TestCase(name: "repeat all wraps at the end") {
        let a = Track(source: .local(fingerprint: "a"), title: "A")
        let b = Track(source: .local(fingerprint: "b"), title: "B")
        var queue = PlaybackQueue(tracks: [a, b], currentIndex: 1)
        try expect(queue.advance(mode: .repeatAll)?.id == a.id, "repeat all should wrap")
    },
    TestCase(name: "manual next advances even while repeat one is enabled") {
        let a = Track(source: .local(fingerprint: "a"), title: "A")
        let b = Track(source: .local(fingerprint: "b"), title: "B")
        var queue = PlaybackQueue(tracks: [a, b], currentIndex: 0)
        try expect(queue.advanceManually(mode: .repeatOne)?.id == b.id, "manual next should not replay the same track")
    },
    TestCase(name: "sleep timer supports end of track and countdown") {
        let endOfTrack = SleepTimer.endOfTrack
        let countdown = SleepTimer.minutes(30, startedAt: Date(timeIntervalSince1970: 100))
        try expect(endOfTrack.shouldStop(now: .distantFuture, trackDidEnd: true), "end-of-track timer should stop")
        try expect(countdown.shouldStop(now: Date(timeIntervalSince1970: 1900), trackDidEnd: false), "countdown should expire")
    },
    TestCase(name: "LRC parser pairs translation and finds active line") {
        let original = "[00:01.00]First\n[00:03.50]Second"
        let translated = "[00:01.00]一\n[00:03.50]二"
        let document = LyricsParser.parse(original: original, translation: translated)
        try expect(document.lines.count == 2, "two timed lines expected")
        try expect(document.lines[1].translation == "二", "translation should pair by timestamp")
        try expect(document.activeLine(at: 3.7)?.text == "Second", "active line should match playback time")
    }
]
