import Foundation

struct AnalysisRequest: Codable {
    let topicTitle: String
    let durationSec: Double
    let transcript: String
    let source: PracticeSession.Source
    let clipLabel: String?
    let clipContext: String?

    init(
        topicTitle: String,
        durationSec: Double,
        transcript: String,
        source: PracticeSession.Source = .liveRecording,
        clipLabel: String? = nil,
        clipContext: String? = nil
    ) {
        self.topicTitle = topicTitle
        self.durationSec = durationSec
        self.transcript = transcript
        self.source = source
        self.clipLabel = clipLabel
        self.clipContext = clipContext
    }
}

struct DetailedInsightsResponse: Codable {
    let transcript: String
    let wordTimestamps: [WordTimestamp]
    let analysis: AnalysisResult?
}

protocol AnalysisServiceProtocol {
    func analyze(request: AnalysisRequest) async throws -> AnalysisResult
}

protocol DetailedInsightsServiceProtocol {
    func fetchDetailedInsights(audioURL: URL, topicTitle: String, durationSec: TimeInterval) async throws -> DetailedInsightsResponse
}

extension DetailedInsightsServiceProtocol {
    func fetchDetailedInsights(
        audioURL: URL,
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) async throws -> DetailedInsightsResponse {
        try await fetchDetailedInsights(audioURL: audioURL, topicTitle: topicTitle, durationSec: durationSec)
    }
}
