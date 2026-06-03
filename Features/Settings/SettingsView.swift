import SwiftUI

@available(*, deprecated, message: "Settings has been moved into ProfileView.")
struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController
    @StateObject private var viewModel = SettingsViewModel()

    @State private var showDeleteAllConfirmation = false
    @State private var showDeleteAccountConfirmation = false
    @State private var dataActionErrorMessage: String?
    @State private var exportURL: URL?
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Practice Goals") {
                    Toggle("Daily practice reminder", isOn: $viewModel.settings.dailyReminderEnabled)
                    Stepper("Weekly goal: \(viewModel.settings.weeklyGoal)", value: $viewModel.settings.weeklyGoal, in: 1...14)

                    HStack {
                        Text("Reminder time")
                        Spacer()
                        Text(String(format: "%02d:%02d", viewModel.settings.reminderHour, viewModel.settings.reminderMinute))
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Button("-15m") {
                            adjustReminder(by: -15)
                        }
                        Spacer()
                        Button("+15m") {
                            adjustReminder(by: 15)
                        }
                    }
                }

                Section("Recording") {
                    Stepper(
                        "Max recording length: \(viewModel.settings.maxRecordingLengthSec / 60) min",
                        value: $viewModel.settings.maxRecordingLengthSec,
                        in: 60...180,
                        step: 60
                    )
                }

                Section("Analysis") {
                    Picker("Feedback detail", selection: $viewModel.settings.feedbackDetailLevel) {
                        ForEach(UserSettings.FeedbackLevel.allCases, id: \.self) { level in
                            Text(level.rawValue.capitalized).tag(level)
                        }
                    }
                }

                Section("Subscription") {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(sessionController.hasActiveSubscription ? "Active" : "Inactive")
                            .foregroundStyle(sessionController.hasActiveSubscription ? AppTheme.Colors.success : AppTheme.Colors.warning)
                    }

                    Button("View Plans") {
                        showPaywall = true
                    }

                    Button("Restore Purchases") {
                        Task {
                            await sessionController.restorePurchases()
                        }
                    }
                }

                Section("Account") {
                    if let session = sessionController.authSession {
                        Text("User ID: \(session.user.id)")
                        if let email = session.user.email {
                            Text("Email: \(email)")
                        }
                        Text("Member since: \(AppFormatters.sessionDate.string(from: session.user.createdAt))")
                    }

                    Button("Sign Out") {
                        Task {
                            await sessionController.signOut()
                        }
                    }

                    Button("Delete Account", role: .destructive) {
                        showDeleteAccountConfirmation = true
                    }
                }

                Section("Cloud Sync") {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(sessionController.cloudSyncStatusLabel)
                            .foregroundStyle(cloudSyncTintColor)
                    }

                    if let lastSync = sessionController.lastCloudSyncAt {
                        Text("Last successful sync: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let syncError = sessionController.cloudSyncErrorMessage {
                        Text(syncError)
                            .font(.footnote)
                            .foregroundStyle(AppTheme.Colors.warning)
                    }

                    Button(sessionController.isSyncingCloud ? "Syncing..." : "Retry Cloud Sync") {
                        Task {
                            await sessionController.retryCloudSync()
                        }
                    }
                    .disabled(sessionController.isSyncingCloud || sessionController.authSession == nil)
                }

                Section("Data") {
                    Button("Save Settings") {
                        saveAndApplySettings()
                    }

                    Button("Export My Data") {
                        Task {
                            exportURL = await sessionController.exportUserData()
                        }
                    }

                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Share Export File", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button("Delete All Recordings", role: .destructive) {
                        showDeleteAllConfirmation = true
                    }
                    Text("This permanently removes all saved recordings and history.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("About") {
                    if let privacyURL = environment.config.privacyPolicyURL {
                        Link("Privacy Policy", destination: privacyURL)
                    }
                    if let termsURL = environment.config.termsURL {
                        Link("Terms of Service", destination: termsURL)
                    }
                    if let supportURL = environment.config.supportURL {
                        Link("Support", destination: supportURL)
                    }

                    Text("Version 1.0.1")
                        .foregroundStyle(.secondary)
                }

