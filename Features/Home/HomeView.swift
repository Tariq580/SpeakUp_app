import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @StateObject private var viewModel = HomeViewModel()
    @State private var showingTopics = false
    @State private var revealContent = false
    @State private var showingPaywall = false
    @State private var selectedTopicForRecording: Topic?
    @State private var pendingTopicAfterPurchase: Topic?
    @State private var shouldOpenTopicsAfterPurchase = false

    var body: some View {
        NavigationStack {
            ZStack {
                NavigationLink(
                    destination: Group {
                        if let topic = selectedTopicForRecording {
                            RecordingView(topic: topic)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedTopicForRecording != nil },
                        set: { isActive in
                            if !isActive {
                                selectedTopicForRecording = nil
                            }
                        }
                    )
                ) {
                    EmptyView()
                }
                .hidden()

                ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
                    Text("SpeakUp")
                        .font(AppTheme.Typography.screenTitle)
                        .foregroundStyle(AppTheme.Colors.textPrimary)

                    Text(viewModel.headline)
                        .font(.title3)
                        .foregroundStyle(.secondary)

                    PrimaryButton(title: "Start New Practice", icon: "mic.fill") {
                        AppHaptics.tap()
                        attemptStartNewPractice()
                    }
                    .accessibilityHint("Open topic selection")

                    if !subscriptionManager.isSubscribed {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: subscriptionManager.completedSessionCount < 1 ? "gift.fill" : "crown.fill")
                                .foregroundStyle(AppTheme.Colors.warning)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(subscriptionManager.completedSessionCount < 1 ? "Your first analyzed session is free" : "Upgrade to keep practicing")
                                    .font(.headline)
                                Text(subscriptionManager.completedSessionCount < 1 ? "Complete one AI-analyzed session before the monthly plan is required." : "You have used your free session. Subscribe to keep recording and getting AI feedback.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
                    }

                    if viewModel.isLoading {
                        loadingCard
                    }

                    if let error = viewModel.errorMessage {
                        errorCard(error)
                    }

                    sectionHeader("Quick Topics")

                    if viewModel.quickTopics.isEmpty {
                        emptyTopicsCard
                    } else {
                        VStack(spacing: 10) {
                            ForEach(viewModel.quickTopics) { topic in
                                quickTopicAction(topic)
                            }
                        }
                    }

                    Spacer()
                        .frame(height: 12)

                    sectionHeader("Your Progress")

                    StatCard(
                        title: "Current streak",
                        value: viewModel.progress.currentStreakDays > 0 ? "\(viewModel.progress.currentStreakDays) day(s)" : "No active streak",
                        icon: "flame.fill",
                        color: AppTheme.Colors.brandYellow
                    )

                    if viewModel.progress.currentStreakDays == 0 {
                        Text("Practice today to start your streak!")
                            .font(AppTheme.Typography.meta)
                            .foregroundStyle(.secondary)
                            .padding(.top, -4)
                    }

                    StatCard(
                        title: "Weekly goal",
                        value: viewModel.weeklyGoalSummary,
                        icon: "target",
                        color: AppTheme.Colors.brandYellow
                    )

                    StatCard(
                        title: "This week practice time",
                        value: viewModel.weeklyMinutesSummary,
                        icon: "clock.fill",
                        color: AppTheme.Colors.brandYellow
                    )

                    if viewModel.progress.scoreTrend.direction == .insufficientData {
                        EmptyStateCard(
                            icon: "chart.line.uptrend.xyaxis",
                            title: "Not enough data yet",
                            subtitle: "Keep practicing to see your progress!"
                        )
                    } else {
                        StatCard(
                            title: "Score trend",
                            value: viewModel.scoreTrendSummary,
                            icon: "chart.line.uptrend.xyaxis",
                            color: AppTheme.Colors.brandYellow
                        )

                        Text(viewModel.scoreTrendDetail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
                    }

                    WeeklyActivityStrip(activity: viewModel.progress.weeklyActivity)

                    Text(viewModel.activityHint)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card)
                                .fill(AppTheme.Colors.brandYellowSoft)
                        )

                    sectionHeader("Recent Practices")

                    if viewModel.progress.recentSessions.isEmpty {
                        Text("No recent activity yet.")
                            .foregroundStyle(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
                    } else {
                        ForEach(viewModel.progress.recentSessions) { session in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(session.topicTitle)
                                    .font(.headline)
                                Text(AppFormatters.sessionDate.string(from: session.createdAt))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Text("\(AppFormatters.conciseDuration(session.durationSec)) • \(session.wordCount) words")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let score = session.analysis?.overallScore {
                                        ScoreBadge(score: score)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
                        }
                    }
                }
                .padding(AppTheme.Spacing.pageHorizontal)
                .opacity(revealContent ? 1 : 0.96)
                .offset(y: revealContent ? 0 : 8)
                .animation(.easeOut(duration: 0.35), value: revealContent)
            }
            .background(AppTheme.Colors.background)
            }
            .navigationDestination(isPresented: $showingTopics) {
                TopicSelectionView()
            }
            .fullScreenCover(isPresented: $showingPaywall) {
                PaywallView(isDismissible: true) {
                    continueAfterPurchase()
                }
            }
            .onAppear {
                revealContent = true
                viewModel.refresh(using: environment)
            }
        }
    }

    private func attemptStartNewPractice() {
        if subscriptionManager.canStartPractice {
            showingTopics = true
            return
        }

        pendingTopicAfterPurchase = nil
        shouldOpenTopicsAfterPurchase = true
        showingPaywall = true
    }

    private func attemptStart(topic: Topic) {
        if subscriptionManager.canStartPractice {
            selectedTopicForRecording = topic
            return
        }

        pendingTopicAfterPurchase = topic
        shouldOpenTopicsAfterPurchase = false
        showingPaywall = true
    }

    private func continueAfterPurchase() {
        if let pendingTopicAfterPurchase {
            selectedTopicForRecording = pendingTopicAfterPurchase
            self.pendingTopicAfterPurchase = nil
            return
        }

        if shouldOpenTopicsAfterPurchase {
            shouldOpenTopicsAfterPurchase = false
            showingTopics = true
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(AppTheme.Typography.sectionHeader)
            .foregroundStyle(AppTheme.Colors.textPrimary)
    }

    @ViewBuilder
    private func quickTopicAction(_ topic: Topic) -> some View {
        Button {
            AppHaptics.tap()
            attemptStart(topic: topic)
        } label: {
            QuickTopicCard(topic: topic)
        }
        .buttonStyle(.plain)
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Loading your latest progress...")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
    }

    private var emptyTopicsCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "text.badge.plus")
                .foregroundStyle(.secondary)
            Text("No quick topics available right now. Add one from the topic screen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
    }
}

