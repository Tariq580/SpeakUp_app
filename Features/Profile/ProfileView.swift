import SwiftUI
import UIKit

struct ProfileView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController
    @EnvironmentObject private var subscriptionManager: SubscriptionManager

    @StateObject private var viewModel = ProfileViewModel()
    @StateObject private var settingsViewModel = SettingsViewModel()

    @State private var showDeleteAllConfirmation = false
    @State private var showDeleteAccountConfirmation = false
    @State private var showDeleteAccountFinalConfirmation = false
    @State private var showFeedbackDetailPicker = false
    @State private var dataActionErrorMessage: String?
    @State private var exportURL: URL?
    @State private var showPaywall = false

    private let onViewAllHistory: () -> Void

    init(onViewAllHistory: @escaping () -> Void = {}) {
        self.onViewAllHistory = onViewAllHistory
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    profileHeaderCard

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your Stats")
                            .font(.title3.bold())
                            .foregroundStyle(.secondary)

                        StatCard(
                            title: "Total recordings",
                            value: "\(viewModel.progress.totalPractices)",
                            icon: "waveform",
                            color: AppTheme.Colors.brandYellow
                        )

                        StatCard(
                            title: "Total practice time",
                            value: viewModel.totalPracticeTimeDisplay(),
                            icon: "clock",
                            color: AppTheme.Colors.brandYellow
                        )

                        StatCard(
                            title: "Average score",
                            value: viewModel.averageScoreDisplay(),
                            icon: "chart.bar.fill",
                            color: AppTheme.Colors.brandYellow
                        )

                        StatCard(
                            title: "Current streak",
                            value: "\(viewModel.progress.currentStreakDays) day(s)",
                            icon: "flame.fill",
                            color: AppTheme.Colors.brandYellow
                        )
                    }

                    recentPracticeCard
                    preferencesCard
                    subscriptionCard
                    accountCard
                    cloudSyncCard
                    dataCard
                    aboutCard

                }
                .padding()
            }
            .background(AppTheme.Colors.background)
            .navigationTitle("Profile")
            .onAppear {
                settingsViewModel.load(using: environment.settingsStore)
                viewModel.load(using: environment.sessionStore)
            }
            .onChange(of: settingsViewModel.settings) { _ in
                saveAndApplySettings()
            }
            .fullScreenCover(isPresented: $showPaywall) {
                PaywallView(isDismissible: true)
            }
            .confirmationDialog("Delete all recordings?", isPresented: $showDeleteAllConfirmation) {
                Button("Delete All", role: .destructive) {
                    deleteAllRecordings()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This action cannot be undone.")
            }
            .confirmationDialog("Choose feedback detail", isPresented: $showFeedbackDetailPicker) {
                ForEach(UserSettings.FeedbackLevel.allCases, id: \.self) { level in
                    Button(level.rawValue.capitalized) {
                        settingsViewModel.settings.feedbackDetailLevel = level
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Delete account?", isPresented: $showDeleteAccountConfirmation) {
                Button("Continue", role: .destructive) {
                    showDeleteAccountFinalConfirmation = true
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove your account access and start permanent deletion.")
            }
            .alert("Delete account permanently?", isPresented: $showDeleteAccountFinalConfirmation) {
                Button("Delete Account", role: .destructive) {
                    Task {
                        await sessionController.deleteAccountAndData()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This is permanent and cannot be undone.")
            }
            .alert("Data Action Error", isPresented: Binding(get: { dataActionErrorMessage != nil }, set: { _ in dataActionErrorMessage = nil })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(dataActionErrorMessage ?? "")
            }
        }
    }

    private var profileHeaderCard: some View {
        Group {
            if let session = sessionController.authSession {
                HStack(spacing: 14) {
                    profileAvatar(for: session.user)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.displayName(for: session.user))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                            .lineLimit(2)

                        Text(session.user.email ?? "No email available")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text("Member since \(AppFormatters.monthYear(session.user.createdAt))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.white)
                )
            }
        }
    }

    private var recentPracticeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent Practice")
                .font(.title3.bold())
                .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                if viewModel.recentSessions.isEmpty {
                    Text("No sessions yet. Start your first practice from Home.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                } else {
                    ForEach(viewModel.recentSessions) { session in
                        NavigationLink(destination: ResultsView(session: session)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(session.topicTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                    .foregroundStyle(AppTheme.Colors.textPrimary)

                                Text(AppFormatters.sessionDate.string(from: session.createdAt))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 8) {
                                    Text("\(AppFormatters.conciseDuration(session.durationSec)) • \(session.wordCount) words")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    Spacer()

                                    if let score = session.analysis?.overallScore {
                                        ScoreBadge(score: score)
                                    }
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)

                        Divider()
                    }
                }

                Button("View All History") {
                    AppHaptics.tap()
                    onViewAllHistory()
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.Colors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "Preferences", systemIcon: "slider.horizontal.3")

            VStack(spacing: 14) {
                HStack {
                    Text("Daily practice reminder")
                    Spacer()
                    Toggle("", isOn: $settingsViewModel.settings.dailyReminderEnabled)
                        .labelsHidden()
                        .tint(AppTheme.Colors.brandYellow)
                }

                Divider()

                HStack {
                    Text("Weekly goal")
                    Spacer()
                    HStack(spacing: 8) {
                        BrandPillButton(title: "-") {
                            settingsViewModel.settings.weeklyGoal = max(1, settingsViewModel.settings.weeklyGoal - 1)
                        }
                        Text("\(settingsViewModel.settings.weeklyGoal)")
                            .font(.headline)
                        BrandPillButton(title: "+") {
                            settingsViewModel.settings.weeklyGoal = min(14, settingsViewModel.settings.weeklyGoal + 1)
                        }
                    }
                }

                Divider()

                HStack(alignment: .center) {
                    Text("Reminder time")
                    Spacer()
                    DatePicker(
                        "Reminder time",
                        selection: reminderTimeBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .disabled(!settingsViewModel.settings.dailyReminderEnabled)
                }

                Divider()

                HStack {
                    Text("Max recording length")
                    Spacer()
                    HStack(spacing: 8) {
                        BrandPillButton(title: "-") {
                            settingsViewModel.settings.maxRecordingLengthSec = max(60, settingsViewModel.settings.maxRecordingLengthSec - 60)
                        }
                        Text(AppFormatters.durationMinutesLabel(TimeInterval(settingsViewModel.settings.maxRecordingLengthSec)))
                            .font(.headline)
                        BrandPillButton(title: "+") {
                            settingsViewModel.settings.maxRecordingLengthSec = min(180, settingsViewModel.settings.maxRecordingLengthSec + 60)
                        }
                    }
                }

                Divider()

                HStack {
                    Text("Feedback detail")
                    Spacer()
                    Button {
                        showFeedbackDetailPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Text(settingsViewModel.settings.feedbackDetailLevel.rawValue.capitalized)
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                        }
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(AppTheme.Colors.brandYellowSoft)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var subscriptionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "Subscription", systemIcon: "creditcard.fill")

            VStack(spacing: 12) {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(subscriptionManager.isSubscribed ? "Active" : "Inactive")
                        .foregroundStyle(subscriptionManager.isSubscribed ? AppTheme.Colors.success : AppTheme.Colors.warning)
                        .font(.headline)
                }

                Divider()

                Button("View Plans") {
                    showPaywall = true
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)

                Divider()

                Button("Restore Purchases") {
                    Task {
                        _ = await sessionController.restorePurchases()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "Account", systemIcon: "person.crop.circle")

            VStack(spacing: 12) {
                if let session = sessionController.authSession,
                   let email = session.user.email {
                    HStack {
                        Text("Email")
                        Spacer()
                        Text(email)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Divider()

                    Button("Copy ID") {
                        UIPasteboard.general.string = session.user.id
                        AppHaptics.tap()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(AppTheme.Colors.textPrimary)

                    Divider()
                }

                Button("Sign Out") {
                    Task {
                        await sessionController.signOut()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)

                Divider()

                Button("Delete Account", role: .destructive) {
                    showDeleteAccountConfirmation = true
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var cloudSyncCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "Cloud Sync", systemIcon: "icloud.fill")

            VStack(spacing: 12) {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(sessionController.cloudSyncStatusLabel)
                        .foregroundStyle(cloudSyncTintColor)
                        .font(.headline)
                }

                Text("Syncs recording metadata, transcript, analysis, and settings across your account.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let lastSync = sessionController.lastCloudSyncAt {
                    Divider()
                    Text("Last successful sync: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let syncError = sessionController.cloudSyncErrorMessage {
                    Divider()
                    Text(syncError)
                        .font(.footnote)
                        .foregroundStyle(AppTheme.Colors.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()

                Button(sessionController.isSyncingCloud ? "Syncing..." : "Retry Cloud Sync") {
                    Task {
                        await sessionController.retryCloudSync()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)
                .disabled(sessionController.isSyncingCloud || sessionController.authSession == nil)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "Data", systemIcon: "externaldrive.fill")

            VStack(spacing: 12) {
                Button("Save Settings") {
                    saveAndApplySettings()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)

                Divider()

                Button("Export My Data") {
                    Task {
                        exportURL = await sessionController.exportUserData()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(AppTheme.Colors.textPrimary)

                if let exportURL {
                    Divider()
                    ShareLink(item: exportURL) {
                        Label("Share Export File", systemImage: "square.and.arrow.up")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(AppTheme.Colors.textPrimary)
                }

                Divider()

                Button("Delete All Recordings", role: .destructive) {
                    showDeleteAllConfirmation = true
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("This permanently removes all saved recordings and history.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrandSectionHeader(title: "About", systemIcon: "info.circle.fill")

            VStack(spacing: 12) {
                if let privacyURL = environment.config.privacyPolicyURL {
                    Link("Privacy Policy", destination: privacyURL)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                    Divider()
                }
                if let termsURL = environment.config.termsURL {
                    Link("Terms of Service", destination: termsURL)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                    Divider()
                }
                if let supportURL = environment.config.supportURL {
                    Link("Support", destination: supportURL)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                    Divider()
                }

                Text("Version 1.0.1")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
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

    private func saveAndApplySettings() {
        settingsViewModel.save(using: environment.settingsStore)
        settingsViewModel.applyReminder(using: environment.reminderService)
    }

    private var reminderTimeBinding: Binding<Date> {
        Binding<Date>(
            get: {
                let calendar = Calendar.current
                let components = DateComponents(
                    hour: settingsViewModel.settings.reminderHour,
                    minute: settingsViewModel.settings.reminderMinute
                )
                return calendar.date(from: components) ?? Date()
            },
            set: { newDate in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                settingsViewModel.settings.reminderHour = components.hour ?? settingsViewModel.settings.reminderHour
                settingsViewModel.settings.reminderMinute = components.minute ?? settingsViewModel.settings.reminderMinute
            }
        )
    }

    @ViewBuilder
    private func profileAvatar(for user: UserAccount) -> some View {
        let initials = viewModel.initials(for: user)

        if let imageURL = viewModel.profileImageURL(for: user) {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case let .success(image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 68)
                        .clipShape(Circle())
                default:
                    initialsAvatar(initials: initials)
                }
            }
        } else {
            initialsAvatar(initials: initials)
        }
    }

    @ViewBuilder
    private func initialsAvatar(initials: String) -> some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [AppTheme.Colors.brandYellow, AppTheme.Colors.brandOrange],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initials)
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.black.opacity(0.85))
        }
        .frame(width: 68, height: 68)
    }

    private func deleteAllRecordings() {
        do {
            try environment.sessionStore.clearAll()
            viewModel.load(using: environment.sessionStore)
        } catch {
            dataActionErrorMessage = "Could not delete recordings right now. Please try again."
        }
    }
}
