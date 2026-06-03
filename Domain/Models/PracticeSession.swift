import Foundation

struct PracticeSession: Identifiable, Codable, Equatable, Hashable {
    enum Source: String, Codable {
        case liveRecording
        case uploadedClip
    }

    enum Status: String, Codable {
        case recorded
        case transcribed
        case analyzed
        case failed
    }

    let id: UUID
    let topicId: UUID
    let topicTitle: String
    let createdAt: Date
    let durationSec: Double
    let audioFileName: String
    let transcript: String
    let analysis: AnalysisResult?
    let wordTimestamps: [WordTimestamp]?
    let status: Status
    let source: Source
    let clipLabel: String?
    let clipContext: String?

    init(
        id: UUID,
        topicId: UUID,
        topicTitle: String,
        createdAt: Date,
        durationSec: Double,
        audioFileName: String,
        transcript: String,
        analysis: AnalysisResult?,
        wordTimestamps: [WordTimestamp]? = nil,
        status: Status,
        source: Source = .liveRecording,
        clipLabel: String? = nil,
        clipContext: String? = nil
    ) {
        self.id = id
        self.topicId = topicId
        self.topicTitle = topicTitle
        self.createdAt = createdAt
        self.durationSec = durationSec
        self.audioFileName = audioFileName
        self.transcript = transcript
        self.analysis = analysis
        self.wordTimestamps = wordTimestamps
        self.status = status
        self.source = source
        self.clipLabel = clipLabel
        self.clipContext = clipContext
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case topicId
        case topicTitle
        case createdAt
        case durationSec
        case audioFileName
        case transcript
        case analysis
        case wordTimestamps
        case status
        case source
        case clipLabel
        case clipContext
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        topicId = try container.decode(UUID.self, forKey: .topicId)
        topicTitle = try container.decode(String.self, forKey: .topicTitle)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        durationSec = try container.decode(Double.self, forKey: .durationSec)
        audioFileName = try container.decode(String.self, forKey: .audioFileName)
        transcript = try container.decode(String.self, forKey: .transcript)
        analysis = try container.decodeIfPresent(AnalysisResult.self, forKey: .analysis)
        wordTimestamps = try container.decodeIfPresent([WordTimestamp].self, forKey: .wordTimestamps)
        status = try container.decode(Status.self, forKey: .status)
        source = try container.decodeIfPresent(Source.self, forKey: .source) ?? .liveRecording
        clipLabel = try container.decodeIfPresent(String.self, forKey: .clipLabel)
        clipContext = try container.decodeIfPresent(String.self, forKey: .clipContext)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(topicId, forKey: .topicId)
        try container.encode(topicTitle, forKey: .topicTitle)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(durationSec, forKey: .durationSec)
        try container.encode(audioFileName, forKey: .audioFileName)
        try container.encode(transcript, forKey: .transcript)
        try container.encodeIfPresent(analysis, forKey: .analysis)
        try container.encodeIfPresent(wordTimestamps, forKey: .wordTimestamps)
        try container.encode(status, forKey: .status)
        try container.encode(source, forKey: .source)
        try container.encodeIfPresent(clipLabel, forKey: .clipLabel)
        try container.encodeIfPresent(clipContext, forKey: .clipContext)
    }

    var wordCount: Int {
        transcript.split(separator: " ").count
    }

    var audioFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(audioFileName)
    }

    var isUploadedClip: Bool {
        source == .uploadedClip
    }

    var clipDisplayTitle: String {
        let trimmed = (clipLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Uploaded Clip" : trimmed
    }

    var displayTitle: String {
        isUploadedClip ? clipDisplayTitle : topicTitle
    }
}
