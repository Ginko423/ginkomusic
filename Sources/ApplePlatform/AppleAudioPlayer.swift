import AVFoundation
import Combine
import Foundation
import MediaPlayer
import MusicDomain

@MainActor
public final class AppleAudioPlayer: ObservableObject {
    @Published public private(set) var currentTrack: Track?
    @Published public private(set) var isPlaying = false
    @Published public private(set) var elapsedTime: TimeInterval = 0
    @Published public private(set) var duration: TimeInterval = 0

    public var onNext: (() -> Void)?
    public var onPrevious: (() -> Void)?
    public var onEnded: (() -> Void)?
    public var onPlaybackChanged: ((Bool) -> Void)?
    public var onTimeChanged: ((TimeInterval, TimeInterval) -> Void)?
    public var onError: ((Error) -> Void)?

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusCancellable: AnyCancellable?

    public init() {
        configureAudioSession()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                self.elapsedTime = time.seconds.isFinite ? time.seconds : 0
                self.duration = self.player.currentItem?.duration.seconds.isFinite == true
                    ? (self.player.currentItem?.duration.seconds ?? 0)
                    : (self.currentTrack?.duration ?? 0)
                self.onTimeChanged?(self.elapsedTime, self.duration)
                self.updateNowPlaying()
            }
        }
        configureRemoteCommands()
    }

    deinit {
        MainActor.assumeIsolated {
            if let timeObserver { player.removeTimeObserver(timeObserver) }
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        }
    }

    public func load(track: Track, url: URL, autoplay: Bool = true) {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        currentTrack = track
        elapsedTime = 0
        duration = track.duration
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        statusCancellable = item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] status in
                guard status == .failed, let self else { return }
                self.isPlaying = false
                self.onPlaybackChanged?(false)
                self.onError?(item?.error ?? URLError(.cannotDecodeContentData))
                self.updateNowPlaying()
            }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.onPlaybackChanged?(false)
                self?.onEnded?()
            }
        }
        updateNowPlaying()
        if autoplay { play() }
    }

    public func play() {
        player.play()
        isPlaying = true
        onPlaybackChanged?(true)
        updateNowPlaying()
    }

    public func pause() {
        player.pause()
        isPlaying = false
        onPlaybackChanged?(false)
        updateNowPlaying()
    }

    public func seek(to seconds: TimeInterval) {
        let value = min(max(seconds, 0), max(duration, seconds))
        player.seek(to: CMTime(seconds: value, preferredTimescale: 600))
        elapsedTime = value
        onTimeChanged?(elapsedTime, duration)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onNext?() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPrevious?() }
            return .success
        }
    }

    private func configureAudioSession() {
#if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            // Playback will still work in the foreground if audio-session activation fails.
        }
#endif
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.displayTitle,
            MPMediaItemPropertyArtist: track.displayArtist,
            MPMediaItemPropertyPlaybackDuration: track.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsedTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1 : 0
        ]
    }
}
