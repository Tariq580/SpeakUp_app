import CoreData
import Foundation
import StoreKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class AppEnvironment: ObservableObject {
    let recordingService: LocalRecordingService
    let topicService: TopicServiceProtocol
    let sessionStore: SessionStoreProtocol
    let transcriptionService: TranscriptionServiceProtocol
    let analysisService: AnalysisServiceProtocol
    let detailedInsightsService: DetailedInsightsServiceProtocol
    let reminderService: ReminderServiceProtocol
    let settingsStore: UserSettingsStore
    let debugScenarioStore: DebugScenarioStore

    let authService: AuthServiceProtocol
    let cloudSessionStore: CloudSessionStoreProtocol
    let subscriptionService: SubscriptionServiceProtocol
    let complianceService: ComplianceServiceProtocol
    let subscriptionManager: SubscriptionManager
    let sessionController: AppSessionController

    let config: AppConfig

    init(
        recordingService: LocalRecordingService,
        topicService: TopicServiceProtocol,
        sessionStore: SessionStoreProtocol,
        transcriptionService: TranscriptionServiceProtocol,
        analysisService: AnalysisServiceProtocol,
        detailedInsightsService: DetailedInsightsServiceProtocol,
        reminderService: ReminderServiceProtocol,
        settingsStore: UserSettingsStore,
        debugScenarioStore: DebugScenarioStore,
        authService: AuthServiceProtocol,
        cloudSessionStore: CloudSessionStoreProtocol,
        subscriptionService: SubscriptionServiceProtocol,
        complianceService: ComplianceServiceProtocol,
        subscriptionManager: SubscriptionManager,
        sessionController: AppSessionController,
        config: AppConfig
    ) {
        self.recordingService = recordingService
        self.topicService = topicService
        self.sessionStore = sessionStore
        self.transcriptionService = transcriptionService
        self.analysisService = analysisService
        self.detailedInsightsService = detailedInsightsService
        self.reminderService = reminderService
        self.settingsStore = settingsStore
        self.debugScenarioStore = debugScenarioStore
        self.authService = authService
        self.cloudSessionStore = cloudSessionStore
        self.subscriptionService = subscriptionService
        self.complianceService = complianceService
        self.subscriptionManager = subscriptionManager
        self.sessionController = sessionController
        self.config = config
    }

    static func live() -> AppEnvironment {
        let persistence = PersistenceController.shared
        let context: NSManagedObjectContext = persistence.container.viewContext

        let localSessionStore = CoreDataSessionStore(context: context)
        let settingsStore = UserSettingsStore()
        let topicService = LocalTopicService()
        let recordingService = LocalRecordingService()
        let config = AppConfig.load()
        let debugScenarioStore = DebugScenarioStore()
        let subscriptionManager = SubscriptionManager()
        let subscriptionService = ProxySubscriptionService(subscriptionManager: subscriptionManager)

        let authService: AuthServiceProtocol
        let cloudSessionStore: CloudSessionStoreProtocol
        let baseTranscription: TranscriptionServiceProtocol
        let baseAnalysis: AnalysisServiceProtocol
        let detailedInsightsService: DetailedInsightsServiceProtocol
        let complianceService: ComplianceServiceProtocol

        if config.useMockServices {
            authService = MockAuthService()
            cloudSessionStore = MockCloudSessionStore()
            baseTranscription = MockTranscriptionService()
            baseAnalysis = MockAnalysisService()
            detailedInsightsService = MockDetailedInsightsService()
            complianceService = LocalComplianceService(localSessionStore: localSessionStore, settingsStore: settingsStore)
        } else {
            let authenticationManager = AuthenticationManager()
            authService = FirebaseAuthService(manager: authenticationManager)
            complianceService = LocalComplianceService(localSessionStore: localSessionStore, settingsStore: settingsStore)

            if let analyzePracticeURL = config.analyzePracticeURL {
                let backendService = BackendService(
                    analyzePracticeURL: analyzePracticeURL,
                    detailedInsightsURL: config.detailedInsightsURL
                )
                baseTranscription = backendService
                baseAnalysis = backendService
                detailedInsightsService = config.detailedInsightsURL == nil ? MockDetailedInsightsService() : backendService
            } else {
                baseTranscription = MockTranscriptionService()
                baseAnalysis = MockAnalysisService()
                detailedInsightsService = MockDetailedInsightsService()
            }

            #if canImport(FirebaseFirestore) && canImport(FirebaseStorage)
            cloudSessionStore = FirebaseCloudSessionStore(authenticationManager: authenticationManager)
            #else
            cloudSessionStore = MockCloudSessionStore()
            #endif
        }

        let syncedStore = SyncedSessionStore(
            localStore: localSessionStore,
            cloudStore: cloudSessionStore,
            canSync: { authService.currentSession() != nil }
        )

        let transcription = DebugTranscriptionService(base: baseTranscription, scenarioStore: debugScenarioStore)
        let analysis = DebugAnalysisService(base: baseAnalysis, scenarioStore: debugScenarioStore)

        let sessionController = AppSessionController(
            authService: authService,
            subscriptionService: subscriptionService,
            complianceService: complianceService,
            localSessionStore: syncedStore,
            cloudBootstrapper: syncedStore
        )

        return AppEnvironment(
            recordingService: recordingService,
            topicService: topicService,
            sessionStore: syncedStore,
            transcriptionService: transcription,
            analysisService: analysis,
            detailedInsightsService: detailedInsightsService,
            reminderService: LocalReminderService(),
            settingsStore: settingsStore,
            debugScenarioStore: debugScenarioStore,
            authService: authService,
            cloudSessionStore: cloudSessionStore,
            subscriptionService: subscriptionService,
            complianceService: complianceService,
            subscriptionManager: subscriptionManager,
            sessionController: sessionController,
            config: config
        )
    }
}

