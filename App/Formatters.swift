import Foundation

enum AppFormatters {
    static let sessionDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func mmss(_ time: TimeInterval) -> String {
        let total = Int(time)
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func conciseDuration(_ time: TimeInterval) -> String {
        let total = Int(time)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(seconds)s"
    }

    static func durationMinutesLabel(_ time: TimeInterval) -> String {
        let totalMinutes = max(Int(round(time / 60)), 1)
        return "\(totalMinutes) min"
    }

    static func detailedDuration(_ time: TimeInterval) -> String {
        let total = max(Int(time), 0)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60

        if hours > 0 {
            return seconds > 0 ? "\(hours)h \(minutes)m \(seconds)s" : "\(hours)h \(minutes)m"
        }
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(seconds)s"
    }

    static func wpm(wordCount: Int, durationSec: TimeInterval) -> Int {
        guard wordCount > 0, durationSec > 0 else { return 0 }
        return Int(round(Double(wordCount) / (durationSec / 60)))
    }

    static func relativeDayMessage(from date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "You practiced today."
        }
        if calendar.isDateInYesterday(date) {
            return "You practiced yesterday."
        }

        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: Date())).day ?? 0
        return "Last practice was \(max(days, 0)) day(s) ago."
    }

    static func monthYear(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        return formatter.string(from: date)
    }
}
