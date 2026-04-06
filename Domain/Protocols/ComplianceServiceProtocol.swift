import Foundation

protocol ComplianceServiceProtocol {
    func exportUserData() async throws -> URL
    func deleteAllUserData() async throws
    func requestAccountDeletion() async throws
}
