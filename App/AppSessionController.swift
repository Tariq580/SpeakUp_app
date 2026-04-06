import AuthenticationServices
import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

#if canImport(FirebaseFirestore)
private struct OnboardingStateStore {
    private let db = Firestore.firestore()

    func hasCompletedOnboarding(userID: String) async throws -> Bool {
        let snapshot = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
            db.collection("users").document(userID).getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let snapshot else {
                    continuation.resume(throwing: NSError(domain: "OnboardingStateStore", code: -1, userInfo: [NSLocalizedDescriptionKey: "Missing onboarding snapshot."]))
                    return
                }

                continuation.resume(returning: snapshot)
            }
        }

        return snapshot.data()?["hasCompletedOnboarding"] as? Bool ?? false
    }

    func markCompleted(userID: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            db.collection("users").document(userID).setData([
                "hasCompletedOnboarding": true,
                "updatedAtMs": Date().timeIntervalSince1970 * 1000
            ], merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                continuation.resume(returning: ())
            }
        }
    }
}
#endif

@MainActor
final class AppSessionController: ObservableObject {
    @Published private(set) var authSession: AuthSession?
    @Published private(set) var entitlement: EntitlementState = .inactive
    @Published private(set) var isBootstrapping = true
    @Published private(set) var isBusy = false
    @Published private(set) var isSyncingCloud = false
    @Published private(set) var lastCloudSyncAt: Date?
    @Published var cloudSyncErrorMessage: String?
    @Published var errorMessage: String?

    private let authService: AuthServiceProtocol
    private let subscriptionService: SubscriptionServiceProtocol
    private let complianceService: ComplianceServiceProtocol
    private let localSessionStore: SessionStoreProtocol
    private let cloudBootstrapper: CloudSyncBootstrapper?
    private let defaults: UserDefaults

    #if canImport(FirebaseFirestore)
    private let onboardingStateStore = OnboardingStateStore()
    #endif

    init(
        authService: AuthServiceProtocol,
        subscriptionService: SubscriptionServiceProtocol,
        complianceService: ComplianceServiceProtocol,
        localSessionStore: SessionStoreProtocol,
        cloudBootstrapper: CloudSyncBootstrapper?,
        defaults: UserDefaults = .standard
    ) {
        self.authService = authService
        self.subscriptionService = subscriptionService
        self.complianceService = complianceService
        self.localSessionStore = localSessionStore
        self.cloudBootstrapper = cloudBootstrapper
        self.defaults = defaults
    }

    var hasActiveSubscription: Bool {
        entitlement.isActive
    }

    var cloudSyncStatusLabel: String {
        if isSyncingCloud { return "Syncing..." }
        if cloudSyncErrorMessage != nil { return "Failed" }
        if lastCloudSyncAt != nil { return "Up to date" }
        return "Not synced yet"
    }

    func bootstrap() async {
        guard isBootstrapping else { return }
        defer { isBootstrapping = false }

        authSession = authService.currentSession()
        guard authSession != nil else {
            entitlement = .inactive
            cloudSyncErrorMessage = nil
            return
        }

        if authSession?.isExpired == true {
            do {
                authSession = try await authService.refreshSession()
            } catch {
                await authService.signOut()
                authSession = nil
                entitlement = .inactive
                errorMessage = "Your session expired. Please sign in again."
                return
            }
        }

        await refreshEntitlementSilently()
        await syncFromCloud(showAlertOnFailure: false)
    }

    func signInWithApple() async {
        await signIn(using: { try await authService.signInWithApple() })
    }

    func signInWithGoogle() async {
        await signIn(using: { try await authService.signInWithGoogle() })
    }

    func signInForDevelopment() async {
        await signIn(using: { try await authService.signInForDevelopment() })
    }

    func signOut() async {
        isBusy = true
        defer { isBusy = false }

        await authService.signOut()
        authSession = nil
        entitlement = .inactive
        isSyncingCloud = false
        cloudSyncErrorMessage = nil
        lastCloudSyncAt = nil
    }

    func retryCloudSync() async {
        await syncFromCloud(showAlertOnFailure: true)
    }

    func refreshEntitlement() async throws {
        entitlement = try await subscriptionService.currentEntitlement()
    }

    @discardableResult
    func purchase(productId: String) async -> Bool {
        isBusy = true
        defer { isBusy = false }

        do {
            entitlement = try await subscriptionService.purchase(productId: productId)
            errorMessage = nil
            return entitlement.isActive
        } catch let error as SubscriptionManagerError {
            if case .userCancelled = error {
                errorMessage = nil
            } else {
                errorMessage = humanReadableMessage(for: error)
            }
            return false
        } catch {
            errorMessage = humanReadableMessage(for: error)
            return false
        }
    }

