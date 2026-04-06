import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

import FirebaseAuth
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class ProxyAuthService: NSObject, AuthServiceProtocol {
    private struct AuthExchangeRequest: Encodable {
        let identityToken: String
        let authorizationCode: String
        let userIdentifier: String
        let email: String?
    }

    private struct RefreshRequest: Encodable {
        let refreshToken: String
    }

    private struct DevAuthRequest: Encodable {
        let deviceName: String
        let email: String?
    }

    private struct EmptyResponse: Decodable {
        let ok: Bool
    }

    private let client: APIClient
    private let tokenStore: AuthTokenStore

    private var authContinuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    private var authController: ASAuthorizationController?

    init(client: APIClient, tokenStore: AuthTokenStore) {
        self.client = client
        self.tokenStore = tokenStore
    }

    func currentSession() -> AuthSession? {
        tokenStore.loadSession()
    }

    func signInWithApple() async throws -> AuthSession {
        let credential = try await requestAppleCredential()

        guard let identityData = credential.identityToken,
              let identityToken = String(data: identityData, encoding: .utf8),
              !identityToken.isEmpty else {
            throw AuthServiceError.invalidIdentityToken
        }

        guard let codeData = credential.authorizationCode,
              let authorizationCode = String(data: codeData, encoding: .utf8),
              !authorizationCode.isEmpty else {
            throw AuthServiceError.invalidAuthorizationCode
        }

        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/auth/apple"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = AuthExchangeRequest(
            identityToken: identityToken,
            authorizationCode: authorizationCode,
            userIdentifier: credential.user,
            email: credential.email
        )

        request.httpBody = try JSONEncoder().encode(payload)

        let session: AuthSession = try await client.perform(request)
        tokenStore.save(session: session)
        return session
    }

    func signInWithGoogle() async throws -> AuthSession {
        throw AuthServiceError.unsupportedProvider("Google sign-in is only available in Firebase auth mode.")
    }

    func signInForDevelopment() async throws -> AuthSession {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/auth/dev"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = DevAuthRequest(deviceName: UIDevice.current.name, email: nil)
        request.httpBody = try JSONEncoder().encode(payload)

        let session: AuthSession = try await client.perform(request)
        tokenStore.save(session: session)
        return session
    }

    func signOut() async {
        guard tokenStore.currentAccessToken != nil else {
            tokenStore.clear()
            return
        }

        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/auth/logout"))
        request.httpMethod = "POST"

        _ = try? await client.perform(request) as EmptyResponse
        tokenStore.clear()
    }

    func refreshSession() async throws -> AuthSession {
        guard let session = tokenStore.loadSession() else {
            throw AuthServiceError.missingSession
        }

        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/auth/refresh"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(RefreshRequest(refreshToken: session.refreshToken))

        let refreshed: AuthSession = try await client.perform(request)
        tokenStore.save(session: refreshed)
        return refreshed
    }

    func deleteAccount() async throws {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/account"))
        request.httpMethod = "DELETE"

        _ = try await client.perform(request) as EmptyResponse
        tokenStore.clear()
    }

    private func requestAppleCredential() async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { continuation in
            authContinuation = continuation

            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            authController = controller
            controller.performRequests()
        }
    }
}

extension ProxyAuthService: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        Task { @MainActor in
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                authContinuation?.resume(throwing: AuthServiceError.invalidCredential)
                authContinuation = nil
                authController = nil
                return
            }

            authContinuation?.resume(returning: credential)
            authContinuation = nil
            authController = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in
            authContinuation?.resume(throwing: error)
            authContinuation = nil
            authController = nil
        }
    }
}

extension ProxyAuthService: ASAuthorizationControllerPresentationContextProviding {
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if Thread.isMainThread {
            return UIApplication.shared
                .connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: { $0.isKeyWindow }) ?? UIWindow()
        }

        return DispatchQueue.main.sync {
            UIApplication.shared
                .connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: { $0.isKeyWindow }) ?? UIWindow()
        }
    }
}

enum AuthServiceError: LocalizedError {
    case missingSession
    case invalidIdentityToken
    case invalidAuthorizationCode
    case invalidCredential
    case nonceGenerationFailed
    case missingPresentationAnchor
    case unsupportedProvider(String)
    case providerLinkMissing(String)
    case emailMissing(String)

    var errorDescription: String? {
        switch self {
        case .missingSession:
            return "No active session found."
        case .invalidIdentityToken:
            return "The provider identity token is missing or invalid."
        case .invalidAuthorizationCode:
            return "The provider authorization code is missing or invalid."
        case .invalidCredential:
            return "Could not read sign-in credential."
        case .nonceGenerationFailed:
            return "Could not generate a secure login nonce."
        case .missingPresentationAnchor:
            return "Could not find a window to present sign-in."
        case let .unsupportedProvider(message):
            return message
        case let .providerLinkMissing(providerID):
            return "Signed in account is missing provider link for \(providerID)."
        case let .emailMissing(providerName):
            return "\(providerName) sign-in did not return an email address."
        }
    }
}

