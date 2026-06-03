import Foundation

enum DebugFailureOperation {
    case transcription
    case analysis
}

enum DebugFailureScenario: String, CaseIterable, Identifiable {
    case none
    case missingTranscriptKey
    case badTimestampOrder
    case invalidScoreType
    case scoreOutOfRange
    case retryableTimeout

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none:
            return "No Simulation"
        case .missingTranscriptKey:
            return "Missing Transcript Key"
        case .badTimestampOrder:
            return "Bad Timestamp Order"
        case .invalidScoreType:
            return "Invalid Score Type"
        case .scoreOutOfRange:
            return "Score Out of Range"
        case .retryableTimeout:
            return "Retryable Timeout"
        }
    }

    var detail: String {
        switch self {
        case .none:
            return "Normal behavior."
        case .missingTranscriptKey:
            return "Simulates malformed /v1/transcriptions payload missing `transcript`."
        case .badTimestampOrder:
            return "Simulates malformed /v1/transcriptions payload with endSec < startSec."
        case .invalidScoreType:
            return "Simulates malformed /v1/analysis payload with type mismatch at pace.score."
        case .scoreOutOfRange:
            return "Simulates /v1/analysis payload where overallScore is outside 0...10."
        case .retryableTimeout:
            return "Simulates transient network timeout (retryable)."
        }
    }

    var targetLabel: String {
        switch self {
        case .none:
            return "None"
        case .missingTranscriptKey, .badTimestampOrder:
            return "Transcription"
        case .invalidScoreType, .scoreOutOfRange:
            return "Analysis"
        case .retryableTimeout:
            return "Transcription + Analysis"
        }
    }

    static var selectableCases: [DebugFailureScenario] {
        allCases.filter { $0 != .none }
    }

    func applies(to operation: DebugFailureOperation) -> Bool {
        switch self {
        case .none:
            return false
        case .missingTranscriptKey, .badTimestampOrder:
            return operation == .transcription
        case .invalidScoreType, .scoreOutOfRange:
            return operation == .analysis
        case .retryableTimeout:
            return true
        }
    }

    func makeError() -> Error {
        switch self {
        case .none:
            return APIValidationError.response("No simulated failure selected.")
        case .missingTranscriptKey:
            return APIValidationError.response("Invalid /v1/transcriptions response: `transcript` is missing.")
        case .badTimestampOrder:
            return APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[0].endSec` must be >= startSec.")
        case .invalidScoreType:
            return APIClientError.decodingResponse("Invalid response JSON: type mismatch at `pace.score`.")
        case .scoreOutOfRange:
            return APIValidationError.response("Invalid /v1/analysis response: `overallScore` must be between 0 and 10.")
        case .retryableTimeout:
            return APIClientError.transport(URLError(.timedOut))
        }
    }
}

@MainActor
final class DebugScenarioStore: ObservableObject {
    @Published private(set) var activeScenario: DebugFailureScenario = .none
    @Published private(set) var lastTriggeredScenario: DebugFailureScenario?

    func activate(_ scenario: DebugFailureScenario) {
        activeScenario = scenario
    }

    func clear() {
        activeScenario = .none
    }

    func consumeIfMatches(operation: DebugFailureOperation) -> DebugFailureScenario? {
        guard activeScenario.applies(to: operation) else { return nil }
        let selected = activeScenario
        activeScenario = .none
        lastTriggeredScenario = selected
        return selected
    }
}

final class DebugTranscriptionService: TranscriptionServiceProtocol, ClipTranscriptionContextConfigurable, TranscriptionProgressReporting {
    private let base: TranscriptionServiceProtocol
    private let scenarioStore: DebugScenarioStore

    init(base: TranscriptionServiceProtocol, scenarioStore: DebugScenarioStore) {
        self.base = base
        self.scenarioStore = scenarioStore
    }

    func setTranscriptionContext(topicTitle: String, durationSec: TimeInterval) {
        (base as? TranscriptionContextConfigurable)?
            .setTranscriptionContext(topicTitle: topicTitle, durationSec: durationSec)
    }

    func setTranscriptionContext(
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) {
        if let configurable = base as? ClipTranscriptionContextConfigurable {
            configurable.setTranscriptionContext(
                topicTitle: topicTitle,
                durationSec: durationSec,
                source: source,
                clipLabel: clipLabel,
                clipContext: clipContext
            )
        } else {
            (base as? TranscriptionContextConfigurable)?
                .setTranscriptionContext(topicTitle: topicTitle, durationSec: durationSec)
        }
    }

    func setProgressHandler(_ handler: ((TranscriptionProgressEvent) -> Void)?) {
        (base as? TranscriptionProgressReporting)?.setProgressHandler(handler)
    }

    func transcribe(audioURL: URL) async throws -> TranscriptionResponse {
        if let scenario = await MainActor.run(body: { scenarioStore.consumeIfMatches(operation: .transcription) }) {
            throw scenario.makeError()
        }

        return try await base.transcribe(audioURL: audioURL)
    }
}

final class DebugAnalysisService: AnalysisServiceProtocol {
    private let base: AnalysisServiceProtocol
    private let scenarioStore: DebugScenarioStore

    init(base: AnalysisServiceProtocol, scenarioStore: DebugScenarioStore) {
        self.base = base
        self.scenarioStore = scenarioStore
    }

    func analyze(request: AnalysisRequest) async throws -> AnalysisResult {
        if let scenario = await MainActor.run(body: { scenarioStore.consumeIfMatches(operation: .analysis) }) {
            throw scenario.makeError()
        }

        return try await base.analyze(request: request)
    }
}

final class MockTranscriptionService: TranscriptionServiceProtocol, ClipTranscriptionContextConfigurable, TranscriptionProgressReporting {
    private var progressHandler: ((TranscriptionProgressEvent) -> Void)?

    func setTranscriptionContext(topicTitle: String, durationSec: TimeInterval) { }

    func setTranscriptionContext(
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) { }

    func setProgressHandler(_ handler: ((TranscriptionProgressEvent) -> Void)?) {
        progressHandler = handler
    }

    func transcribe(audioURL: URL) async throws -> TranscriptionResponse {
        progressHandler?(.requestStarted)
        let text = "I am practicing this topic and improving my confidence each day."
        return TranscriptionResponse(transcript: text, wordTimestamps: nil)
    }
}

final class MockAnalysisService: AnalysisServiceProtocol {
    func analyze(request: AnalysisRequest) async throws -> AnalysisResult {
        let words = request.transcript.split(separator: " ").count
        let minutes = max(request.durationSec / 60.0, 0.25)
        let wpm = Int(Double(words) / minutes)

        let filler: [String: Int] = ["um": max(0, words / 28), "uh": max(0, words / 40), "like": max(0, words / 50)]
        let fillerTotal = filler.values.reduce(0, +)

        let paceScore = wpm >= 130 && wpm <= 170 ? 8.8 : 7.2
        let fillerScore = fillerTotal < 5 ? 8.5 : 7.0
        let contentScore = 8.2
        let confidenceScore = 7.9
        let overall = [paceScore, fillerScore, contentScore, confidenceScore].reduce(0, +) / 4
        let subject = request.source == .uploadedClip
            ? (request.clipLabel?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? request.clipLabel! : "The speaker")
            : "You"
        let possessive = request.source == .uploadedClip ? "\(subject)'s" : "Your"
        let imperativeSubject = request.source == .uploadedClip ? "\(subject) should" : "You should"

        return AnalysisResult(
            pace: .init(score: paceScore, wpm: wpm, feedback: "Good pacing overall. Keep pauses intentional."),
            fillerWords: .init(score: fillerScore, feedback: "\(imperativeSubject) replace filler words with a short pause.", breakdown: filler),
            content: .init(score: contentScore, feedback: "\(possessive) message was clear and mostly well-structured."),
            confidence: .init(score: confidenceScore, feedback: "Solid delivery. Add slight vocal variety for emphasis."),
            overallScore: overall,
            encouragement: "Strong progress. One more practice today could lock the habit in."
        )
    }
}

final class MockDetailedInsightsService: DetailedInsightsServiceProtocol {
    private let mockTranscript = MockTranscriptionService()
    private let mockAnalysis = MockAnalysisService()

    func fetchDetailedInsights(audioURL: URL, topicTitle: String, durationSec: TimeInterval) async throws -> DetailedInsightsResponse {
        try await fetchDetailedInsights(
            audioURL: audioURL,
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: .liveRecording,
            clipLabel: nil,
            clipContext: nil
        )
    }

    func fetchDetailedInsights(
        audioURL: URL,
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) async throws -> DetailedInsightsResponse {
        let transcriptResponse = try await mockTranscript.transcribe(audioURL: audioURL)
        let analysis = try await mockAnalysis.analyze(
            request: AnalysisRequest(
                topicTitle: topicTitle,
                durationSec: durationSec,
                transcript: transcriptResponse.transcript,
                source: source,
                clipLabel: clipLabel,
                clipContext: clipContext
            )
        )
        let words = WordTimestamp.estimateFromTranscript(transcriptResponse.transcript, totalDuration: durationSec)
        return DetailedInsightsResponse(
            transcript: transcriptResponse.transcript,
            wordTimestamps: words,
            analysis: analysis
        )
    }
}
