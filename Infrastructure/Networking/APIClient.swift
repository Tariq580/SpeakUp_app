import Foundation

struct APIErrorEnvelope: Codable, Error {
    let code: String
    let message: String
    let retryable: Bool
}

enum APIValidationError: LocalizedError {
    case request(String)
    case response(String)

    var errorDescription: String? {
        switch self {
        case .request(let message), .response(let message):
            return message
        }
    }
}

enum APIClientError: LocalizedError {
    private static let rateLimitMessage = "SpeakUp is a little busy right now. Please wait a moment and try again."

    case transport(URLError)
    case invalidResponse
    case server(APIErrorEnvelope, statusCode: Int)
    case unexpectedStatus(statusCode: Int)
    case decodingResponse(String)

    var isRateLimited: Bool {
        switch self {
        case .server(let envelope, let statusCode):
            return statusCode == 429 || envelope.code == "UPSTREAM_RATE_LIMIT"
        case .unexpectedStatus(let statusCode):
            return statusCode == 429
        case .transport, .invalidResponse, .decodingResponse:
            return false
        }
    }

    var isRetryable: Bool {
        switch self {
        case .transport(let error):
            return error.code.isTransientNetworkFailure
        case .server(let envelope, let statusCode):
            return statusCode == 429 ? false : envelope.retryable
        case .unexpectedStatus(let statusCode):
            return statusCode == 429 ? false : (500...599).contains(statusCode)
        case .invalidResponse, .decodingResponse:
            return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .transport(let error):
            switch error.code {
            case .notConnectedToInternet:
                return "You're offline. Reconnect to the internet and try again."
            case .timedOut:
                return "The request timed out. Please retry."
            default:
                return "Network error: \(error.localizedDescription)"
            }
        case .invalidResponse:
            return "The server response was invalid."
        case .server(let envelope, _):
            return isRateLimited ? Self.rateLimitMessage : envelope.message
        case .unexpectedStatus:
            return isRateLimited ? Self.rateLimitMessage : "Unexpected server response."
        case .decodingResponse(let message):
            return message
        }
    }
}

struct APIClient {
    let baseURL: URL
    let session: URLSession
    let authTokenProvider: (() -> String?)?

    init(baseURL: URL, session: URLSession = .shared, authTokenProvider: (() -> String?)? = nil) {
        self.baseURL = baseURL
        self.session = session
        self.authTokenProvider = authTokenProvider
    }

    func perform<T: Decodable>(_ request: URLRequest, retries: Int = 2) async throws -> T {
        var urlRequest = request
        if urlRequest.timeoutInterval <= 0 {
            urlRequest.timeoutInterval = 30
        }

        if urlRequest.value(forHTTPHeaderField: "Authorization") == nil,
           let token = authTokenProvider?(),
           !token.isEmpty {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var attempt = 0
        while true {
            do {
                let (data, response) = try await session.data(for: urlRequest)

                guard let http = response as? HTTPURLResponse else {
                    throw APIClientError.invalidResponse
                }

                if (200..<300).contains(http.statusCode) {
                    do {
                        return try makeDecoder().decode(T.self, from: data)
                    } catch let decodingError as DecodingError {
                        throw APIClientError.decodingResponse(Self.describe(decodingError))
                    } catch {
                        throw APIClientError.decodingResponse("Received malformed data from server.")
                    }
                }

                if let envelope = decodeErrorEnvelope(from: data) {
                    let error = APIClientError.server(envelope, statusCode: http.statusCode)
                    if error.isRetryable, attempt < retries {
                        attempt += 1
                        try await Task.sleep(nanoseconds: retryDelay(for: attempt))
                        continue
                    }
                    throw error
                }

                let statusError = APIClientError.unexpectedStatus(statusCode: http.statusCode)
                if statusError.isRetryable, attempt < retries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: retryDelay(for: attempt))
                    continue
                }
                throw statusError
            } catch let error as APIClientError {
                if error.isRetryable, attempt < retries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: retryDelay(for: attempt))
                    continue
                }
                throw error
            } catch let error as URLError {
                let wrapped = APIClientError.transport(error)
                if wrapped.isRetryable, attempt < retries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: retryDelay(for: attempt))
                    continue
                }
                throw wrapped
            } catch {
                throw error
            }
        }
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func decodeErrorEnvelope(from data: Data) -> APIErrorEnvelope? {
        if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data) {
            return envelope
        }

        struct WrappedErrorEnvelope: Decodable {
            let error: APIErrorEnvelope
        }

        if let wrapped = try? JSONDecoder().decode(WrappedErrorEnvelope.self, from: data) {
            return wrapped.error
        }

        return nil
    }

    private func retryDelay(for attempt: Int) -> UInt64 {
        let base = 0.4
        let maxDelay = 2.5
        let delaySeconds = min(maxDelay, base * pow(2, Double(attempt - 1)))
        return UInt64(delaySeconds * 1_000_000_000)
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, let context):
            let path = formatCodingPath(context.codingPath + [key])
            return "Invalid response JSON: missing key at `\(path)`."
        case .typeMismatch(_, let context):
            let path = formatCodingPath(context.codingPath)
            return "Invalid response JSON: type mismatch at `\(path)`."
        case .valueNotFound(_, let context):
            let path = formatCodingPath(context.codingPath)
            return "Invalid response JSON: value not found at `\(path)`."
        case .dataCorrupted(let context):
            let path = formatCodingPath(context.codingPath)
            return "Invalid response JSON: data corrupted at `\(path)` (\(context.debugDescription))."
        @unknown default:
            return "Invalid response JSON from server."
        }
    }

    private static func formatCodingPath(_ path: [CodingKey]) -> String {
        guard !path.isEmpty else { return "root" }

        var output = ""
        for key in path {
            if let index = key.intValue {
                output += "[\(index)]"
            } else {
                output += output.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }

        return output
    }
}

private extension URLError.Code {
    var isTransientNetworkFailure: Bool {
        switch self {
        case .timedOut,
             .cannotFindHost,
             .cannotConnectToHost,
             .networkConnectionLost,
             .dnsLookupFailed,
             .resourceUnavailable:
            return true
        default:
            return false
        }
    }
}
