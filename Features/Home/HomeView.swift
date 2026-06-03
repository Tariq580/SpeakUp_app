import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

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
    @State private var showingClipAnalysis = false
    @State private var shouldOpenClipAfterPurchase = false

    private let clipPaywallMessage = "You've used your free session. Subscribe to SpeakUp Pro to analyze unlimited clips and record unlimited sessions for $7.99/month."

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

                    OutlinedAmberButton(title: "Analyze a clip", icon: "square.and.arrow.up") {
                        AppHaptics.tap()
                        attemptAnalyzeClip()
                    }
                    .accessibilityHint("Choose an existing audio or video file to analyze")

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
                                HStack(spacing: 6) {
                                    if session.isUploadedClip {
                                        Image(systemName: "paperclip")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(AppTheme.Colors.brandYellow)
                                    }
                                    Text(session.displayTitle)
                                        .font(.headline)
                                }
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
                PaywallView(
                    isDismissible: true,
                    message: shouldOpenClipAfterPurchase ? clipPaywallMessage : nil
                ) {
                    continueAfterPurchase()
                }
            }
            .sheet(isPresented: $showingClipAnalysis) {
                ClipAnalysisView()
                    .environmentObject(environment)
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
        shouldOpenClipAfterPurchase = false
        showingPaywall = true
    }

    private func attemptAnalyzeClip() {
        if subscriptionManager.canStartPractice {
            showingClipAnalysis = true
            return
        }

        pendingTopicAfterPurchase = nil
        shouldOpenTopicsAfterPurchase = false
        shouldOpenClipAfterPurchase = true
        showingPaywall = true
    }

    private func attemptStart(topic: Topic) {
        if subscriptionManager.canStartPractice {
            selectedTopicForRecording = topic
            return
        }

        pendingTopicAfterPurchase = topic
        shouldOpenTopicsAfterPurchase = false
        shouldOpenClipAfterPurchase = false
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
            return
        }

        if shouldOpenClipAfterPurchase {
            shouldOpenClipAfterPurchase = false
            showingClipAnalysis = true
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

private struct OutlinedAmberButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.headline.weight(.semibold))
                Text(title)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(AppTheme.Colors.brandOrange)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.CornerRadius.button)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.CornerRadius.button)
                    .stroke(AppTheme.Colors.brandYellow, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ClipAnalysisView: View {
    private struct PreparedClip {
        let audioURL: URL
        let durationSec: TimeInterval
    }

    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = RecordingViewModel()
    @State private var clipLabel = ""
    @State private var clipContext = ""
    @State private var isChoosingFile = false
    @State private var isExtractingAudio = false
    @State private var errorMessage: String?
    @State private var showingProcessingScreen = false
    @State private var showingResults = false

    private let maxClipBytes = 25 * 1024 * 1024
    private let maxClipDuration: TimeInterval = 300
    private let fileTooLargeMessage = "File too large. Please use a clip under 5 minutes."

    private var allowedTypes: [UTType] {
        [
            .audio,
            .movie,
            .mpeg4Movie,
            .quickTimeMovie,
            UTType(filenameExtension: "mp3") ?? .audio,
            UTType(filenameExtension: "m4a") ?? .audio,
            UTType(filenameExtension: "wav") ?? .audio,
            UTType(filenameExtension: "aac") ?? .audio,
            UTType(filenameExtension: "mp4") ?? .movie,
            UTType(filenameExtension: "mov") ?? .movie
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Analyze a clip")
                        .font(.title.bold())
                        .foregroundStyle(AppTheme.Colors.textPrimary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Who or what is this clip?")
                            .font(.headline)
                        TextField("e.g. Elon Musk TED Talk, My presentation practice", text: $clipLabel)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Context (optional)")
                            .font(.headline)
                        TextField("e.g. motivational speech, job interview answer", text: $clipContext)
                            .textFieldStyle(.roundedBorder)
                    }

                    if isExtractingAudio {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Extracting audio...")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.Colors.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    }

                    PrimaryButton(title: "Choose file", icon: "folder.fill") {
                        isChoosingFile = true
                    }
                    .disabled(isExtractingAudio || viewModel.isProcessing)

                    if let errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    }
                }
                .padding()
            }
            .background(AppTheme.Colors.background)
            .navigationTitle("Uploaded Clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: allowedTypes, allowsMultipleSelection: false) { result in
                handleFileImporter(result)
            }
            .fullScreenCover(isPresented: $showingProcessingScreen) {
                RecordingProcessingView(
                    viewModel: viewModel,
                    onRetry: {
                        viewModel.retryProcessing(
                            sessionStore: environment.sessionStore,
                            transcriptionService: environment.transcriptionService,
                            analysisService: environment.analysisService
                        )
                    },
                    onBackToRecording: {
                        viewModel.clearProcessingError()
                        showingProcessingScreen = false
                    }
                )
                .interactiveDismissDisabled(true)
            }
            .navigationDestination(isPresented: $showingResults) {
                if let session = viewModel.completedSession {
                    ResultsView(session: session)
                }
            }
            .onChange(of: viewModel.isProcessing) { isProcessing in
                if isProcessing {
                    showingProcessingScreen = true
                }
            }
            .onChange(of: viewModel.completedSession) { session in
                guard session != nil else { return }
                showingProcessingScreen = false
                showingResults = true
            }
        }
    }

    private func handleFileImporter(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            prepareAndProcess(url)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func prepareAndProcess(_ sourceURL: URL) {
        errorMessage = nil
        isExtractingAudio = true

        Task {
            do {
                let prepared = try await prepareClip(sourceURL)
                await MainActor.run {
                    isExtractingAudio = false
                    showingProcessingScreen = true
                    viewModel.processUploadedClip(
                        audioURL: prepared.audioURL,
                        durationSec: prepared.durationSec,
                        clipLabel: clipLabel,
                        clipContext: clipContext,
                        sessionStore: environment.sessionStore,
                        transcriptionService: environment.transcriptionService,
                        analysisService: environment.analysisService
                    )
                }
            } catch {
                await MainActor.run {
                    isExtractingAudio = false
                    errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }

    private func prepareClip(_ sourceURL: URL) async throws -> PreparedClip {
        let didStartAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let sourceSize = try fileSize(at: sourceURL)
        guard sourceSize <= maxClipBytes else {
            throw ClipAnalysisError.message(fileTooLargeMessage)
        }

        let asset = AVURLAsset(url: sourceURL)
        let duration = CMTimeGetSeconds(asset.duration)
        guard duration.isFinite, duration > 0, duration <= maxClipDuration else {
            throw ClipAnalysisError.message(fileTooLargeMessage)
        }

        let outputURL = try uniqueClipURL()
        try await exportAudio(from: asset, to: outputURL)

        let exportedSize = try fileSize(at: outputURL)
        guard exportedSize > 0, exportedSize <= maxClipBytes else {
            try? FileManager.default.removeItem(at: outputURL)
            throw ClipAnalysisError.message(fileTooLargeMessage)
        }

        return PreparedClip(audioURL: outputURL, durationSec: duration)
    }

    private func exportAudio(from asset: AVAsset, to outputURL: URL) async throws {
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ClipAnalysisError.message("This file cannot be processed. Please choose a supported audio or video clip.")
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .m4a
        exportSession.shouldOptimizeForNetworkUse = true

        try await withCheckedThrowingContinuation { continuation in
            exportSession.exportAsynchronously {
                switch exportSession.status {
                case .completed:
                    continuation.resume()
                case .failed, .cancelled:
                    continuation.resume(throwing: exportSession.error ?? ClipAnalysisError.message("Could not extract audio from this file."))
                default:
                    continuation.resume(throwing: ClipAnalysisError.message("Could not extract audio from this file."))
                }
            }
        }
    }

    private func uniqueClipURL() throws -> URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = directory.appendingPathComponent("clip-\(UUID().uuidString).m4a")
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func fileSize(at url: URL) throws -> Int {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        return values.fileSize ?? 0
    }
}

private enum ClipAnalysisError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let message):
            return message
        }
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
