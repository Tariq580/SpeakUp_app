import Foundation

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var settings: UserSettings = .default

    func load(using store: UserSettingsStore) {
        settings = store.load()
    }

    func save(using store: UserSettingsStore) {
        store.save(settings)
    }

    func applyReminder(using service: ReminderServiceProtocol) {
        Task {
            if settings.dailyReminderEnabled {
                let granted = await service.requestPermission()
                guard granted else { return }
                try? await service.scheduleDailyReminder(hour: settings.reminderHour, minute: settings.reminderMinute)
            } else {
                await service.cancelDailyReminder()
            }
        }
    }
}