#if DEBUG
                Section("Debug (Dev Only)") {
                    NavigationLink("Open Debug Test Mode") {
                        DebugTestModeView(scenarioStore: environment.debugScenarioStore)
                    }

                    DebugScenarioStatusRow(scenarioStore: environment.debugScenarioStore)
                }
#endif
            }
            .navigationTitle("Settings")
            .onAppear {
                viewModel.load(using: environment.settingsStore)
            }
            .onChange(of: viewModel.settings) { _ in
                saveAndApplySettings()
            }
            .fullScreenCover(isPresented: $showPaywall) {
                PaywallView()
            }
            .confirmationDialog("Delete all recordings?", isPresented: $showDeleteAllConfirmation) {
                Button("Delete All", role: .destructive) {
                    deleteAllRecordings()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This action cannot be undone.")
            }
            .confirmationDialog("Delete account?", isPresented: $showDeleteAccountConfirmation) {
                Button("Delete Account", role: .destructive) {
                    Task {
                        await sessionController.deleteAccountAndData()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes your account and cloud data permanently.")
            }
            .alert("Data Action Error", isPresented: Binding(get: { dataActionErrorMessage != nil }, set: { _ in dataActionErrorMessage = nil })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(dataActionErrorMessage ?? "")
            }
        }
    }

    private var cloudSyncTintColor: Color {
        if sessionController.isSyncingCloud {
            return AppTheme.Colors.primary
        }
        if sessionController.cloudSyncErrorMessage != nil {
            return AppTheme.Colors.warning
        }
        if sessionController.lastCloudSyncAt != nil {
            return AppTheme.Colors.success
        }
        return .secondary
    }

    private func deleteAllRecordings() {
        do {
            try environment.sessionStore.clearAll()
        } catch {
            dataActionErrorMessage = "Could not delete recordings right now. Please try again."
        }
    }

    private func saveAndApplySettings() {
        viewModel.save(using: environment.settingsStore)
        viewModel.applyReminder(using: environment.reminderService)
    }

    private func adjustReminder(by minutes: Int) {
        var total = viewModel.settings.reminderHour * 60 + viewModel.settings.reminderMinute + minutes
        if total < 0 { total += 24 * 60 }
        if total >= 24 * 60 { total -= 24 * 60 }
        viewModel.settings.reminderHour = total / 60
        viewModel.settings.reminderMinute = total % 60
    }
}

#if DEBUG
private struct DebugScenarioStatusRow: View {
    @ObservedObject var scenarioStore: DebugScenarioStore

    var body: some View {
        if scenarioStore.activeScenario != .none {
            Text("Active scenario: \(scenarioStore.activeScenario.title)")
                .font(.footnote)
                .foregroundStyle(.orange)
        } else if let last = scenarioStore.lastTriggeredScenario {
            Text("Last triggered (auto-cleared): \(last.title)")
                .font(.footnote)
                .foregroundStyle(.green)
        } else {
            Text("No active simulation")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DebugTestModeView: View {
    @ObservedObject var scenarioStore: DebugScenarioStore

    var body: some View {
        List {
            Section("Current") {
                Text(scenarioStore.activeScenario == .none ? "No active simulation" : scenarioStore.activeScenario.title)
                    .foregroundStyle(scenarioStore.activeScenario == .none ? Color.secondary : Color.orange)

                if scenarioStore.activeScenario != .none {
                    Text("\(scenarioStore.activeScenario.detail)\nTarget: \(scenarioStore.activeScenario.targetLabel)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let last = scenarioStore.lastTriggeredScenario {
                    Text("Last triggered (auto-cleared): \(last.title)")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }

                Button("Clear Scenario", role: .destructive) {
                    scenarioStore.clear()
                }
                .disabled(scenarioStore.activeScenario == .none)
            }

            Section("Simulate Failure") {
                ForEach(DebugFailureScenario.selectableCases) { scenario in
                    Button {
                        scenarioStore.activate(scenario)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(scenario.title)
                            Text("\(scenario.detail)\nTarget: \(scenario.targetLabel)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("How To Use") {
                Text("1. Select one scenario.")
                Text("2. Run a recording and process it, or open a non-analyzed result and tap Retry Processing.")
                Text("3. Scenario auto-clears immediately when that matching API operation is hit.")
            }
        }
        .navigationTitle("Debug Test Mode")
    }
}
#endif
