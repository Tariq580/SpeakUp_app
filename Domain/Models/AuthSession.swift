import Foundation

struct AuthSession: Codable, Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let user: UserAccount

    var isExpired: Bool {
        expiresAt <= Date()
    }
}
