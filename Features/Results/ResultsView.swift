import SwiftUI
import UIKit

struct ResultsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    @State private var currentSession: PracticeSession
    @StateObject private var audioPlayer = ResultsAudioPlayer()
    @State private var showDeleteConfirmation = false
    @State private var deleteErrorMessage: String?
    @State private var retryErrorMessage: String?
    @State private var isRetrying = false
    @State private var canRetryAfterFailure = true
    @State private var retryStage: RecordingViewModel.ProcessingStage = .uploading
    @State private var didAppear = false
    @State private var transcriptSearch = ""
    @State private var transcriptExportURL: URL?
    @State private var showDetailedInsights = false
    @State private var showFullEncouragement = false

    init(session: PracticeSession) {
        _currentSession = State(initialValue: session)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your Results")
                    .font(.title.bold())

                Text(currentSession.displayTitle)
                    .font(.headline)
                    .foregroundStyle(.secondary)

                if currentSession.isUploadedClip {
                    uploadedClipHeader
                }

                resultsSection

                if isRetrying {
                    ResultsProcessingStepsView(currentStage: retryStage)
                        .transition(.opacity)
                }

                transcriptSection

                if shouldShowDetailedInsights {
                    PrimaryButton(title: "Open Detailed Insights", icon: "chart.xyaxis.line") {
                        AppHaptics.tap()
                        showDetailedInsights = true
                    }
                    .accessibilityHint("Open transcript, timeline, pauses, and waveform insights")
                }

                if canRetryProcessing {
                    PrimaryButton(title: "Retry Processing", icon: "arrow.clockwise") {
                        AppHaptics.tap()
                        retryProcessing()
                    }
                    .accessibilityHint("Retry transcription and analysis")
                }

                SecondaryButton(
                    title: audioPlayer.isPlaying ? "Stop Playback" : "Listen to Recording",
                    icon: audioPlayer.isPlaying ? "stop.fill" : "play.fill"
                ) {
                    AppHaptics.tap()
                    audioPlayer.togglePlayback(fileURL: currentSession.audioFileURL)
                }
                .accessibilityHint("Play or stop your saved recording")

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Text("Delete This Recording")
                        .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 8)
                .accessibilityHint("Permanently remove this recording")
            }
            .padding()
            .opacity(didAppear ? 1 : 0.97)
            .offset(y: didAppear ? 0 : 8)
            .animation(.easeOut(duration: 0.35), value: didAppear)
        }
        .background(AppTheme.Colors.background)
        .alert("Playback Error", isPresented: Binding(get: { audioPlayer.errorMessage != nil }, set: { _ in audioPlayer.errorMessage = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(audioPlayer.errorMessage ?? "")
        }
        .alert("Delete Error", isPresented: Binding(get: { deleteErrorMessage != nil }, set: { _ in deleteErrorMessage = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteErrorMessage ?? "")
        }
        .alert("Processing Error", isPresented: Binding(get: { retryErrorMessage != nil }, set: { _ in retryErrorMessage = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(retryErrorMessage ?? "")
        }
        .confirmationDialog("Delete this recording?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                deleteSession()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the recording and its saved analysis from history.")
        }
        .sheet(isPresented: $showDetailedInsights) {
            DetailedResultsView(session: currentSession)
        }
        .onAppear {
            didAppear = true
            refreshTranscriptExport()
            consumeFreeSessionIfNeeded()
        }
        .onChange(of: currentSession.status) { _ in
            consumeFreeSessionIfNeeded()
        }
        .onChange(of: currentSession.transcript) { _ in
            refreshTranscriptExport()
        }
        .onDisappear {
            audioPlayer.stop()
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if let analysis = currentSession.analysis {
            VStack(spacing: 14) {
                ScoreRingView(score: analysis.overallScore)

                VStack(spacing: 6) {
                    Text(encouragementPreview(analysis.encouragement))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if analysis.encouragement.count > 220 {
                        Button(showFullEncouragement ? "Read less" : "Read more") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showFullEncouragement.toggle()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))

            metricCard(title: "Pace & Timing", score: analysis.pace.score, detail: "\(analysis.pace.wpm) words/min", feedback: analysis.pace.feedback)
            metricCard(title: "Filler Words", score: analysis.fillerWords.score, detail: "\(analysis.fillerWords.totalCount) detected", feedback: analysis.fillerWords.feedback)
            metricCard(title: "Content Clarity", score: analysis.content.score, detail: "Message structure", feedback: analysis.content.feedback)
            metricCard(title: "Confidence", score: analysis.confidence.score, detail: "Delivery quality", feedback: analysis.confidence.feedback)

            if !analysis.improvedVersion.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ImprovedSpeechView(
                    improvedSpeech: analysis.improvedVersion,
                    originalTranscript: currentSession.transcript,
                    isUploadedClip: currentSession.isUploadedClip
                )
            }

            if !analysis.vocabularyEnhancements.isEmpty {
                VocabularyEnhancementView(
                    enhancements: analysis.vocabularyEnhancements,
                    isUploadedClip: currentSession.isUploadedClip
                )
            }

            if !analysis.sentenceImprovements.isEmpty {
                SentenceImprovementView(improvements: analysis.sentenceImprovements)
            }
        } else {
            statusCard
        }
    }

    @ViewBuilder
    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Transcript")
                .font(.headline)

            if currentSession.transcript.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "text.bubble")
                        .foregroundStyle(.secondary)
                    Text("Transcript will appear after transcription is complete.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            } else {
                TextField("Search transcript", text: $transcriptSearch)
                    .textFieldStyle(.roundedBorder)

                Text(highlightedTranscript())
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let transcriptExportURL {
                    ShareLink(item: transcriptExportURL) {
                        Label("Download Transcript", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .tint(AppTheme.Colors.brandYellow)
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    @ViewBuilder
    private var statusCard: some View {
        switch currentSession.status {
        case .recorded:
            statusMessage(
                title: "Ready for Analysis",
                detail: "This recording is saved locally. Run processing when the backend is available."
            )
        case .transcribed:
            statusMessage(
                title: "Transcript Ready",
                detail: "Transcription is complete. Run analysis to generate feedback scores."
            )
        case .failed:
            statusMessage(
                title: "Processing Failed",
                detail: "Processing did not complete due to a backend or API issue. The recording is saved; tap Retry Processing.",
                isError: true
            )
        case .analyzed:
            EmptyView()
        }
    }

    private var canRetryProcessing: Bool {
        !isRetrying && canRetryAfterFailure && currentSession.status != .analyzed
    }

    private var shouldShowDetailedInsights: Bool {
        !currentSession.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func retryProcessing() {
        guard FileManager.default.fileExists(atPath: currentSession.audioFileURL.path) else {
            AppHaptics.error()
            retryErrorMessage = "Audio file is missing, so processing cannot be retried."
            return
        }

        Task {
            isRetrying = true
            canRetryAfterFailure = true
            retryStage = currentSession.status == .transcribed ? .analyzing : .uploading
            var workingSession = currentSession

            do {
                if workingSession.status != .transcribed {
                    retryStage = .uploading
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    retryStage = .transcribing
                    setTranscriptionContext(for: workingSession)
                    let transcriptResponse = try await environment.transcriptionService.transcribe(audioURL: workingSession.audioFileURL)
                    workingSession = PracticeSession(
                        id: workingSession.id,
                        topicId: workingSession.topicId,
                        topicTitle: workingSession.topicTitle,
                        createdAt: workingSession.createdAt,
                        durationSec: workingSession.durationSec,
                        audioFileName: workingSession.audioFileName,
                        transcript: transcriptResponse.transcript,
                        analysis: nil,
                        wordTimestamps: transcriptResponse.wordTimestamps,
                        status: .transcribed,
                        source: workingSession.source,
                        clipLabel: workingSession.clipLabel,
                        clipContext: workingSession.clipContext
                    )
                    try environment.sessionStore.update(session: workingSession)
                }

                retryStage = .analyzing
                let analysis = try await environment.analysisService.analyze(
                    request: AnalysisRequest(
                        topicTitle: workingSession.topicTitle,
                        durationSec: workingSession.durationSec,
                        transcript: workingSession.transcript,
                        source: workingSession.source,
                        clipLabel: workingSession.clipLabel,
                        clipContext: workingSession.clipContext
                    )
                )

                retryStage = .almostDone
                let analyzed = PracticeSession(
                    id: workingSession.id,
                    topicId: workingSession.topicId,
                    topicTitle: workingSession.topicTitle,
                    createdAt: workingSession.createdAt,
                    durationSec: workingSession.durationSec,
                    audioFileName: workingSession.audioFileName,
                    transcript: workingSession.transcript,
                    analysis: analysis,
                    wordTimestamps: workingSession.wordTimestamps,
                    status: .analyzed,
                    source: workingSession.source,
                    clipLabel: workingSession.clipLabel,
                    clipContext: workingSession.clipContext
                )

                try environment.sessionStore.update(session: analyzed)
                currentSession = analyzed
                AppHaptics.success()
            } catch let apiError as APIClientError {
                let failed = PracticeSession(
                    id: workingSession.id,
                    topicId: workingSession.topicId,
                    topicTitle: workingSession.topicTitle,
                    createdAt: workingSession.createdAt,
                    durationSec: workingSession.durationSec,
                    audioFileName: workingSession.audioFileName,
                    transcript: workingSession.transcript,
                    analysis: nil,
                    wordTimestamps: workingSession.wordTimestamps,
                    status: .failed,
                    source: workingSession.source,
                    clipLabel: workingSession.clipLabel,
                    clipContext: workingSession.clipContext
                )

                try? environment.sessionStore.update(session: failed)
                currentSession = failed

                let baseMessage = apiError.errorDescription ?? "Processing failed."
                canRetryAfterFailure = !apiError.isRateLimited
                retryErrorMessage = apiError.isRateLimited ? baseMessage : (apiError.isRetryable ? "\(baseMessage) Please retry in a moment." : baseMessage)
                AppHaptics.error()
            } catch {
                let failed = PracticeSession(
                    id: workingSession.id,
                    topicId: workingSession.topicId,
                    topicTitle: workingSession.topicTitle,
                    createdAt: workingSession.createdAt,
                    durationSec: workingSession.durationSec,
                    audioFileName: workingSession.audioFileName,
                    transcript: workingSession.transcript,
                    analysis: nil,
                    wordTimestamps: workingSession.wordTimestamps,
                    status: .failed,
                    source: workingSession.source,
                    clipLabel: workingSession.clipLabel,
                    clipContext: workingSession.clipContext
                )

                try? environment.sessionStore.update(session: failed)
                currentSession = failed
                canRetryAfterFailure = true
                retryErrorMessage = error.localizedDescription
                AppHaptics.error()
            }

            isRetrying = false
        }
    }

    private func deleteSession() {
        do {
            audioPlayer.stop()
            try environment.sessionStore.delete(sessionID: currentSession.id)
            AppHaptics.warning()
            dismiss()
        } catch {
            AppHaptics.error()
            deleteErrorMessage = "Could not delete this recording. Please try again."
        }
    }

    private func consumeFreeSessionIfNeeded() {
        environment.subscriptionManager.consumeFreeSessionIfNeeded(for: currentSession)
    }

    private func refreshTranscriptExport() {
        guard !currentSession.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            transcriptExportURL = nil
            return
        }

        let lines = [
            "\(currentSession.isUploadedClip ? "Clip" : "Topic"): \(currentSession.displayTitle)",
            "Date: \(AppFormatters.sessionDate.string(from: currentSession.createdAt))",
            "Duration: \(AppFormatters.conciseDuration(currentSession.durationSec))",
            "",
            currentSession.transcript
        ]

        let content = lines.joined(separator: "\n")
        let fileName = "transcript-\(currentSession.id.uuidString).txt"
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            transcriptExportURL = fileURL
        } catch {
            transcriptExportURL = nil
        }
    }

    private func highlightedTranscript() -> AttributedString {
        let text = currentSession.transcript
        let attributed = NSMutableAttributedString(string: text)

        let baseRange = NSRange(location: 0, length: (text as NSString).length)
        attributed.addAttribute(.foregroundColor, value: UIColor.label, range: baseRange)

        let tokens = Set(searchTokens())

        for token in tokens where !token.isEmpty {
            highlightToken(token, in: text, attributed: attributed)
        }

        let words = currentSession.wordTimestamps ?? WordTimestamp.estimateFromTranscript(text, totalDuration: currentSession.durationSec)
        for (index, word) in words.enumerated() where FillerWordDetector.isFiller(word: word, in: words, at: index) {
            highlightToken(FillerWordDetector.normalized(word.word), in: text, attributed: attributed)
        }

        return (try? AttributedString(attributed, including: \.uiKit)) ?? AttributedString(text)
    }

    private func searchTokens() -> [String] {
        transcriptSearch
            .lowercased()
            .split(separator: " ")
            .map(String.init)
    }

    private func highlightToken(_ token: String, in text: String, attributed: NSMutableAttributedString) {
        let escaped = NSRegularExpression.escapedPattern(for: token)
        let pattern = "\\b\(escaped)\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }

        let nsrange = NSRange(location: 0, length: (text as NSString).length)
        for match in regex.matches(in: text, options: [], range: nsrange) {
            attributed.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.35), range: match.range)
        }
    }

    private func encouragementPreview(_ text: String) -> String {
        if showFullEncouragement || text.count <= 220 {
            return text
        }
        return String(text.prefix(220)).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    private func feedbackBullets(_ feedback: String) -> [String] {
        let sentences = feedback
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: ".")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Array(sentences.prefix(3))
    }

    private var uploadedClipHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Uploaded Clip")
                .font(.caption.bold())
                .foregroundStyle(Color.black.opacity(0.75))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AppTheme.Colors.brandYellowSoft)
                .clipShape(Capsule())

            Text(currentSession.clipDisplayTitle)
                .font(.headline)
                .foregroundStyle(AppTheme.Colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    private func setTranscriptionContext(for session: PracticeSession) {
        if let configurable = environment.transcriptionService as? ClipTranscriptionContextConfigurable {
            configurable.setTranscriptionContext(
                topicTitle: session.topicTitle,
                durationSec: session.durationSec,
                source: session.source,
                clipLabel: session.clipLabel,
                clipContext: session.clipContext
            )
        } else {
            (environment.transcriptionService as? TranscriptionContextConfigurable)?
                .setTranscriptionContext(topicTitle: session.topicTitle, durationSec: session.durationSec)
        }
    }

    private func metricColor(for score: Double) -> Color {
        switch score {
        case ..<5:
            return AppTheme.Colors.danger
        case ..<7.5:
            return AppTheme.Colors.brandOrange
        default:
            return AppTheme.Colors.success
        }
    }

    @ViewBuilder
    private func statusMessage(title: String, detail: String, isError: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(isError ? Color.red : AppTheme.Colors.textPrimary)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    @ViewBuilder
    private func metricCard(title: String, score: Double, detail: String, feedback: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(AppTheme.Typography.cardTitle)
                Spacer()
                ScoreBadge(score: score)
            }

            MetricProgressBar(value: score, color: metricColor(for: score))

            if title == "Filler Words" {
                Text(detail)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppTheme.Colors.brandYellowSoft)
                    .foregroundStyle(Color.black.opacity(0.8))
                    .clipShape(Capsule())
            } else {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(feedbackBullets(feedback).enumerated()), id: \.offset) { _, bullet in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(AppTheme.Colors.brandOrange)
                            .frame(width: 10, height: 10)
                            .padding(.top, 5)
                        Text(bullet)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
        .accessibilityElement(children: .combine)
    }
}

private struct ResultsProcessingStepsView: View {
    let currentStage: RecordingViewModel.ProcessingStage

    private let orderedStages: [RecordingViewModel.ProcessingStage] = [.uploading, .transcribing, .analyzing, .almostDone]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(orderedStages.enumerated()), id: \.offset) { index, stage in
                HStack(alignment: .center, spacing: 12) {
                    if isCompleted(stage) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AppTheme.Colors.success)
                    } else if stage == currentStage {
                        ProgressView()
                            .controlSize(.regular)
                    } else {
                        Circle()
                            .stroke(AppTheme.Colors.brandBorder, lineWidth: 1.5)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Text("\(index + 1)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(stage.rawValue)
                            .font(.subheadline.weight(stage == currentStage ? .semibold : .regular))
                            .foregroundStyle(isCompleted(stage) || stage == currentStage ? AppTheme.Colors.textPrimary : AppTheme.Colors.textSecondary)

                        if stage == currentStage {
                            Text("In progress")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if isCompleted(stage) {
                            Text("Done")
                                .font(.caption)
                                .foregroundStyle(AppTheme.Colors.success)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    private func isCompleted(_ stage: RecordingViewModel.ProcessingStage) -> Bool {
        guard let currentIndex = orderedStages.firstIndex(of: currentStage),
              let stageIndex = orderedStages.firstIndex(of: stage) else {
            return false
        }
        return stageIndex < currentIndex
    }
}

private extension Optional where Wrapped == [WordTimestamp] {
    var orEmpty: [WordTimestamp] { self ?? [] }
}
