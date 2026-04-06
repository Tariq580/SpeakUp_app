import Foundation

enum SessionFilter: String, CaseIterable {
    case all
    case week
    case month
}

protocol SessionStoreProtocol {
    func save(session: PracticeSession) throws
    func update(session: PracticeSession) throws
    func fetchSessions(filter: SessionFilter) throws -> [PracticeSession]
    func fetchRecent(limit: Int) throws -> [PracticeSession]
    func delete(sessionID: UUID) throws
    func clearAll() throws
    func progressSnapshot() throws -> ProgressSnapshot
}