private struct QuickTopicCard: View {
    let topic: Topic

    private var displayTitle: String {
        switch topic.title {
        case "Elevator Pitch":
            return "Introduce Yourself"
        case "Debate Opening":
            return "Argue Your Side"
        case "Persuasive Speech":
            return "Convince Someone"
        default:
            return topic.title
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: topic.symbolName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.Colors.brandYellow)
                .frame(width: 24)

            Text(displayTitle)
                .font(.headline)
                .foregroundStyle(AppTheme.Colors.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card)
                .fill(Color.white)
        )
    }
}

private struct WeeklyActivityStrip: View {
    let activity: [ProgressSnapshot.DailyActivity]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Last 7 Days")
                .font(AppTheme.Typography.sectionHeader)

            if activity.isEmpty {
                Text("No sessions this week yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(activity) { day in
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(day.practiceCount > 0 ? AppTheme.Colors.brandYellow : AppTheme.Colors.brandYellow.opacity(0.18))
                                .frame(width: 24, height: barHeight(for: day))

                            Text(weekdayLabel(for: day.date))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(weekdayAccessibilityLabel(for: day.date)): \(day.practiceCount) practice sessions")
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.card).fill(Color.white))
    }

    private func barHeight(for day: ProgressSnapshot.DailyActivity) -> CGFloat {
        let maxCount = max(activity.map(\.practiceCount).max() ?? 1, 1)
        guard day.practiceCount > 0 else { return 12 }

        let normalized = CGFloat(day.practiceCount) / CGFloat(maxCount)
        return 12 + (normalized * 30)
    }

    private func weekdayLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("EEEEE")
        return formatter.string(from: date)
    }

    private func weekdayAccessibilityLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("EEEE")
        return formatter.string(from: date)
    }
}
