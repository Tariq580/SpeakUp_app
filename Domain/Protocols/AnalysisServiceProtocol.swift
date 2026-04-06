import Foundation

struct AnalysisRequest: Codable {
    let topicTitle: String
    let durationSec: Double
    let transcript: String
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
