import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel = HistoryViewModel()
    @State private var selectedSession: PracticeSession?
    @State private var sessionPendingDelete: PracticeSession?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                BrandSegmentedControl(
                    options: [
                        .init(title: "All", value: SessionFilter.all),
                        .init(title: "This Week", value: SessionFilter.week),
                        .init(title: "Month", value: SessionFilter.month)
                    ],
                    selection: $viewModel.filter
                )
                .padding(.horizontal)
                .onChange(of: viewModel.filter) { _ in
                    AppHaptics.tap()
                    viewModel.load(using: environment.sessionStore)
                }

                if viewModel.isLoading {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Loading practice history...")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = viewModel.errorMessage {
                    EmptyStateCard(
                        icon: "exclamationmark.triangle.fill",
                        title: "Could not load history",
                        subtitle: error
                    )
                    .padding(.horizontal)
                    .frame(maxHeight: .infinity, alignment: .top)
                } else if viewModel.sessions.isEmpty {
                    EmptyStateCard(
                        icon: "clock.arrow.circlepath",
                        title: "No sessions yet",
                        subtitle: "Complete a practice and it will appear here."
                    )
                    .padding(.horizontal)
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(viewModel.sessions) { session in
                                HStack(alignment: .center, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 6) {
                                            if session.isUploadedClip {
                                                Image(systemName: "paperclip")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(AppTheme.Colors.brandYellow)
                                            }
                                            Text(session.displayTitle)
                                                .font(.headline)
                                                .foregroundStyle(AppTheme.Colors.textPrimary)
                                        }
                                        Text(AppFormatters.sessionDate.string(from: session.createdAt))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        Text("\(AppFormatters.conciseDuration(session.durationSec)) • \(AppFormatters.wpm(wordCount: session.wordCount, durationSec: session.durationSec)) wpm")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 10) {
                                        statusView(for: session)
                                        HStack(spacing: 10) {
                                            Menu {
                                                Button("Delete Recording", role: .destructive) {
                                                    sessionPendingDelete = session
                                                }
                                            } label: {
                                                Image(systemName: "ellipsis.circle")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.secondary)
                                            }

                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 12))
                                .onTapGesture {
                                    selectedSession = session
                                }
                                .padding(.horizontal, AppTheme.Spacing.cardHorizontal)
                                .padding(.vertical, AppTheme.Spacing.cardVertical)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.white)
                                )
                            }

                            SummaryStatsCard(items: summaryItems)
                                .padding(.top, 8)
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 20)
                    }
                }
            }
            .navigationTitle("Practice History")
            .background(AppTheme.Colors.background)
            .navigationDestination(isPresented: Binding(get: { selectedSession != nil }, set: { if !$0 { selectedSession = nil } })) {
                if let selectedSession {
                    ResultsView(session: selectedSession)
                }
            }
            .confirmationDialog("Delete this recording?", isPresented: Binding(get: { sessionPendingDelete != nil }, set: { if !$0 { sessionPendingDelete = nil } })) {
                Button("Delete Recording", role: .destructive) {
                    if let sessionPendingDelete {
                        viewModel.delete(sessionPendingDelete, using: environment.sessionStore)
                        if selectedSession?.id == sessionPendingDelete.id {
                            selectedSession = nil
                        }
                        self.sessionPendingDelete = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    sessionPendingDelete = nil
                }
            } message: {
                if let sessionPendingDelete {
                    Text("Delete \(sessionPendingDelete.displayTitle) from your history?")
                }
            }
            .onAppear {
                viewModel.load(using: environment.sessionStore)
            }
        }
    }

    private var summaryItems: [SummaryStatsCard.SummaryItem] {
        [
            .init(icon: "number", title: "Total practices", value: "\(viewModel.progress.totalPractices)"),
            .init(icon: "star.fill", title: "Average score", value: String(format: "%.1f/10", viewModel.progress.averageScore)),
            .init(icon: "clock.fill", title: "Total practice time", value: AppFormatters.detailedDuration(viewModel.progress.totalPracticeSeconds)),
            .init(icon: "flame.fill", title: "Current streak", value: "\(viewModel.progress.currentStreakDays) day(s)"),
            .init(icon: "calendar", title: "This week", value: "\(viewModel.progress.weeklyPracticeCount) sessions"),
            .init(icon: "chart.line.uptrend.xyaxis", title: "Trend", value: trendText(viewModel.progress.scoreTrend))
        ]
    }

    @ViewBuilder
    private func statusView(for session: PracticeSession) -> some View {
        if let score = session.analysis?.overallScore {
            ScoreBadge(score: score)
        } else {
            Text(statusText(for: session.status))
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .foregroundStyle(statusColor(for: session.status))
                .background(statusColor(for: session.status).opacity(0.14))
                .clipShape(Capsule())
        }
    }

    private func trendText(_ trend: ProgressSnapshot.ScoreTrend) -> String {
        switch trend.direction {
        case .up:
            return String(format: "Up +%.1f", trend.delta)
        case .down:
            return String(format: "Down %.1f", trend.delta)
        case .flat:
            return String(format: "Flat %.1f", trend.recentAverage)
        case .insufficientData:
            return "Not enough analyzed sessions"
        }
    }

    private func statusText(for status: PracticeSession.Status) -> String {
        switch status {
        case .recorded:
            return "Recorded"
        case .transcribed:
            return "Transcribed"
        case .analyzed:
            return "Analyzed"
        case .failed:
            return "Failed"
        }
    }

    private func statusColor(for status: PracticeSession.Status) -> Color {
        switch status {
        case .recorded:
            return .orange
        case .transcribed:
            return .blue
        case .analyzed:
            return .green
        case .failed:
            return .red
        }
    }
}
