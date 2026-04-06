import Foundation

@MainActor
final class DisabledAuthService: AuthServiceProtocol {
    private let message: String

    init(message: String) {
        self.message = message
    }

    func currentSession() -> AuthSession? {
        nil
    }

    func signInWithApple() async throws -> AuthSession {
        throw AuthServiceError.unsupportedProvider(message)
    }

    func signInWithGoogle() async throws -> AuthSession {
        throw AuthServiceError.unsupportedProvider(message)
    }

    func signInForDevelopment() async throws -> AuthSession {
        throw AuthServiceError.unsupportedProvider(message)
    }

    func signOut() async {}

    func refreshSession() async throws -> AuthSession {
        throw AuthServiceError.missingSession
    }

    func deleteAccount() async throws {
        throw AuthServiceError.missingSession
    }
}

@MainActor
final class MockAuthService: AuthServiceProtocol {
    private var session: AuthSession?

    func currentSession() -> AuthSession? {
        session
    }

    func signInWithApple() async throws -> AuthSession {
        try await signInForDevelopment()
    }

    func signInWithGoogle() async throws -> AuthSession {
        try await signInForDevelopment()
    }

    func signInForDevelopment() async throws -> AuthSession {
        let user = UserAccount(
            id: "mock-user",
            appleUserId: "mock-apple-user",
            email: "mock@speakup.app",
            createdAt: Date(),
            subscriptionTier: .pro,
            status: .active,
            displayName: "Mock User",
            photoURL: nil
        )

        let auth = AuthSession(
            accessToken: "mock-access-token",
            refreshToken: "mock-refresh-token",
            expiresAt: Date().addingTimeInterval(60 * 60 * 24),
            user: user
        )

        session = auth
        return auth
    }

    func signOut() async {
        session = nil
    }

    func refreshSession() async throws -> AuthSession {
        guard let session else {
            throw AuthServiceError.missingSession
        }
        return session
    }

    func deleteAccount() async throws {
        session = nil
    }
}

final class MockCloudSessionStore: CloudSessionStoreProtocol {
    func syncUp(session: PracticeSession) async throws {}
    func syncDown() async throws -> [PracticeSession] { [] }
    func deleteRemote(sessionID: UUID) async throws {}
    func clearRemote() async throws {}

    func resolveConflicts(local: [PracticeSession], remote: [PracticeSession]) -> [PracticeSession] {
        local
    }
}

final class MockSubscriptionService: SubscriptionServiceProtocol {
    private var active = false

    func fetchProducts() async throws -> [SubscriptionProduct] {
        [
            SubscriptionProduct(id: "com.speakup.monthly", title: "SpeakUp Monthly", priceDisplay: "$7.99", billingPeriod: "month", isTrialEligible: false)
        ]
    }

    func purchase(productId: String) async throws -> EntitlementState {
        active = true
        return EntitlementState(isActive: true, planId: productId, expiresAt: Date().addingTimeInterval(60 * 60 * 24 * 30), gracePeriod: false, source: .local)
    }

    func restorePurchases() async throws -> EntitlementState {
        EntitlementState(isActive: active, planId: active ? "com.speakup.monthly" : nil, expiresAt: active ? Date().addingTimeInterval(60 * 60 * 24 * 20) : nil, gracePeriod: false, source: .local)
    }

    func currentEntitlement() async throws -> EntitlementState {
        EntitlementState(isActive: active, planId: active ? "com.speakup.monthly" : nil, expiresAt: active ? Date().addingTimeInterval(60 * 60 * 24 * 20) : nil, gracePeriod: false, source: .local)
    }
}