    @discardableResult
    func restorePurchases() async -> Bool {
        isBusy = true
        defer { isBusy = false }

        do {
            entitlement = try await subscriptionService.restorePurchases()
            errorMessage = nil
            return entitlement.isActive
        } catch {
            errorMessage = humanReadableMessage(for: error)
            return false
        }
    }

    func exportUserData() async -> URL? {
        isBusy = true
        defer { isBusy = false }

        do {
            errorMessage = nil
            return try await complianceService.exportUserData()
        } catch {
            errorMessage = humanReadableMessage(for: error)
            return nil
        }
    }

    func deleteAccountAndData() async {
        isBusy = true
        defer { isBusy = false }

        do {
            try await complianceService.deleteAllUserData()
            try await complianceService.requestAccountDeletion()
            await authService.signOut()
            authSession = nil
            entitlement = .inactive
            cloudSyncErrorMessage = nil
            lastCloudSyncAt = nil
            errorMessage = nil
        } catch {
            errorMessage = humanReadableMessage(for: error)
        }
    }

    func clearLocalDataOnly() {
        do {
            try localSessionStore.clearAll()
            errorMessage = nil
        } catch {
            errorMessage = humanReadableMessage(for: error)
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func shouldShowOnboardingForCurrentUser() async -> Bool {
        guard let userID = authSession?.user.id else {
            return false
        }

        let cacheKey = onboardingCacheKey(for: userID)
        if defaults.bool(forKey: cacheKey) {
            return false
        }

        #if canImport(FirebaseFirestore)
        do {
            let hasCompleted = try await onboardingStateStore.hasCompletedOnboarding(userID: userID)
            if hasCompleted {
                defaults.set(true, forKey: cacheKey)
                return false
            }
            return true
        } catch {
            return false
        }
        #else
        return !defaults.bool(forKey: cacheKey)
        #endif
    }

    func completeOnboardingForCurrentUser() async {
        guard let userID = authSession?.user.id else { return }

        let cacheKey = onboardingCacheKey(for: userID)
        defaults.set(true, forKey: cacheKey)

        #if canImport(FirebaseFirestore)
        do {
            try await onboardingStateStore.markCompleted(userID: userID)
        } catch {
            // Keep the local cache so onboarding does not reappear for the same signed-in user.
        }
        #endif
    }

    private func onboardingCacheKey(for userID: String) -> String {
        "hasCompletedOnboarding.\(userID)"
    }

    private func signIn(using operation: () async throws -> AuthSession) async {
        isBusy = true
        defer { isBusy = false }

        do {
            authSession = try await operation()
            try await refreshEntitlement()
            await syncFromCloud(showAlertOnFailure: false)
            errorMessage = nil
        } catch {
            errorMessage = humanReadableMessage(for: error)
        }
    }

    private func syncFromCloud(showAlertOnFailure: Bool) async {
        guard authSession != nil, let cloudBootstrapper else { return }
        guard !isSyncingCloud else { return }

        isSyncingCloud = true
        defer { isSyncingCloud = false }

        do {
            try await cloudBootstrapper.bootstrapFromCloud()
            cloudSyncErrorMessage = nil
            lastCloudSyncAt = Date()
        } catch {
            let message = humanReadableMessage(for: error)
            cloudSyncErrorMessage = message
            if showAlertOnFailure {
                errorMessage = message
            }
        }
    }

    private func refreshEntitlementSilently() async {
        do {
            entitlement = try await subscriptionService.currentEntitlement()
        } catch {
            entitlement = .inactive
        }
    }

    private func humanReadableMessage(for error: Error) -> String {
        if let authError = error as? ASAuthorizationError, authError.code == .unknown {
            return "Apple Sign In is not fully configured for this app ID yet. You can continue with Google for now."
        }

        let nsError = error as NSError
        if nsError.domain == ASAuthorizationError.errorDomain, nsError.code == 1000 {
            return "Apple Sign In is not fully configured for this app ID yet. You can continue with Google for now."
        }

        if let subscriptionError = error as? SubscriptionManagerError {
            return subscriptionError.errorDescription ?? error.localizedDescription
        }

        #if canImport(FirebaseAuth)
        if nsError.domain == AuthErrorDomain,
           let code = AuthErrorCode(rawValue: nsError.code) {
            switch code {
            case .operationNotAllowed:
                return "Google Sign-In is not enabled in Firebase Authentication yet. Enable Google provider in Firebase Console."
            case .webNetworkRequestFailed:
                return "Network error during sign-in. Please check your internet connection and try again."
            case .webContextCancelled:
                return "Sign-in was cancelled."
            case .invalidCredential:
                return "Google sign-in configuration is invalid. Check the iOS app bundle ID and GoogleService-Info.plist."
            default:
                break
            }
        }
        #endif

        return error.localizedDescription
    }
}
