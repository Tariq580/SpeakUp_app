import Foundation

enum TranscriptionProgressEvent {
    case requestStarted
}

struct TranscriptionResponse: Codable {
    let transcript: String
    let wordTimestamps: [WordTimestamp]?
}

protocol TranscriptionServiceProtocol {
    func transcribe(audioURL: URL) async throws -> TranscriptionResponse
}

protocol TranscriptionContextConfigurable {
    func setTranscriptionContext(topicTitle: String, durationSec: TimeInterval)
}

protocol ClipTranscriptionContextConfigurable: TranscriptionContextConfigurable {
    func setTranscriptionContext(
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    )
}

protocol TranscriptionProgressReporting {
    func setProgressHandler(_ handler: ((TranscriptionProgressEvent) -> Void)?)
}