#if canImport(FirebaseFirestore)
struct FirebaseUserProfileStore {
    private let db = Firestore.firestore()

    func upsertAppleProfile(for user: User, fullName: PersonNameComponents?) async throws {
        let docRef = db.collection("users").document(user.uid)
        let formatter = PersonNameComponentsFormatter()

        let firstName = normalized(fullName?.givenName)
        let lastName = normalized(fullName?.familyName)
        let formattedName = normalized(formatter.string(from: fullName ?? PersonNameComponents()))
        let displayName = normalized(user.displayName) ?? formattedName
        let email = normalized(user.email)

        var data: [String: Any] = [
            "uid": user.uid,
            "updatedAtMs": Date().timeIntervalSince1970 * 1000,
            "providerIds": user.providerData.map(\.providerID)
        ]

        if let createdAt = user.metadata.creationDate {
            data["createdAtMs"] = createdAt.timeIntervalSince1970 * 1000
        }
        if let displayName {
            data["displayName"] = displayName
        }
        if let firstName {
            data["firstName"] = firstName
        }
        if let lastName {
            data["lastName"] = lastName
        }
        if let email {
            data["email"] = email
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            docRef.setData(data, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    private func normalized(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
#endif

@MainActor
final class AuthenticationManager: NSObject {
    private var appleContinuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    private var appleAuthorizationController: ASAuthorizationController?

    #if canImport(FirebaseFirestore)
    private let profileStore: FirebaseUserProfileStore

    init(profileStore: FirebaseUserProfileStore = FirebaseUserProfileStore()) {
        self.profileStore = profileStore
    }
    #else
    override init() {
        super.init()
    }
    #endif

    func currentUser() -> User? {
        Auth.auth().currentUser
    }

    nonisolated func currentUserID() -> String? {
        Auth.auth().currentUser?.uid
    }

    func signInWithApple() async throws -> User {
        let nonce = try Self.randomNonceString()
        let credential = try await requestAppleCredential(nonce: nonce)

        guard let identityTokenData = credential.identityToken,
              let identityToken = String(data: identityTokenData, encoding: .utf8),
              !identityToken.isEmpty else {
            throw AuthServiceError.invalidIdentityToken
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: identityToken,
            rawNonce: nonce,
            fullName: credential.fullName
        )

        let result = try await authenticateWithApple(firebaseCredential)
        let displayName = Self.displayName(from: credential.fullName)
        if !displayName.isEmpty {
            try await updateDisplayNameIfNeeded(for: result.user, displayName: displayName)
        }

        #if canImport(FirebaseFirestore)
        try await profileStore.upsertAppleProfile(for: result.user, fullName: credential.fullName)
        #endif

        try ensureProvider("apple.com", for: result.user)
        return result.user
    }

    func signInWithGoogle() async throws -> User {
        let provider = OAuthProvider(providerID: "google.com")
        provider.scopes = ["email", "profile"]

        let result = try await Auth.auth().signIn(with: provider, uiDelegate: self)
        try ensureProvider("google.com", for: result.user)

        guard let email = result.user.email, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AuthServiceError.emailMissing("Google")
        }

        return result.user
    }

    func signInAnonymously() async throws -> User {
        try await withCheckedThrowingContinuation { continuation in
            Auth.auth().signInAnonymously { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let user = result?.user else {
                    continuation.resume(throwing: AuthServiceError.invalidCredential)
                    return
                }

                continuation.resume(returning: user)
            }
        }
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }

    func idToken(for user: User, forceRefresh: Bool = false) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            user.getIDTokenForcingRefresh(forceRefresh) { token, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let token, !token.isEmpty else {
                    continuation.resume(throwing: AuthServiceError.invalidIdentityToken)
                    return
                }

                continuation.resume(returning: token)
            }
        }
    }

    func deleteCurrentUser() async throws {
        guard let user = Auth.auth().currentUser else {
            throw AuthServiceError.missingSession
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            user.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    private func ensureProvider(_ providerID: String, for user: User) throws {
        let providerIDs = user.providerData.map(\.providerID)
        guard providerIDs.contains(providerID) else {
            throw AuthServiceError.providerLinkMissing(providerID)
        }
    }

    private func authenticateWithApple(_ credential: OAuthCredential) async throws -> AuthDataResult {
        let auth = Auth.auth()

        if let currentUser = auth.currentUser, currentUser.isAnonymous {
            do {
                return try await link(currentUser, with: credential)
            } catch let nsError as NSError {
                if let code = AuthErrorCode(rawValue: nsError.code),
                   code == .credentialAlreadyInUse || code == .providerAlreadyLinked {
                    return try await auth.signIn(with: credential)
                }
                throw nsError
            }
        }

        return try await auth.signIn(with: credential)
    }

    private func link(_ user: User, with credential: AuthCredential) async throws -> AuthDataResult {
        try await withCheckedThrowingContinuation { continuation in
            user.link(with: credential) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let result else {
                    continuation.resume(throwing: AuthServiceError.invalidCredential)
                    return
                }

                continuation.resume(returning: result)
            }
        }
    }

    private func updateDisplayNameIfNeeded(for user: User, displayName: String) async throws {
        let currentDisplayName = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard currentDisplayName != displayName else { return }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let request = user.createProfileChangeRequest()
            request.displayName = displayName
            request.commitChanges { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    private func requestAppleCredential(nonce: String) async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { continuation in
            appleContinuation = continuation

            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = Self.sha256(nonce)

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            appleAuthorizationController = controller
            controller.performRequests()
        }
    }

    private static func randomNonceString(length: Int = 32) throws -> String {
        precondition(length > 0)

        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var randomBytes = [UInt8](repeating: 0, count: length)

        let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        guard status == errSecSuccess else {
            throw AuthServiceError.nonceGenerationFailed
        }

        let nonce = randomBytes.map { charset[Int($0) % charset.count] }
        return String(nonce)
    }

    private static func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.map { String(format: "%02x", $0) }.joined()
    }

    private static func displayName(from fullName: PersonNameComponents?) -> String {
        guard let fullName else { return "" }
        let formatter = PersonNameComponentsFormatter()
        return formatter.string(from: fullName).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: { $0.isKeyWindow })
    }

    private static func topViewController(from root: UIViewController?) -> UIViewController? {
        var controller = root
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}

extension AuthenticationManager: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        Task { @MainActor in
            defer {
                appleContinuation = nil
                appleAuthorizationController = nil
            }

            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                appleContinuation?.resume(throwing: AuthServiceError.invalidCredential)
                return
            }

            appleContinuation?.resume(returning: credential)
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in
            appleContinuation?.resume(throwing: error)
            appleContinuation = nil
            appleAuthorizationController = nil
        }
    }
}

