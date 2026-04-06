import Foundation
import UserNotifications

final class LocalReminderService: ReminderServiceProtocol {
    private let center = UNUserNotificationCenter.current()

    func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func scheduleDailyReminder(hour: Int, minute: Int) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Time to practice"
        content.body = "Take 2 minutes to strengthen your speaking confidence."
        content.sound = .default

        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(identifier: "daily-practice", content: content, trigger: trigger)

        center.removePendingNotificationRequests(withIdentifiers: ["daily-practice"])
        try await center.add(request)
    }

    func cancelDailyReminder() async {
        center.removePendingNotificationRequests(withIdentifiers: ["daily-practice"])
    }
}
