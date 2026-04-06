import Foundation

protocol ReminderServiceProtocol {
    func requestPermission() async -> Bool
    func scheduleDailyReminder(hour: Int, minute: Int) async throws
    func cancelDailyReminder() async
}
