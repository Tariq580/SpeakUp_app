import Foundation

protocol SubscriptionServiceProtocol {
    func fetchProducts() async throws -> [SubscriptionProduct]
    func purchase(productId: String) async throws -> EntitlementState
    func restorePurchases() async throws -> EntitlementState
    func currentEntitlement() async throws -> EntitlementState
}
