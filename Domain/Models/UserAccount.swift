import Foundation

struct UserAccount: Codable, Equatable {
    enum SubscriptionTier: String, Codable {
        case free
        case pro
    }

    enum Status: String, Codable {
        case active
        case suspended
        case deleted
    }

    let id: String
    let appleUserId: String
    let email: String?
    let createdAt: Date
    let subscriptionTier: SubscriptionTier
    let status: Status
    let displayName: String?
    let photoURL: String?

    init(
        id: String,
        appleUserId: String,
        email: String?,
        createdAt: Date,
        subscriptionTier: SubscriptionTier,
        status: Status,
        displayName: String? = nil,
        photoURL: String? = nil
    ) {
        self.id = id
        self.appleUserId = appleUserId
        self.email = email
        self.createdAt = createdAt
        self.subscriptionTier = subscriptionTier
        self.status = status
        self.displayName = displayName
        self.photoURL = photoURL
    }
}
