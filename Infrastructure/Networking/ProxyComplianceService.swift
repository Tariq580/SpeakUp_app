import Foundation

final class ProxyComplianceService: ComplianceServiceProtocol {
    private struct ExportPayload: Decodable {
        let exportJSON: String
    }

    private struct EmptyResponse: Decodable {
        let ok: Bool
    }

    private let client: APIClient
    private let localSessionStore: SessionStoreProtocol
    private let settingsStore: UserSettingsStore

    init(client: APIClient, localSessionStore: SessionStoreProtocol, settingsStore: UserSettingsStore) {
        self.client = client
        self.localSessionStore = localSessionStore
        self.settingsStore = settingsStore
    }

    func exportUserData() async throws -> URL {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/compliance/export"))
        request.httpMethod = "GET"

        let exportPayload: ExportPayload = try await client.perform(request)

        let localSessions = try localSessionStore.fetchSessions(filter: .all)
        let bundle = LocalExportBundle(
            generatedAt: Date(),
            localSessions: localSessions,
            localSettings: settingsStore.load(),
            remoteExportJSON: exportPayload.exportJSON
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(bundle)
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakup-export-\(Int(Date().timeIntervalSince1970)).json")
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func deleteAllUserData() async throws {
        try localSessionStore.clearAll()

        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/compliance/data"))
        request.httpMethod = "DELETE"

        _ = try await client.perform(request) as EmptyResponse
    }

    func requestAccountDeletion() async throws {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/account"))
        request.httpMethod = "DELETE"

        _ = try await client.perform(request) as EmptyResponse
    }
}

private struct LocalExportBundle: Encodable {
    let generatedAt: Date
    let localSessions: [PracticeSession]
    let localSettings: UserSettings
    let remoteExportJSON: String
}
