import Foundation

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var progress: ProgressSnapshot = .empty
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    var recentSessions: [PracticeSession] {
        Array(progress.recentSessions.prefix(5))
    }

    func load(using store: SessionStoreProtocol) {
        isLoading = true
        defer { isLoading = false }

        do {
            progress = try store.progressSnapshot()
            errorMessage = nil
        } catch {
            progress = .empty
            errorMessage = "Could not load profile data right now. Please try again."
        }
    }

    func displayName(for user: UserAccount) -> String {
        if let displayName = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !displayName.isEmpty {
            return displayName
        }

        if let email = user.email?.trimmingCharacters(in: .whitespacesAndNewlines),
           !email.isEmpty,
           let localPart = email.split(separator: "@").first,
           !localPart.isEmpty {
            return String(localPart)
        }

        return "SpeakUp User"
    }

    func initials(for user: UserAccount) -> String {
        let source = displayName(for: user)
            .replacingOccurrences(of: ".", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let words = source.split(whereSeparator: { !$0.isLetter && !$0.isNumber })

        if words.count >= 2,
           let first = words[0].first,
           let second = words[1].first {
            return String([first, second]).uppercased()
        }

        if let firstWord = words.first {
            let prefix = firstWord.prefix(2)
            return String(prefix).uppercased()
        }

        return "SU"
    }

    func profileImageURL(for user: UserAccount) -> URL? {
        guard let photoURL = user.photoURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !photoURL.isEmpty,
              let url = URL(string: photoURL) else {
            return nil
        }

        return url
    }

    func averageScoreDisplay() -> String {
        guard progress.totalPractices > 0 else { return "--" }
        return String(format: "%.1f/10", progress.averageScore)
    }

    func totalPracticeTimeDisplay() -> String {
        guard progress.totalPracticeSeconds > 0 else { return "0s" }
        return AppFormatters.detailedDuration(progress.totalPracticeSeconds)
    }
}
