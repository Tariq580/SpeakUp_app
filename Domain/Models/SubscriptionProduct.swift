import Foundation

struct SubscriptionProduct: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let priceDisplay: String
    let billingPeriod: String
    let isTrialEligible: Bool
}
