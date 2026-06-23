import MusicDomain
import PlayerCore
import SwiftUI

public struct ArtworkView: View {
    private let url: URL?
    private let size: CGFloat

    public init(url: URL?, size: CGFloat) {
        self.url = url
        self.size = size
    }

    public var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    Color.secondary.opacity(0.12)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.3, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.08, style: .continuous))
    }
}

public struct TrackRow: View {
    private let track: Track
    private let action: () -> Void

    public init(track: Track, action: @escaping () -> Void = {}) {
        self.track = track
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ArtworkView(url: track.artworkURL, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.displayTitle).fontWeight(.medium).lineLimit(1)
                    Text(track.displayArtist.isEmpty ? "未知歌手" : track.displayArtist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if track.isAvailableOffline {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("已下载")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

public struct MiniPlayerView: View {
    public let track: Track?
    public let isPlaying: Bool
    public let elapsedTime: TimeInterval
    public let duration: TimeInterval
    public let togglePlayback: () -> Void

    public init(
        track: Track?,
        isPlaying: Bool,
        elapsedTime: TimeInterval = 0,
        duration: TimeInterval = 0,
        togglePlayback: @escaping () -> Void
    ) {
        self.track = track
        self.isPlaying = isPlaying
        self.elapsedTime = elapsedTime
        self.duration = duration
        self.togglePlayback = togglePlayback
    }

    public var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 12) {
                ArtworkView(url: track?.artworkURL, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track?.displayTitle ?? "未在播放").fontWeight(.semibold).lineLimit(1)
                    Text(track?.displayArtist ?? "选择一首歌曲")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: togglePlayback) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(track == nil)
            }
            if track != nil {
                ProgressView(value: min(max(elapsedTime, 0), max(duration, 1)), total: max(duration, 1))
                    .progressViewStyle(.linear)
                    .accessibilityLabel("播放进度")
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

public struct LyricsView: View {
    public let document: LyricsDocument
    public let playbackTime: TimeInterval
    public let seek: (TimeInterval) -> Void

    public init(document: LyricsDocument, playbackTime: TimeInterval, seek: @escaping (TimeInterval) -> Void) {
        self.document = document
        self.playbackTime = playbackTime
        self.seek = seek
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(document.lines) { line in
                    Button {
                        seek(line.time)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(line.text)
                            if let translation = line.translation {
                                Text(translation).font(.callout)
                            }
                        }
                        .font(line == document.activeLine(at: playbackTime) ? .title3.bold() : .body)
                        .foregroundStyle(line == document.activeLine(at: playbackTime) ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }
}
