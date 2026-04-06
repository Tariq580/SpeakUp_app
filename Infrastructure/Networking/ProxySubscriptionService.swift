import Foundation

@MainActor
final class ProxySubscriptionService: SubscriptionServiceProtocol {
    private let subscriptionManager: SubscriptionManager

    init(subscriptionManager: SubscriptionManager) {
        self.subscriptionManager = subscriptionManager
    }

    func fetchProducts() async throws -> [SubscriptionProduct] {
        await subscriptionManager.loadProduct()
        guard let product = subscriptionManager.product else {
            return []
        }

        return [
            SubscriptionProduct(
                id: product.id,
                title: product.displayName,
                priceDisplay: product.displayPrice,
                billingPeriod: "month",
                isTrialEligible: false
            )
        ]
    }

    func purchase(productId: String) async throws -> EntitlementState {
        guard productId == SubscriptionManager.productID else {
            throw SubscriptionManagerError.productUnavailable
        }
        return try await subscriptionManager.purchaseMonthly()
    }

    func restorePurchases() async throws -> EntitlementState {
        try await subscriptionManager.restorePurchases()
    }

    func currentEntitlement() async throws -> EntitlementState {
        await subscriptionManager.refreshEntitlements()
    }
}
