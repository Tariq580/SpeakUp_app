import Foundation

struct PaceScore: Codable, Equatable, Hashable {
    let score: Double
    let wpm: Int
    let feedback: String
}

struct FillerWordCount: Codable, Equatable, Hashable {
    let um: Int
    let uh: Int
    let like: Int
    let so: Int
    let yeah: Int
    let youKnow: Int
    let basically: Int
    let actually: Int
    let literally: Int
    let honestly: Int
    let kindOf: Int
    let sortOf: Int

    init(
        um: Int = 0,
        uh: Int = 0,
        like: Int = 0,
        so: Int = 0,
        yeah: Int = 0,
        youKnow: Int = 0,
        basically: Int = 0,
        actually: Int = 0,
        literally: Int = 0,
        honestly: Int = 0,
        kindOf: Int = 0,
        sortOf: Int = 0
    ) {
        self.um = max(0, um)
        self.uh = max(0, uh)
        self.like = max(0, like)
        self.so = max(0, so)
        self.yeah = max(0, yeah)
        self.youKnow = max(0, youKnow)
        self.basically = max(0, basically)
        self.actually = max(0, actually)
        self.literally = max(0, literally)
        self.honestly = max(0, honestly)
        self.kindOf = max(0, kindOf)
        self.sortOf = max(0, sortOf)
    }

    init(dictionary: [String: Int]) {
        func value(_ key: String) -> Int { max(0, dictionary[key, default: 0]) }
        self.init(
            um: value("um"),
            uh: value("uh"),
            like: value("like"),
            so: value("so"),
            yeah: value("yeah"),
            youKnow: value("youKnow") + value("you know"),
            basically: value("basically"),
            actually: value("actually"),
            literally: value("literally"),
            honestly: value("honestly"),
            kindOf: value("kindOf") + value("kind of"),
            sortOf: value("sortOf") + value("sort of")
        )
    }

    var totalCount: Int {
        um + uh + like + so + yeah + youKnow + basically + actually + literally + honestly + kindOf + sortOf
    }

    var asDictionary: [String: Int] {
        [
            "um": um,
            "uh": uh,
            "like": like,
            "so": so,
            "yeah": yeah,
            "youKnow": youKnow,
            "basically": basically,
            "actually": actually,
            "literally": literally,
            "honestly": honestly,
            "kindOf": kindOf,
            "sortOf": sortOf
        ]
    }
}

struct FillerWordsScore: Codable, Equatable, Hashable {
    let score: Double
    let count: FillerWordCount
    let feedback: String

    private enum CodingKeys: String, CodingKey {
        case score
        case count
        case feedback
        case breakdown
    }

    init(score: Double, count: FillerWordCount, feedback: String) {
        self.score = score
        self.count = count
        self.feedback = feedback
    }

    init(score: Double, feedback: String, breakdown: [String: Int]) {
        self.init(score: score, count: FillerWordCount(dictionary: breakdown), feedback: feedback)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        score = try container.decode(Double.self, forKey: .score)
        feedback = try container.decode(String.self, forKey: .feedback)

        if let structuredCount = try container.decodeIfPresent(FillerWordCount.self, forKey: .count) {
            count = structuredCount
            return
        }

        let breakdown = try container.decodeIfPresent([String: Int].self, forKey: .breakdown) ?? [:]
        count = FillerWordCount(dictionary: breakdown)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(score, forKey: .score)
        try container.encode(count, forKey: .count)
        try container.encode(feedback, forKey: .feedback)
    }

    var totalCount: Int { count.totalCount }

    var breakdown: [String: Int] { count.asDictionary }
}

struct ContentScore: Codable, Equatable, Hashable {
    let score: Double
    let feedback: String
}

struct ConfidenceScore: Codable, Equatable, Hashable {
    let score: Double
    let feedback: String
}

