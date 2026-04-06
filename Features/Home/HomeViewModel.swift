import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var progress: ProgressSnapshot = .empty
    @Published var quickTopics: [Topic] = []
    @Published var weeklyGoal: Int = UserSettings.default.weeklyGoal
    @Published var errorMessage: String?
    @Published var isLoading = false

    var headline: String {
        if progress.totalPractices == 0 {
            return "Let's do your first practice!"
        }
        if progress.currentStreakDays > 0 {
            return "You are on a \(progress.currentStreakDays)-day streak."
        }
        return "Ready to practice?"
    }

    var activityHint: String {
        guard let mostRecent = progress.recentSessions.first else {
            return "Start with a quick 60-second topic to build momentum."
        }

        let calendar = Calendar.current
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: mostRecent.createdAt), to: calendar.startOfDay(for: Date())).day,
           days >= 3 {
            return "It has been a while. Practice today to rebuild your streak."
        }

        return AppFormatters.relativeDayMessage(from: mostRecent.createdAt)
    }

    var weeklyGoalSummary: String {
        "\(progress.weeklyPracticeCount)/\(max(weeklyGoal, 1)) this week"
    }

    var weeklyMinutesSummary: String {
        AppFormatters.conciseDuration(progress.weeklyPracticeSeconds)
    }

    var scoreTrendSummary: String {
        switch progress.scoreTrend.direction {
        case .up:
            return String(format: "Up +%.1f", progress.scoreTrend.delta)
        case .down:
            return String(format: "Down %.1f", progress.scoreTrend.delta)
        case .flat:
            return String(format: "Stable %.1f", progress.scoreTrend.recentAverage)
        case .insufficientData:
            return "Not enough data"
        }
    }

    var scoreTrendDetail: String {
        switch progress.scoreTrend.direction {
        case .up, .down, .flat:
            return String(
                format: "Recent %.1f vs previous %.1f",
                progress.scoreTrend.recentAverage,
                progress.scoreTrend.previousAverage
            )
        case .insufficientData:
            return "Keep practicing to see your progress!"
        }
    }

    func refresh(using environment: AppEnvironment) {
        isLoading = true
        defer { isLoading = false }

        do {
            progress = try environment.sessionStore.progressSnapshot()
            quickTopics = mixedQuickTopics(using: environment.topicService, limit: 6)
            weeklyGoal = environment.settingsStore.load().weeklyGoal
            errorMessage = nil
        } catch {
            errorMessage = "Could not load latest progress. Pull to refresh by reopening this tab."
        }
    }

    private func mixedQuickTopics(using topicService: TopicServiceProtocol, limit: Int) -> [Topic] {
        let cappedLimit = max(limit, 1)
        let focusCategories: [Topic.Category] = [.professional, .conversational, .creative]

        var categoryBuckets: [Topic.Category: [Topic]] = [:]
        for category in focusCategories {
            categoryBuckets[category] = topicService.topics(for: category)
        }

        var cursorByCategory = Dictionary(uniqueKeysWithValues: focusCategories.map { ($0, 0) })
        var selected: [Topic] = []

        while selected.count < cappedLimit {
            var addedInThisPass = false

            for category in focusCategories {
                guard let topics = categoryBuckets[category],
                      let cursor = cursorByCategory[category],
                      cursor < topics.count else {
                    continue
                }

                let candidate = topics[cursor]
                cursorByCategory[category] = cursor + 1

                if !selected.contains(candidate) {
                    selected.append(candidate)
                    addedInThisPass = true
                }

                if selected.count == cappedLimit {
                    break
                }
            }

            if !addedInThisPass {
                break
            }
        }

        if selected.count < cappedLimit {
            for topic in topicService.allTopics() where !selected.contains(topic) {
                selected.append(topic)
                if selected.count == cappedLimit {
                    break
                }
            }
        }

        return selected
    }
}