enum SubscriptionManagerError: LocalizedError {
    case productUnavailable
    case userCancelled
    case pending
    case verificationFailed(String)
    case purchaseFailed(String)

    var errorDescription: String? {
        switch self {
        case .productUnavailable:
            return "The monthly plan is unavailable right now. Please try again shortly."
        case .userCancelled:
            return "Purchase cancelled."
        case .pending:
            return "Your purchase is pending approval."
        case .verificationFailed(let message):
            return message
        case .purchaseFailed(let message):
            return message
        }
    }
}

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
private struct FirestoreSubscriptionRecord {
    let isSubscribed: Bool
    let productId: String?
    let purchaseDate: Date?
}

private struct FirestoreSubscriptionStore {
    private let db = Firestore.firestore()

    func fetch(userID: String) async throws -> FirestoreSubscriptionRecord {
        let snapshot = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
            db.collection("users").document(userID).getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let snapshot else {
                    continuation.resume(throwing: NSError(domain: "FirestoreSubscriptionStore", code: -1, userInfo: [NSLocalizedDescriptionKey: "Missing subscription snapshot."]))
                    return
                }

                continuation.resume(returning: snapshot)
            }
        }

        let data = snapshot.data() ?? [:]
        return FirestoreSubscriptionRecord(
            isSubscribed: data["isSubscribed"] as? Bool ?? false,
            productId: data["subscriptionProductId"] as? String,
            purchaseDate: (data["subscriptionPurchaseDate"] as? Timestamp)?.dateValue()
        )
    }

    func markSubscribed(userID: String, productId: String, purchaseDate: Date) async throws {
        let existingRecord = try? await fetch(userID: userID)
        let canonicalPurchaseDate = existingRecord?.purchaseDate.map { min($0, purchaseDate) } ?? purchaseDate
        let payload: [String: Any] = [
            "isSubscribed": true,
            "subscriptionProductId": productId,
            "subscriptionPurchaseDate": Timestamp(date: canonicalPurchaseDate),
            "updatedAtMs": Date().timeIntervalSince1970 * 1000
        ]

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            db.collection("users").document(userID).setData(payload, merge: true) { error in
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
final class SubscriptionManager: ObservableObject {
    static let productID = "com.speakup.monthly"
    static let isSubscribedKey = "isSubscribed"
    static let completedSessionCountKey = "completedSessionCount"

    @Published private(set) var product: Product?
    @Published private(set) var isSubscribed: Bool
    @Published private(set) var completedSessionCount: Int
    @Published private(set) var isLoadingProduct = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published var transientMessage: String?

    private let defaults: UserDefaults
    private var updatesTask: Task<Void, Never>?
    #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
    private let firestoreStore = FirestoreSubscriptionStore()
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isSubscribed = defaults.bool(forKey: Self.isSubscribedKey)
        self.completedSessionCount = defaults.integer(forKey: Self.completedSessionCountKey)
        updatesTask = listenForTransactions()

        Task {
            await loadProduct()
            _ = await refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    var canStartPractice: Bool {
        isSubscribed || completedSessionCount < 1
    }

    func loadProduct() async {
        guard product == nil, !isLoadingProduct else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }

        do {
            let products = try await Product.products(for: [Self.productID])
            product = products.first
        } catch {
            product = nil
        }
    }

    func refreshEntitlements() async -> EntitlementState {
        var activeEntitlement = EntitlementState.inactive
        var latestPurchaseDate: Date?

        do {
            for await result in Transaction.currentEntitlements {
                let transaction = try verify(result)
                guard transaction.productID == Self.productID,
                      transaction.revocationDate == nil else {
                    continue
                }

                activeEntitlement = EntitlementState(
                    isActive: true,
                    planId: transaction.productID,
                    expiresAt: transaction.expirationDate,
                    gracePeriod: false,
                    source: .appStore
                )
                latestPurchaseDate = transaction.originalPurchaseDate
                break
            }
        } catch {
            activeEntitlement = .inactive
        }

        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        if let userID = Auth.auth().currentUser?.uid {
            if activeEntitlement.isActive {
                do {
                    try await firestoreStore.markSubscribed(
                        userID: userID,
                        productId: activeEntitlement.planId ?? Self.productID,
                        purchaseDate: latestPurchaseDate ?? Date()
                    )
                } catch {
                    transientMessage = error.localizedDescription
                }
            } else {
                do {
                    let firestoreRecord = try await firestoreStore.fetch(userID: userID)
                    if firestoreRecord.isSubscribed {
                        activeEntitlement = EntitlementState(
                            isActive: true,
                            planId: firestoreRecord.productId ?? Self.productID,
                            expiresAt: nil,
                            gracePeriod: false,
                            source: .backend
                        )
                    }
                } catch {
                    transientMessage = error.localizedDescription
                }
            }
        }
        #endif

        persist(entitlement: activeEntitlement)
        return activeEntitlement
    }

    func purchaseMonthly() async throws -> EntitlementState {
        if product == nil {
            await loadProduct()
        }

        guard let product else {
            throw SubscriptionManagerError.productUnavailable
        }

        isPurchasing = true
        defer { isPurchasing = false }

        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            let transaction = try verify(verification)
            await transaction.finish()
            return await refreshEntitlements()
        case .userCancelled:
            throw SubscriptionManagerError.userCancelled
        case .pending:
            throw SubscriptionManagerError.pending
        @unknown default:
            throw SubscriptionManagerError.purchaseFailed("Purchase could not be completed.")
        }
    }

    func restorePurchases() async throws -> EntitlementState {
        isRestoring = true
        defer { isRestoring = false }

        try await AppStore.sync()
        return await refreshEntitlements()
    }

    func consumeFreeSessionIfNeeded(for session: PracticeSession) {
        guard session.status == .analyzed,
              !isSubscribed,
              completedSessionCount < 1 else {
            return
        }

        completedSessionCount = 1
        defaults.set(completedSessionCount, forKey: Self.completedSessionCountKey)
    }

    func resetFreeSession() {
        completedSessionCount = 0
        defaults.set(0, forKey: Self.completedSessionCountKey)
    }

    func simulateSubscribed() {
        persist(entitlement: EntitlementState(
            isActive: true,
            planId: Self.productID,
            expiresAt: Date().addingTimeInterval(60 * 60 * 24 * 30),
            gracePeriod: false,
            source: .local
        ))
    }

    func simulateNotSubscribed() {
        persist(entitlement: .inactive)
    }

    func resetEverything() {
        resetFreeSession()
        simulateNotSubscribed()
    }

    private func persist(entitlement: EntitlementState) {
        isSubscribed = entitlement.isActive
        defaults.set(entitlement.isActive, forKey: Self.isSubscribedKey)
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task(priority: .background) {
            for await update in Transaction.updates {
                do {
                    let transaction = try self.verify(update)
                    await transaction.finish()
                    _ = await self.refreshEntitlements()
                } catch {
                    await MainActor.run {
                        self.transientMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    private func verify<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):
            return safe
        case .unverified(_, let error):
            throw SubscriptionManagerError.verificationFailed(error.localizedDescription)
        }
    }
}
