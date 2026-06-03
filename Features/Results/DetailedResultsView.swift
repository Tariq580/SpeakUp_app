import SwiftUI

struct DetailedResultsView: View {
    enum Section: String, CaseIterable, Identifiable {
        case transcript = "Transcript"
        case timing = "Timing"

        var id: String { rawValue }
    }

    @EnvironmentObject private var environment: AppEnvironment

    let session: PracticeSession

    @State private var selectedSection: Section = .transcript
    @State private var workingSession: PracticeSession
    @State private var isLoadingDetailedInsights = false
    @State private var loadErrorMessage: String?

    init(session: PracticeSession) {
        self.session = session
        _workingSession = State(initialValue: session)
    }

    private var words: [WordTimestamp] {
        if let existing = workingSession.wordTimestamps, !existing.isEmpty {
            return existing
        }
        return WordTimestamp.estimateFromTranscript(workingSession.transcript, totalDuration: workingSession.durationSec)
    }

    private var safeDuration: Double {
        max(workingSession.durationSec, words.last?.end ?? 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BrandSegmentedControl(
                        options: [
                            .init(title: Section.transcript.rawValue, value: Section.transcript),
                            .init(title: Section.timing.rawValue, value: Section.timing)
                        ],
                        selection: $selectedSection
                    )

                    switch selectedSection {
                    case .transcript:
                        TranscriptHighlightView(words: words)
                        WaveformView(
                            words: words,
                            totalDuration: safeDuration,
                            audioLevels: WaveformView.generateMockAudioLevels(duration: safeDuration, sampleCount: 120)
                        )

                    case .timing:
                        if isLoadingDetailedInsights {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Loading detailed timing insights...")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                        } else if let loadErrorMessage {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(loadErrorMessage)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.Colors.textSecondary)

                                Button("Retry") {
                                    Task {
                                        await loadDetailedInsights(force: true)
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.Colors.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                        } else {
                            SpeechTimelineView(words: words, totalDuration: safeDuration)
                            PauseAnalysisView(words: words)
                        }
                    }
                }
                .padding()
            }
            .background(AppTheme.Colors.background)
            .navigationTitle("Detailed Insights")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: selectedSection) {
                guard selectedSection == .timing else { return }
                await loadDetailedInsights(force: false)
            }
        }
    }

    private func loadDetailedInsights(force: Bool) async {
        guard !isLoadingDetailedInsights else { return }
        if !force, !workingSession.wordTimestamps.orEmpty.isEmpty { return }
        guard !workingSession.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard FileManager.default.fileExists(atPath: workingSession.audioFileURL.path) else {
            loadErrorMessage = "The original recording file is missing, so detailed timing insights cannot be loaded."
            return
        }

        isLoadingDetailedInsights = true
        loadErrorMessage = nil

        do {
            let detailed = try await environment.detailedInsightsService.fetchDetailedInsights(
                audioURL: workingSession.audioFileURL,
                topicTitle: workingSession.topicTitle,
                durationSec: workingSession.durationSec,
                source: workingSession.source,
                clipLabel: workingSession.clipLabel,
                clipContext: workingSession.clipContext
            )

            let updatedSession = PracticeSession(
                id: workingSession.id,
                topicId: workingSession.topicId,
                topicTitle: workingSession.topicTitle,
                createdAt: workingSession.createdAt,
                durationSec: workingSession.durationSec,
                audioFileName: workingSession.audioFileName,
                transcript: detailed.transcript,
                analysis: detailed.analysis ?? workingSession.analysis,
                wordTimestamps: detailed.wordTimestamps,
                status: detailed.analysis != nil ? .analyzed : workingSession.status,
                source: workingSession.source,
                clipLabel: workingSession.clipLabel,
                clipContext: workingSession.clipContext
            )

            workingSession = updatedSession
            try? environment.sessionStore.update(session: updatedSession)
            loadErrorMessage = nil
            isLoadingDetailedInsights = false
        } catch {
            print("Detailed insights fetch failed: \(error)")
            loadErrorMessage = "Detailed timing fetch failed: \(error.localizedDescription)"
            isLoadingDetailedInsights = false
        }
    }
}

private extension Optional where Wrapped == [WordTimestamp] {
    var orEmpty: [WordTimestamp] { self ?? [] }
}
