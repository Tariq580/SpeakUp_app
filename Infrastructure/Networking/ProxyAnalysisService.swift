import Foundation

enum BackendError: LocalizedError {
    case languageNotSupported(message: String)

    var errorDescription: String? {
        switch self {
        case let .languageNotSupported(message):
            return message
        }
    }
}

final class ProxyAnalysisService: AnalysisServiceProtocol {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func analyze(request: AnalysisRequest) async throws -> AnalysisResult {
        try validateAnalysisRequest(request)

        var urlRequest = URLRequest(url: client.baseURL.appendingPathComponent("v1/analysis"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let payload: AnalysisPayload = try await client.perform(urlRequest)
        return try payload.toDomain()
    }

    private func validateAnalysisRequest(_ request: AnalysisRequest) throws {
        guard !request.topicTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIValidationError.request("Invalid analysis request: `topicTitle` is empty.")
        }

        guard request.durationSec.isFinite, request.durationSec > 0 else {
            throw APIValidationError.request("Invalid analysis request: `durationSec` must be a positive number.")
        }

        guard !request.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIValidationError.request("Invalid analysis request: `transcript` is empty.")
        }
    }
}

private struct AnalysisPayload: Decodable {
    let pace: PacePayload?
    let fillerWords: FillerWordsPayload?
    let content: ContentPayload?
    let confidence: ConfidencePayload?
    let vocabularyEnhancements: [VocabularyEnhancementPayload]?
    let sentenceImprovements: [SentenceImprovementPayload]?
    let improvedVersion: ImprovedSpeechPayload?
    let overallScore: Double?
    let encouragement: String?

