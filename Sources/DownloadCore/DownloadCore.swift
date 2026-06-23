import Foundation
import MusicDomain

public enum AudioQuality: String, Codable, CaseIterable, Sendable {
    case standard
    case high
    case lossless
    case hiRes

    public var fallbackOrder: [AudioQuality] {
        switch self {
        case .hiRes: [.hiRes, .lossless, .high, .standard]
        case .lossless: [.lossless, .high, .standard]
        case .high: [.high, .standard]
        case .standard: [.standard]
        }
    }
}

public enum DownloadState: String, Codable, Sendable {
    case queued
    case downloading
    case paused
    case verifying
    case completed
    case failed
    case damaged
}

public enum DownloadEvent: Sendable {
    case start(totalBytes: Int64)
    case progress(receivedBytes: Int64)
    case pause(resumeData: Data?)
    case finish
    case verified(relativePath: String)
    case fail(message: String)
    case checksumMismatch
}

public enum DownloadTransitionError: Error {
    case invalid(DownloadState, DownloadEvent)
}

public struct DownloadRecord: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var trackID: UUID
    public var requestedQuality: AudioQuality
    public var resolvedQuality: AudioQuality?
    public var state: DownloadState
    public var receivedBytes: Int64
    public var totalBytes: Int64?
    public var resumeData: Data?
    public var relativePath: String?
    public var expectedChecksum: String?
    public var errorMessage: String?

    public init(id: UUID = UUID(), trackID: UUID, requestedQuality: AudioQuality) {
        self.id = id
        self.trackID = trackID
        self.requestedQuality = requestedQuality
        self.state = .queued
        self.receivedBytes = 0
    }

    public mutating func apply(_ event: DownloadEvent) throws {
        switch (state, event) {
        case (.queued, .start(let total)), (.paused, .start(let total)), (.failed, .start(let total)):
            state = .downloading
            totalBytes = total
            errorMessage = nil
        case (.downloading, .progress(let received)):
            receivedBytes = max(receivedBytes, received)
        case (.downloading, .pause(let data)):
            state = .paused
            resumeData = data
        case (.downloading, .finish):
            state = .verifying
        case (.verifying, .verified(let path)):
            state = .completed
            relativePath = path
            resumeData = nil
        case (_, .fail(let message)):
            state = .failed
            errorMessage = message
        case (.verifying, .checksumMismatch):
            state = .damaged
            errorMessage = "checksumMismatch"
        default:
            throw DownloadTransitionError.invalid(state, event)
        }
    }
}
