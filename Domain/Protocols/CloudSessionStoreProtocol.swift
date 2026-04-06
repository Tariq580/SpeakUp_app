import Foundation

protocol CloudSessionStoreProtocol {
    func syncUp(session: PracticeSession) async throws
    func syncDown() async throws -> [PracticeSession]
    func deleteRemote(sessionID: UUID) async throws
    func clearRemote() async throws
    func resolveConflicts(local: [PracticeSession], remote: [PracticeSession]) -> [PracticeSession]
}
