import Foundation

@MainActor
final class HistoryViewModel: ObservableObject {
    @Published var filter: SessionFilter = .all
    @Published var sessions: [PracticeSession] = []
    @Published var progress: ProgressSnapshot = .empty
    @Published var isLoading = false
    @Published var errorMessage: String?

    func load(using store: SessionStoreProtocol) {
        isLoading = true
        defer { isLoading = false }

        do {
            sessions = try store.fetchSessions(filter: filter)
            progress = try store.progressSnapshot()
            errorMessage = nil
        } catch {
            sessions = []
            errorMessage = "Could not load history right now. Please try again."
        }
    }

    func delete(_ session: PracticeSession, using store: SessionStoreProtocol) {
        do {
            try store.delete(sessionID: session.id)
            AppHaptics.warning()
            load(using: store)
        } catch {
            AppHaptics.error()
            errorMessage = "Could not delete this session. Please try again."
        }
    }
}
