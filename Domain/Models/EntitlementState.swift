import Foundation

struct EntitlementState: Codable, Equatable {
    enum Source: String, Codable {
        case appStore
        case revenueCat
        case backend
        case local
    }

    let isActive: Bool
    let planId: String?
    let expiresAt: Date?
    let gracePeriod: Bool
    let source: Source

    static let inactive = EntitlementState(
        isActive: false,
        planId: nil,
        expiresAt: nil,
        gracePeriod: false,
        source: .local
    )
}
