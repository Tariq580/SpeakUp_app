import Foundation

@MainActor
protocol AuthServiceProtocol: AnyObject {
    func currentSession() -> AuthSession?
    func signInWithApple() async throws -> AuthSession
    func signInWithGoogle() async throws -> AuthSession
    func signInForDevelopment() async throws -> AuthSession
    func signOut() async
    func refreshSession() async throws -> AuthSession
    func deleteAccount() async throws
}
