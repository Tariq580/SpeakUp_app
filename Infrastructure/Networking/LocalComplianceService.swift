import Foundation

final class LocalComplianceService: ComplianceServiceProtocol {
    private let localSessionStore: SessionStoreProtocol
    private let settingsStore: UserSettingsStore

    init(localSessionStore: SessionStoreProtocol, settingsStore: UserSettingsStore) {
        self.localSessionStore = localSessionStore
        self.settingsStore = settingsStore
    }

    func exportUserData() async throws -> URL {
        let bundle = LocalOnlyExportBundle(
            generatedAt: Date(),
            sessions: try localSessionStore.fetchSessions(filter: .all),
            settings: settingsStore.load()
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(bundle)
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakup-local-export-\(Int(Date().timeIntervalSince1970)).json")
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func deleteAllUserData() async throws {
        try localSessionStore.clearAll()
    }

    func requestAccountDeletion() async throws {
        try localSessionStore.clearAll()
    }
}

private struct LocalOnlyExportBundle: Encodable {
    let generatedAt: Date
    let sessions: [PracticeSession]
    let settings: UserSettings
}
