import Foundation

struct StreakCalculator {
    func currentStreak(from dates: [Date]) -> Int {
        let calendar = Calendar.current
        let normalized = Set(dates.map { calendar.startOfDay(for: $0) })
        guard !normalized.isEmpty else { return 0 }

        var streak = 0
        var day = calendar.startOfDay(for: Date())

        while normalized.contains(day) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }

        return streak
    }
}