struct VocabularyEnhancement: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let original: String
    let alternatives: [String]
    let reason: String
    let context: String

    enum CodingKeys: String, CodingKey {
        case original
        case alternatives
        case reason
        case context
    }

    init(id: UUID = UUID(), original: String, alternatives: [String], reason: String, context: String) {
        self.id = id
        self.original = original
        self.alternatives = alternatives
        self.reason = reason
        self.context = context
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        original = try container.decode(String.self, forKey: .original)
        alternatives = try container.decodeIfPresent([String].self, forKey: .alternatives) ?? []
        reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? ""
        context = try container.decodeIfPresent(String.self, forKey: .context) ?? ""
        id = UUID()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(original, forKey: .original)
        try container.encode(alternatives, forKey: .alternatives)
        try container.encode(reason, forKey: .reason)
        try container.encode(context, forKey: .context)
    }
}

struct SentenceImprovement: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let original: String
    let improved: String
    let explanation: String

    enum CodingKeys: String, CodingKey {
        case original
        case improved
        case explanation
    }

    init(id: UUID = UUID(), original: String, improved: String, explanation: String) {
        self.id = id
        self.original = original
        self.improved = improved
        self.explanation = explanation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        original = try container.decode(String.self, forKey: .original)
        improved = try container.decodeIfPresent(String.self, forKey: .improved) ?? ""
        explanation = try container.decodeIfPresent(String.self, forKey: .explanation) ?? ""
        id = UUID()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(original, forKey: .original)
        try container.encode(improved, forKey: .improved)
        try container.encode(explanation, forKey: .explanation)
    }
}

struct ImprovedSpeech: Codable, Equatable, Hashable {
    let text: String
    let improvements: String

    init(text: String = "", improvements: String = "") {
        self.text = text
        self.improvements = improvements
    }
}

struct AnalysisResult: Codable, Equatable, Hashable {
    typealias Pace = PaceScore
    typealias FillerWords = FillerWordsScore
    typealias Content = ContentScore
    typealias Confidence = ConfidenceScore

    let pace: PaceScore
    let fillerWords: FillerWordsScore
    let content: ContentScore
    let confidence: ConfidenceScore
    let vocabularyEnhancements: [VocabularyEnhancement]
    let sentenceImprovements: [SentenceImprovement]
    let improvedVersion: ImprovedSpeech
    let overallScore: Double
    let encouragement: String

    private enum CodingKeys: String, CodingKey {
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

    init(
        pace: PaceScore,
        fillerWords: FillerWordsScore,
        content: ContentScore,
        confidence: ConfidenceScore,
        vocabularyEnhancements: [VocabularyEnhancement] = [],
        sentenceImprovements: [SentenceImprovement] = [],
        improvedVersion: ImprovedSpeech = ImprovedSpeech(),
        overallScore: Double,
        encouragement: String
    ) {
        self.pace = pace
        self.fillerWords = fillerWords
        self.content = content
        self.confidence = confidence
        self.vocabularyEnhancements = vocabularyEnhancements
        self.sentenceImprovements = sentenceImprovements
        self.improvedVersion = improvedVersion
        self.overallScore = overallScore
        self.encouragement = encouragement
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pace = try container.decode(PaceScore.self, forKey: .pace)
        fillerWords = try container.decode(FillerWordsScore.self, forKey: .fillerWords)
        content = try container.decode(ContentScore.self, forKey: .content)
        confidence = try container.decode(ConfidenceScore.self, forKey: .confidence)
        vocabularyEnhancements = try container.decodeIfPresent([VocabularyEnhancement].self, forKey: .vocabularyEnhancements) ?? []
        sentenceImprovements = try container.decodeIfPresent([SentenceImprovement].self, forKey: .sentenceImprovements) ?? []
        improvedVersion = try container.decodeIfPresent(ImprovedSpeech.self, forKey: .improvedVersion) ?? ImprovedSpeech()
        overallScore = try container.decode(Double.self, forKey: .overallScore)
        encouragement = try container.decode(String.self, forKey: .encouragement)
    }
}
