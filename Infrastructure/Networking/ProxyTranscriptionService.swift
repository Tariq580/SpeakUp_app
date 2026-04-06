import Foundation

final class ProxyTranscriptionService: TranscriptionServiceProtocol {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func transcribe(audioURL: URL) async throws -> TranscriptionResponse {
        try validateTranscriptionRequest(audioURL: audioURL)

        let boundary = UUID().uuidString
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/transcriptions"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(try Data(contentsOf: audioURL))
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let payload: TranscriptionPayload = try await client.perform(request)
        return try payload.toDomain()
    }

    private func validateTranscriptionRequest(audioURL: URL) throws {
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
}

private struct TranscriptionPayload: Decodable {
    let transcript: String?
    let wordTimestamps: [WordTimestampPayload]?

    func toDomain() throws -> TranscriptionResponse {
        guard let transcript else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `transcript` is missing.")
        }

        let timestamps = try wordTimestamps?.enumerated().map { index, item in
            try item.toDomain(index: index)
        }

        return TranscriptionResponse(transcript: transcript, wordTimestamps: timestamps)
    }
}
private struct WordTimestampPayload: Decodable {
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
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].word` is missing.")
        }
        guard !word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].word` is empty.")
        }

        guard let startSec else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].startSec` is missing.")
        }
        guard let endSec else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].endSec` is missing.")
        }
        guard startSec.isFinite, endSec.isFinite else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: timestamps must be finite numbers.")
        }
        guard startSec >= 0 else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].startSec` must be >= 0.")
        }
        guard endSec >= startSec else {
            throw APIValidationError.response("Invalid /v1/transcriptions response: `wordTimestamps[\(index)].endSec` must be >= startSec.")
        }

        return WordTimestamp(word: word, start: startSec, end: endSec)
    }
}