    func toDomain() throws -> AnalysisResult {
        guard let pace else {
            throw APIValidationError.response("Invalid /v1/analysis response: `pace` is missing.")
        }
        guard let fillerWords else {
            throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords` is missing.")
        }
        guard let content else {
            throw APIValidationError.response("Invalid /v1/analysis response: `content` is missing.")
        }
        guard let confidence else {
            throw APIValidationError.response("Invalid /v1/analysis response: `confidence` is missing.")
        }
        guard let overallScore else {
            throw APIValidationError.response("Invalid /v1/analysis response: `overallScore` is missing.")
        }
        guard let encouragement else {
            throw APIValidationError.response("Invalid /v1/analysis response: `encouragement` is missing.")
        }

        return AnalysisResult(
            pace: try pace.toDomain(),
            fillerWords: try fillerWords.toDomain(),
            content: try content.toDomain(),
            confidence: try confidence.toDomain(),
            vocabularyEnhancements: try (vocabularyEnhancements ?? []).map { try $0.toDomain() },
            sentenceImprovements: try (sentenceImprovements ?? []).map { try $0.toDomain() },
            improvedVersion: try improvedVersion?.toDomain() ?? ImprovedSpeech(),
            overallScore: try Self.validateScore(overallScore, field: "overallScore"),
            encouragement: try Self.validateText(encouragement, field: "encouragement")
        )
    }

    static func validateScore(_ score: Double, field: String) throws -> Double {
        guard score.isFinite else {
            throw APIValidationError.response("Invalid /v1/analysis response: `\(field)` must be a finite number.")
        }

        if (0...10).contains(score) {
            return score
        }

        if (10...100).contains(score) {
            return score / 10
        }

        throw APIValidationError.response("Invalid /v1/analysis response: `\(field)` must be between 0 and 10 (or 0 and 100).")
    }

    static func validateText(_ text: String, field: String) throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIValidationError.response("Invalid /v1/analysis response: `\(field)` is empty.")
        }
        return trimmed
    }
}

private struct PacePayload: Decodable {
    let score: Double?
    let feedback: String?
    let wpm: Int?

    func toDomain() throws -> AnalysisResult.Pace {
        guard let score else {
            throw APIValidationError.response("Invalid /v1/analysis response: `pace.score` is missing.")
        }
        guard let feedback else {
            throw APIValidationError.response("Invalid /v1/analysis response: `pace.feedback` is missing.")
        }
        guard let wpm else {
            throw APIValidationError.response("Invalid /v1/analysis response: `pace.wpm` is missing.")
        }
        guard wpm >= 0 else {
            throw APIValidationError.response("Invalid /v1/analysis response: `pace.wpm` must be >= 0.")
        }

        return AnalysisResult.Pace(
            score: try AnalysisPayload.validateScore(score, field: "pace.score"),
            wpm: wpm,
            feedback: try AnalysisPayload.validateText(feedback, field: "pace.feedback")
        )
    }
}

private struct FillerWordsPayload: Decodable {
    let score: Double?
    let feedback: String?
    let breakdown: [String: Int]?

    private enum CodingKeys: String, CodingKey {
        case score
        case feedback
        case breakdown
        case count
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        score = try container.decodeIfPresent(Double.self, forKey: .score)
        feedback = try container.decodeIfPresent(String.self, forKey: .feedback)

        if let directBreakdown = try? container.decodeIfPresent([String: Int].self, forKey: .breakdown) {
            breakdown = directBreakdown
            return
        }

        if let countAlias = try? container.decodeIfPresent([String: Int].self, forKey: .count) {
            breakdown = countAlias
            return
        }

        if let decimalBreakdown = try? container.decodeIfPresent([String: Double].self, forKey: .breakdown) {
            breakdown = decimalBreakdown.reduce(into: [:]) { partial, item in
                partial[item.key] = max(0, Int(item.value.rounded()))
            }
            return
        }

        if let decimalCountAlias = try? container.decodeIfPresent([String: Double].self, forKey: .count) {
            breakdown = decimalCountAlias.reduce(into: [:]) { partial, item in
                partial[item.key] = max(0, Int(item.value.rounded()))
            }
            return
        }

        breakdown = nil
    }

    func toDomain() throws -> AnalysisResult.FillerWords {
        guard let score else {
            throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords.score` is missing.")
        }
        guard let feedback else {
            throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords.feedback` is missing.")
        }
        guard let breakdown else {
            throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords.breakdown` (or `fillerWords.count`) is missing.")
        }

        for (word, count) in breakdown {
            if word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords.breakdown` contains an empty key.")
            }
            if count < 0 {
                throw APIValidationError.response("Invalid /v1/analysis response: `fillerWords.breakdown[\(word)]` must be >= 0.")
            }
        }

        return AnalysisResult.FillerWords(
            score: try AnalysisPayload.validateScore(score, field: "fillerWords.score"),
            feedback: try AnalysisPayload.validateText(feedback, field: "fillerWords.feedback"),
            breakdown: breakdown
        )
    }
}

private struct ContentPayload: Decodable {
    let score: Double?
    let feedback: String?

    func toDomain() throws -> AnalysisResult.Content {
        guard let score else {
            throw APIValidationError.response("Invalid /v1/analysis response: `content.score` is missing.")
        }
        guard let feedback else {
            throw APIValidationError.response("Invalid /v1/analysis response: `content.feedback` is missing.")
        }

        return AnalysisResult.Content(
            score: try AnalysisPayload.validateScore(score, field: "content.score"),
            feedback: try AnalysisPayload.validateText(feedback, field: "content.feedback")
        )
    }
}

private struct ConfidencePayload: Decodable {
    let score: Double?
    let feedback: String?

    func toDomain() throws -> AnalysisResult.Confidence {
        guard let score else {
            throw APIValidationError.response("Invalid /v1/analysis response: `confidence.score` is missing.")
        }
        guard let feedback else {
            throw APIValidationError.response("Invalid /v1/analysis response: `confidence.feedback` is missing.")
        }

        return AnalysisResult.Confidence(
            score: try AnalysisPayload.validateScore(score, field: "confidence.score"),
            feedback: try AnalysisPayload.validateText(feedback, field: "confidence.feedback")
        )
    }
}

private struct VocabularyEnhancementPayload: Decodable {
    let original: String?
    let alternatives: [String]?
    let reason: String?
    let context: String?

    func toDomain() throws -> VocabularyEnhancement {
        let safeOriginal = (original ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeAlternatives = (alternatives ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let safeReason = (reason ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeContext = (context ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return VocabularyEnhancement(
            original: safeOriginal.isEmpty ? "Word choice" : safeOriginal,
            alternatives: safeAlternatives,
            reason: safeReason,
            context: safeContext
        )
    }
}

private struct SentenceImprovementPayload: Decodable {
    let original: String?
    let improved: String?
    let explanation: String?

    func toDomain() throws -> SentenceImprovement {
        let safeOriginal = (original ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeImproved = (improved ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeExplanation = (explanation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return SentenceImprovement(
            original: safeOriginal,
            improved: safeImproved,
            explanation: safeExplanation
        )
    }
}

private struct ImprovedSpeechPayload: Decodable {
    let text: String?
    let improvements: String?

    func toDomain() throws -> ImprovedSpeech {
        let safeText = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeImprovements = (improvements ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ImprovedSpeech(text: safeText, improvements: safeImprovements)
    }
}

private actor AnalyzePracticeCache {
    private var byTranscript: [String: AnalysisResult] = [:]

    func store(transcript: String, source: PracticeSession.Source, clipLabel: String?, clipContext: String?, analysis: AnalysisResult) {
        byTranscript[normalize(transcript, source: source, clipLabel: clipLabel, clipContext: clipContext)] = analysis
    }

    func lookup(transcript: String, source: PracticeSession.Source, clipLabel: String?, clipContext: String?) -> AnalysisResult? {
        byTranscript[normalize(transcript, source: source, clipLabel: clipLabel, clipContext: clipContext)]
    }

    private func normalize(_ transcript: String, source: PracticeSession.Source, clipLabel: String?, clipContext: String?) -> String {
        [
            transcript.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            source.rawValue,
            clipLabel?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "",
            clipContext?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        ].joined(separator: "|")
    }
}

private struct AnalyzePracticeErrorPayload: Decodable {
    let error: String?
    let message: String?
}

private struct AnalyzePracticePayload: Decodable {
    let transcript: String
    let wordTimestamps: [AnalyzePracticeWordTimestampPayload]?
    let analysis: AnalysisPayload?
    let pace: PacePayload?
    let fillerWords: FillerWordsPayload?
    let content: ContentPayload?
    let confidence: ConfidencePayload?
    let vocabularyEnhancements: [VocabularyEnhancementPayload]?
    let sentenceImprovements: [SentenceImprovementPayload]?
    let improvedVersion: ImprovedSpeechPayload?
    let overallScore: Double?
    let encouragement: String?

    private enum CodingKeys: String, CodingKey {
        case transcript
        case wordTimestamps
        case words
        case analysis
        case pace
        case fillerWords
        case content
        case confidence
        case vocabularyEnhancements
        case sentenceImprovements
        case improvedVersion
        case overallScore
        case encouragement
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        transcript = try container.decode(String.self, forKey: .transcript)
        wordTimestamps = try container.decodeIfPresent([AnalyzePracticeWordTimestampPayload].self, forKey: .wordTimestamps)
            ?? container.decodeIfPresent([AnalyzePracticeWordTimestampPayload].self, forKey: .words)
        analysis = try container.decodeIfPresent(AnalysisPayload.self, forKey: .analysis)
        pace = try container.decodeIfPresent(PacePayload.self, forKey: .pace)
        fillerWords = try container.decodeIfPresent(FillerWordsPayload.self, forKey: .fillerWords)
        content = try container.decodeIfPresent(ContentPayload.self, forKey: .content)
        confidence = try container.decodeIfPresent(ConfidencePayload.self, forKey: .confidence)
        vocabularyEnhancements = try container.decodeIfPresent([VocabularyEnhancementPayload].self, forKey: .vocabularyEnhancements)
        sentenceImprovements = try container.decodeIfPresent([SentenceImprovementPayload].self, forKey: .sentenceImprovements)
        improvedVersion = try container.decodeIfPresent(ImprovedSpeechPayload.self, forKey: .improvedVersion)
        overallScore = try container.decodeIfPresent(Double.self, forKey: .overallScore)
        encouragement = try container.decodeIfPresent(String.self, forKey: .encouragement)
    }

    func resolvedAnalysisPayload() -> AnalysisPayload? {
        if let analysis {
            return analysis
        }

        return AnalysisPayload(
            pace: pace,
            fillerWords: fillerWords,
            content: content,
            confidence: confidence,
            vocabularyEnhancements: vocabularyEnhancements,
            sentenceImprovements: sentenceImprovements,
            improvedVersion: improvedVersion,
            overallScore: overallScore,
            encouragement: encouragement
        )
    }
}

private struct AnalyzePracticeWordTimestampPayload: Decodable {
    let word: String?
    let startSec: Double?
    let endSec: Double?

    private enum CodingKeys: String, CodingKey {
        case word
        case startSec
        case endSec
        case start
        case end
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        word = try container.decodeIfPresent(String.self, forKey: .word)
        startSec = try container.decodeIfPresent(Double.self, forKey: .startSec)
            ?? container.decodeIfPresent(Double.self, forKey: .start)
        endSec = try container.decodeIfPresent(Double.self, forKey: .endSec)
            ?? container.decodeIfPresent(Double.self, forKey: .end)
    }

    func toDomain(index: Int) throws -> WordTimestamp {
        guard let word else {
            throw APIValidationError.response("Invalid analyzePractice response: wordTimestamps word is missing.")
        }
        guard let startSec else {
            throw APIValidationError.response("Invalid analyzePractice response: wordTimestamps startSec is missing.")
        }
        guard let endSec else {
            throw APIValidationError.response("Invalid analyzePractice response: wordTimestamps endSec is missing.")
        }
        guard startSec >= 0, endSec >= startSec else {
            throw APIValidationError.response("Invalid analyzePractice response: timestamps are invalid at index \(index).")
        }

        return WordTimestamp(word: word, start: startSec, end: endSec)
    }
}

final class DirectAnalyzePracticeService: TranscriptionServiceProtocol, AnalysisServiceProtocol, DetailedInsightsServiceProtocol, ClipTranscriptionContextConfigurable, TranscriptionProgressReporting {
    private let endpointURL: URL
    private let detailedEndpointURL: URL?
    private let session: URLSession
    private let cache = AnalyzePracticeCache()
    private let fallbackAnalysis = MockAnalysisService()
    private let contextLock = NSLock()
    private let progressLock = NSLock()
    private var pendingContext: (
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    )?
    private var progressHandler: ((TranscriptionProgressEvent) -> Void)?

    init(endpointURL: URL, detailedEndpointURL: URL? = nil, session: URLSession = .shared) {
        self.endpointURL = endpointURL
        self.detailedEndpointURL = detailedEndpointURL
        self.session = session
    }

    func setTranscriptionContext(topicTitle: String, durationSec: TimeInterval) {
        setTranscriptionContext(
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: .liveRecording,
            clipLabel: nil,
            clipContext: nil
        )
    }

    func setTranscriptionContext(
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) {
        let trimmedTopic = topicTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTopic = trimmedTopic.isEmpty ? "General Practice" : trimmedTopic
        let safeDuration = durationSec.isFinite ? max(durationSec, 1) : 60

        contextLock.lock()
        pendingContext = (
            topicTitle: safeTopic,
            durationSec: safeDuration,
            source: source,
            clipLabel: clipLabel?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            clipContext: clipContext?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
        contextLock.unlock()
    }

    func setProgressHandler(_ handler: ((TranscriptionProgressEvent) -> Void)?) {
        progressLock.lock()
        progressHandler = handler
        progressLock.unlock()
    }

    func transcribe(audioURL: URL) async throws -> TranscriptionResponse {
        try validateAudioFile(audioURL)

        let context = consumeTranscriptionContext()
        let topicTitle = context?.topicTitle ?? "General Practice"
        let durationSec = context?.durationSec ?? 60
        let source = context?.source ?? .liveRecording
        let payload = try await requestAnalyzePracticePayload(
            audioURL: audioURL,
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: source,
            clipLabel: context?.clipLabel,
            clipContext: context?.clipContext,
            endpointURL: endpointURL,
            timeoutInterval: 120,
            reportUploadCompletion: true
        )

        let transcript = try validateTranscript(payload.transcript)
        await cacheAnalysisIfPresent(
            payload,
            transcript: transcript,
            source: source,
            clipLabel: context?.clipLabel,
            clipContext: context?.clipContext
        )
        let timestamps = try decodeWordTimestamps(from: payload)

        return TranscriptionResponse(transcript: transcript, wordTimestamps: timestamps)
    }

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
        try validateAudioFile(audioURL)

        let payload = try await requestAnalyzePracticePayload(
            audioURL: audioURL,
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: source,
            clipLabel: clipLabel,
            clipContext: clipContext,
            endpointURL: detailedEndpointURL ?? endpointURL,
            timeoutInterval: 180,
            reportUploadCompletion: false
        )

        let transcript = try validateTranscript(payload.transcript)
        await cacheAnalysisIfPresent(
            payload,
            transcript: transcript,
            source: source,
            clipLabel: clipLabel,
            clipContext: clipContext
        )
        guard let timestamps = try decodeWordTimestamps(from: payload), !timestamps.isEmpty else {
            throw APIValidationError.response("Invalid detailed insights response: word timestamps are missing.")
        }
        let detailedAnalysis: AnalysisResult?
        do {
            detailedAnalysis = try analysis(from: payload)
        } catch {
            print("Detailed insights analysis parsing failed: \(error)")
            detailedAnalysis = nil
        }

        return DetailedInsightsResponse(
            transcript: transcript,
            wordTimestamps: timestamps,
            analysis: detailedAnalysis
        )
    }

    func analyze(request: AnalysisRequest) async throws -> AnalysisResult {
        let transcript = try validateTranscript(request.transcript)

        guard !request.topicTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIValidationError.request("Invalid analysis request: topicTitle is empty.")
        }

        guard request.durationSec.isFinite, request.durationSec > 0 else {
            throw APIValidationError.request("Invalid analysis request: durationSec must be a positive number.")
        }

        if let cached = await cache.lookup(
            transcript: transcript,
            source: request.source,
            clipLabel: request.clipLabel,
            clipContext: request.clipContext
        ) {
            return cached
        }

        return try await fallbackAnalysis.analyze(request: request)
    }

    private func requestAnalyzePracticePayload(
        audioURL: URL,
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?,
        endpointURL: URL,
        timeoutInterval: TimeInterval,
        reportUploadCompletion: Bool
    ) async throws -> AnalyzePracticePayload {
        let topic = topicTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General Practice" : topicTitle
        let duration = String(Int(max(durationSec, 1).rounded()))
        let boundary = UUID().uuidString
        let audioData = try Data(contentsOf: audioURL)

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutInterval
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n".data(using: .utf8)!)

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"topic\"\r\n\r\n".data(using: .utf8)!)
        body.append(topic.data(using: .utf8)!)
        body.append("\r\n".data(using: .utf8)!)

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"duration\"\r\n\r\n".data(using: .utf8)!)
        body.append(duration.data(using: .utf8)!)
        body.append("\r\n".data(using: .utf8)!)

        appendFormField(name: "source", value: source.rawValue, to: &body, boundary: boundary)
        if let clipLabel = clipLabel?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            appendFormField(name: "clipLabel", value: clipLabel, to: &body, boundary: boundary)
        }
        if let clipContext = clipContext?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            appendFormField(name: "clipContext", value: clipContext, to: &body, boundary: boundary)
        }

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.setValue(String(body.count), forHTTPHeaderField: "Content-Length")

        if reportUploadCompletion {
            emitProgress(.requestStarted)
        }

        let (data, response) = try await session.upload(for: request, from: body)
        guard let http = response as? HTTPURLResponse else {
            throw APIClientError.invalidResponse
        }

        if let backendError = backendError(from: data) {
            throw backendError
        }

        guard (200..<300).contains(http.statusCode) else {
            if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data) {
                throw APIClientError.server(envelope, statusCode: http.statusCode)
            }

            let message = String(data: data, encoding: .utf8) ?? "Unexpected server response."
            throw APIClientError.decodingResponse(message)
        }

        do {
            return try JSONDecoder().decode(AnalyzePracticePayload.self, from: data)
        } catch {
            let bodyPreview = String(data: data, encoding: .utf8) ?? "<non-utf8 response>"
            print("Failed to decode analyzePractice payload from \(endpointURL): \(error). Body: \(bodyPreview)")
            throw error
        }
    }

    private func analysis(from payload: AnalyzePracticePayload) throws -> AnalysisResult? {
        guard let analysisPayload = payload.resolvedAnalysisPayload() else {
            return nil
        }
        return try analysisPayload.toDomain()
    }

    private func cacheAnalysisIfPresent(
        _ payload: AnalyzePracticePayload,
        transcript: String,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) async {
        guard let analysisPayload = payload.resolvedAnalysisPayload() else {
            return
        }

        do {
            let analysis = try analysisPayload.toDomain()
            await cache.store(
                transcript: transcript,
                source: source,
                clipLabel: clipLabel,
                clipContext: clipContext,
                analysis: analysis
            )
        } catch {
            // Keep transcription successful even if analysis payload is partially malformed.
        }
    }

    private func decodeWordTimestamps(from payload: AnalyzePracticePayload) throws -> [WordTimestamp]? {
        guard let rawWordTimestamps = payload.wordTimestamps else {
            return nil
        }

        return try rawWordTimestamps.enumerated().map { index, payload in
            try payload.toDomain(index: index)
        }
    }

    private func appendFormField(name: String, value: String, to body: inout Data, boundary: String) {
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
        body.append(value.data(using: .utf8)!)
        body.append("\r\n".data(using: .utf8)!)
    }

    private func consumeTranscriptionContext() -> (
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    )? {
        contextLock.lock()
        let context = pendingContext
        pendingContext = nil
        contextLock.unlock()
        return context
    }

    private func emitProgress(_ event: TranscriptionProgressEvent) {
        progressLock.lock()
        let handler = progressHandler
        progressLock.unlock()
        handler?(event)
    }

    private func backendError(from data: Data) -> BackendError? {
        guard let response = try? JSONDecoder().decode(AnalyzePracticeErrorPayload.self, from: data),
              let errorType = response.error,
              errorType == "LANGUAGE_NOT_SUPPORTED" else {
            return nil
        }

        return .languageNotSupported(message: response.message ?? "Please speak in English")
    }

    private func validateAudioFile(_ audioURL: URL) throws {
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            throw APIValidationError.request("Invalid transcription request: audio file does not exist.")
        }

        let values = try audioURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true else {
            throw APIValidationError.request("Invalid transcription request: audio path is not a regular file.")
        }

        guard (values.fileSize ?? 0) > 0 else {
            throw APIValidationError.request("Invalid transcription request: audio file is empty.")
        }
    }

    private func validateTranscript(_ raw: String) throws -> String {
        let transcript = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else {
            throw APIValidationError.response("Invalid analyzePractice response: transcript is missing.")
        }
        return transcript
    }
}

final class BackendService: TranscriptionServiceProtocol, AnalysisServiceProtocol, DetailedInsightsServiceProtocol, ClipTranscriptionContextConfigurable, TranscriptionProgressReporting {
    private let directService: DirectAnalyzePracticeService

    init(analyzePracticeURL: URL, detailedInsightsURL: URL? = nil, urlSession: URLSession = .shared) {
        self.directService = DirectAnalyzePracticeService(
            endpointURL: analyzePracticeURL,
            detailedEndpointURL: detailedInsightsURL,
            session: urlSession
        )
    }

    func setTranscriptionContext(topicTitle: String, durationSec: TimeInterval) {
        directService.setTranscriptionContext(topicTitle: topicTitle, durationSec: durationSec)
    }

    func setTranscriptionContext(
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) {
        directService.setTranscriptionContext(
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: source,
            clipLabel: clipLabel,
            clipContext: clipContext
        )
    }

    func setProgressHandler(_ handler: ((TranscriptionProgressEvent) -> Void)?) {
        directService.setProgressHandler(handler)
    }

    func transcribe(audioURL: URL) async throws -> TranscriptionResponse {
        try await directService.transcribe(audioURL: audioURL)
    }

    func analyze(request: AnalysisRequest) async throws -> AnalysisResult {
        try await directService.analyze(request: request)
    }

    func fetchDetailedInsights(audioURL: URL, topicTitle: String, durationSec: TimeInterval) async throws -> DetailedInsightsResponse {
        try await directService.fetchDetailedInsights(audioURL: audioURL, topicTitle: topicTitle, durationSec: durationSec)
    }

    func fetchDetailedInsights(
        audioURL: URL,
        topicTitle: String,
        durationSec: TimeInterval,
        source: PracticeSession.Source,
        clipLabel: String?,
        clipContext: String?
    ) async throws -> DetailedInsightsResponse {
        try await directService.fetchDetailedInsights(
            audioURL: audioURL,
            topicTitle: topicTitle,
            durationSec: durationSec,
            source: source,
            clipLabel: clipLabel,
            clipContext: clipContext
        )
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
