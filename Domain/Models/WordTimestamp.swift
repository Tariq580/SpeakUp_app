import Foundation

struct WordTimestamp: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    let word: String
    let start: Double
    let end: Double

    var duration: Double {
        max(0, end - start)
    }

    var isFillerWord: Bool {
        FillerWordDetector.isFiller(word: self, in: [self], at: 0)
    }

    var startSec: Double { start }
    var endSec: Double { end }

    enum CodingKeys: String, CodingKey {
        case word
        case start
        case end
        case startSec
        case endSec
    }

    init(id: UUID = UUID(), word: String, start: Double, end: Double) {
        self.id = id
        self.word = word
        self.start = start
        self.end = end
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        word = try container.decode(String.self, forKey: .word)

        let decodedStart = try container.decodeIfPresent(Double.self, forKey: .start)
            ?? container.decodeIfPresent(Double.self, forKey: .startSec)
            ?? 0
        let decodedEnd = try container.decodeIfPresent(Double.self, forKey: .end)
            ?? container.decodeIfPresent(Double.self, forKey: .endSec)
            ?? decodedStart

        start = decodedStart
        end = decodedEnd
        id = UUID()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(word, forKey: .word)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
    }
}

enum FillerWordDetector {
    static func isFiller(word: WordTimestamp, in words: [WordTimestamp], at index: Int) -> Bool {
        let token = normalized(word.word)
        guard !token.isEmpty else { return false }

        switch token {
        case "um", "uh", "yeah":
            return true
        case "you":
            return false
        case "know":
            return isHesitationYouKnow(in: words, at: index)
        case "so":
            return isHesitationSo(in: words, at: index)
        case "like":
            return isHesitationLike(in: words, at: index)
        case "basically", "literally", "actually", "honestly":
            return overused(token, in: words)
        case "kind", "sort":
            return nextToken(in: words, at: index) == "of"
        default:
            return false
        }
    }

    static func normalized(_ raw: String) -> String {
        raw.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
    }

    private static func isHesitationYouKnow(in words: [WordTimestamp], at index: Int) -> Bool {
        guard previousToken(in: words, at: index) == "you" else { return false }
        let next = nextToken(in: words, at: index)
        guard let next else { return true }
        let clearObjects: Set<String> = ["what", "who", "where", "when", "why", "how", "the", "that", "this", "those", "these", "my", "your", "his", "her", "their", "our", "it", "him", "them", "answer"]
        return !clearObjects.contains(next)
    }

    private static func isHesitationSo(in words: [WordTimestamp], at index: Int) -> Bool {
        guard isSentenceStart(in: words, at: index) else { return false }
        guard let next = nextToken(in: words, at: index) else { return true }
        let connectorFollowers: Set<String> = ["i", "we", "you", "they", "he", "she", "it", "the", "this", "that", "these", "those", "there", "then", "when", "if", "because", "after", "before", "result"]
        return !connectorFollowers.contains(next)
    }

    private static func isHesitationLike(in words: [WordTimestamp], at index: Int) -> Bool {
        let previous = previousToken(in: words, at: index)
        let next = nextToken(in: words, at: index)
        if previous == "i" { return false }
        let comparisonFollowers: Set<String> = ["a", "an", "the", "this", "that", "these", "those", "my", "your", "his", "her", "their", "our"]
        if let next, comparisonFollowers.contains(next) { return false }
        return hasTrailingComma(words[index].word) || next == "really" || next == "very" || next == "um" || next == "uh"
    }

    private static func overused(_ token: String, in words: [WordTimestamp]) -> Bool {
        let totalWords = max(words.count, 1)
        let count = words.filter { normalized($0.word) == token }.count
        return Double(count) / Double(totalWords) > 0.01
    }

    private static func previousToken(in words: [WordTimestamp], at index: Int) -> String? {
        guard index > 0 else { return nil }
        return normalized(words[index - 1].word)
    }

    private static func nextToken(in words: [WordTimestamp], at index: Int) -> String? {
        guard index + 1 < words.count else { return nil }
        let token = normalized(words[index + 1].word)
        return token.isEmpty ? nil : token
    }

    private static func isSentenceStart(in words: [WordTimestamp], at index: Int) -> Bool {
        guard index > 0 else { return true }
        let previous = words[index - 1].word.trimmingCharacters(in: .whitespacesAndNewlines)
        return previous.hasSuffix(".") || previous.hasSuffix("!") || previous.hasSuffix("?")
    }

    private static func hasTrailingComma(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(",")
    }
}

struct SpeechPause: Identifiable, Equatable, Hashable {
    let id = UUID()
    let afterWordIndex: Int
    let duration: Double
    let timestamp: Double
}

extension WordTimestamp {
    static func estimateFromTranscript(_ transcript: String, totalDuration: Double) -> [WordTimestamp] {
        let tokens = transcript
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        guard !tokens.isEmpty else { return [] }

        let safeDuration = max(totalDuration, 1)
        let slice = safeDuration / Double(tokens.count)

        return tokens.enumerated().map { index, token in
            let start = Double(index) * slice
            let end = min(start + slice, safeDuration)
            return WordTimestamp(word: token, start: start, end: end)
        }
    }
}
