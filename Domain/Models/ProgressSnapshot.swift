import Foundation

struct ProgressSnapshot: Equatable {
    struct DailyActivity: Identifiable, Equatable {
        let date: Date
        let practiceCount: Int
        let averageScore: Double?

        var id: Date { date }
    }

    struct ScoreTrend: Equatable {
        enum Direction: Equatable {
            case up
            case down
            case flat
            case insufficientData
        }

        let direction: Direction
        let delta: Double
        let recentAverage: Double
        let previousAverage: Double

        static let empty = ScoreTrend(direction: .insufficientData, delta: 0, recentAverage: 0, previousAverage: 0)
    }

    let totalPractices: Int
    let averageScore: Double
    let totalPracticeSeconds: Double
    let currentStreakDays: Int
    let recentSessions: [PracticeSession]

    let weeklyPracticeCount: Int
    let weeklyPracticeSeconds: Double
    let weeklyActivity: [DailyActivity]
    let scoreTrend: ScoreTrend

    static let empty = ProgressSnapshot(
        totalPractices: 0,
        averageScore: 0,
        totalPracticeSeconds: 0,
        currentStreakDays: 0,
        recentSessions: [],
        weeklyPracticeCount: 0,
        weeklyPracticeSeconds: 0,
        weeklyActivity: [],
        scoreTrend: .empty
    )
}