extension AuthenticationManager: ASAuthorizationControllerPresentationContextProviding {
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if Thread.isMainThread {
            return UIApplication.shared
                .connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: { $0.isKeyWindow }) ?? UIWindow()
        }

        return DispatchQueue.main.sync {
            UIApplication.shared
                .connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: { $0.isKeyWindow }) ?? UIWindow()
        }
    }
}

extension AuthenticationManager: AuthUIDelegate {
    nonisolated func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)?) {
        DispatchQueue.main.async {
            guard let window = Self.keyWindow(),
                  let presenter = Self.topViewController(from: window.rootViewController) else {
                completion?()
                return
            }

            presenter.present(viewControllerToPresent, animated: flag, completion: completion)
        }
    }

    nonisolated func dismiss(animated flag: Bool, completion: (() -> Void)?) {
        DispatchQueue.main.async {
            guard let window = Self.keyWindow(),
                  let presenter = Self.topViewController(from: window.rootViewController) else {
                completion?()
                return
            }

            presenter.dismiss(animated: flag, completion: completion)
        }
    }
}

@MainActor
final class FirebaseAuthService: AuthServiceProtocol {
    private let manager: AuthenticationManager

    init(manager: AuthenticationManager) {
        self.manager = manager
    }

    func currentSession() -> AuthSession? {
        guard let user = manager.currentUser() else { return nil }
        return makeSession(for: user, idToken: "firebase-cached-token")
    }

    func signInWithApple() async throws -> AuthSession {
        let user = try await manager.signInWithApple()
        let token = try await manager.idToken(for: user, forceRefresh: true)
        return makeSession(for: user, idToken: token)
    }

    func signInWithGoogle() async throws -> AuthSession {
        let user = try await manager.signInWithGoogle()
        let token = try await manager.idToken(for: user, forceRefresh: true)
        return makeSession(for: user, idToken: token)
    }

    func signInForDevelopment() async throws -> AuthSession {
        let user = try await manager.signInAnonymously()
        let token = try await manager.idToken(for: user, forceRefresh: true)
        return makeSession(for: user, idToken: token)
    }

    func signOut() async {
        do {
            try manager.signOut()
        } catch {
            // Keep sign-out fire-and-forget behavior.
        }
    }

    func refreshSession() async throws -> AuthSession {
        guard let user = manager.currentUser() else {
            throw AuthServiceError.missingSession
        }

        let token = try await manager.idToken(for: user, forceRefresh: true)
        return makeSession(for: user, idToken: token)
    }

    func deleteAccount() async throws {
        try await manager.deleteCurrentUser()
    }

    private func makeSession(for user: User, idToken: String) -> AuthSession {
        let createdAt = user.metadata.creationDate ?? Date()
        let account = UserAccount(
            id: user.uid,
            appleUserId: user.uid,
            email: user.email,
            createdAt: createdAt,
            subscriptionTier: .free,
            status: .active,
            displayName: user.displayName,
            photoURL: user.photoURL?.absoluteString
        )

        return AuthSession(
            accessToken: idToken,
            refreshToken: user.refreshToken ?? "firebase-refresh-token",
            expiresAt: Date().addingTimeInterval(60 * 60),
            user: account
        )
    }
}
