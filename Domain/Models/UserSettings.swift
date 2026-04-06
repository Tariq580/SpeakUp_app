import Foundation

struct UserSettings: Codable, Equatable {
    enum FeedbackLevel: String, Codable, CaseIterable {
        case simple
        case detailed
    }

    var dailyReminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int
    var weeklyGoal: Int
    var maxRecordingLengthSec: Int
    var feedbackDetailLevel: FeedbackLevel

    static let `default` = UserSettings(
        dailyReminderEnabled: false,
        reminderHour: 19,
        reminderMinute: 0,
        weeklyGoal: 3,
        maxRecordingLengthSec: 180,
        feedbackDetailLevel: .detailed
    )
}
