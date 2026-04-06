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
        let fillers = ["um", "uh", "like", "you", "know", "so", "basically", "actually", "literally", "kind", "sort"]
        let lowercased = word
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
        return fillers.contains(lowercased)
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
