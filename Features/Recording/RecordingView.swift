import SwiftUI

struct RecordingView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var recorder: LocalRecordingService
    @StateObject private var viewModel = RecordingViewModel()
    @State private var showingResults = false
    @State private var showingProcessingScreen = false
    @State private var interruptionAlertMessage: String?
    @State private var didAppear = false
    @State private var currentTopic: Topic

    private let initialTopic: Topic
    private let allowsTopicRefresh: Bool

    init(topic: Topic, allowsTopicRefresh: Bool = false) {
        self.initialTopic = topic
        self.allowsTopicRefresh = allowsTopicRefresh
        _currentTopic = State(initialValue: topic)
    }

    private var maxDurationSec: TimeInterval {
        let configured = TimeInterval(environment.settingsStore.load().maxRecordingLengthSec)
        return min(max(configured, 60), 180)
    }

    private var recordingProgress: Double {
        min(max(recorder.elapsedTime / maxDurationSec, 0), 1)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Recording")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, alignment: .center)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Your topic")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .top, spacing: 10) {
                        Text(currentTopic.prompt)
                        .font(.title3)
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Selected prompt: \(currentTopic.prompt)")

                        if allowsTopicRefresh {
                            Button {
                                refreshSurpriseTopic()
                            } label: {
                                Image(systemName: "shuffle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.Colors.brandYellow)
                            }
                            .buttonStyle(.plain)
                            .disabled(recorder.isRecording || viewModel.isProcessing)
                            .accessibilityLabel("Get another surprise topic")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LiveWaveformIndicator(
                    averagePowerLevel: recorder.averagePowerLevel,
                    isRecording: recorder.isRecording
                )
                .padding(.top, 8)
                .padding(.bottom, 6)

                Text(AppFormatters.mmss(recorder.elapsedTime))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .accessibilityLabel("Elapsed time")
                    .accessibilityValue(AppFormatters.mmss(recorder.elapsedTime))

                if recorder.isRecording {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.Colors.brandYellowSoft)
                                .frame(height: 8)
                            Capsule()
                                .fill(AppTheme.Colors.brandYellow)
                                .frame(width: geometry.size.width * recordingProgress, height: 8)
                                .animation(.linear(duration: 0.15), value: recordingProgress)
                        }
                    }
                    .frame(height: 8)
                    .padding(.horizontal, 36)
                }

                Text(recorder.isRecording ? "Recording in progress" : "Tap start to begin")
                    .foregroundStyle(.secondary)
                    .animation(.easeInOut(duration: 0.2), value: recorder.isRecording)

                Text("Max length: \(AppFormatters.durationMinutesLabel(maxDurationSec))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundColor(Color(hex: "FFB800"))
                        Text("Tips")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        TipRow(text: "Speak clearly and slowly")
                        TipRow(text: "Take your time")
                        TipRow(text: "Pause instead of using filler words")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(hex: "FFB800").opacity(0.12))
                )

                if !showingProcessingScreen, let error = viewModel.errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Error: \(error)")
                }

                if recorder.isRecording {
                    PrimaryButton(title: "Stop & Analyze", icon: "stop.fill") {
                        viewModel.stopAndProcess(
                            topic: currentTopic,
                            maxDurationSec: maxDurationSec,
                            recorder: recorder,
                            sessionStore: environment.sessionStore,
                            transcriptionService: environment.transcriptionService,
                            analysisService: environment.analysisService
                        )
                    }
                    .accessibilityHint("Stops recording and starts processing")

                    Button("Cancel") {
                        viewModel.cancel(using: recorder)
                    }
                    .foregroundStyle(.red)
                    .accessibilityHint("Cancel and discard this recording")
                } else {
                    PrimaryButton(title: "Start Recording", icon: "mic.fill") {
                        viewModel.handleStart(using: recorder)
                    }
                    .accessibilityHint("Starts recording from microphone")
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 48)
            .opacity(didAppear ? 1 : 0.96)
            .offset(y: didAppear ? 0 : 8)
            .animation(.easeOut(duration: 0.35), value: didAppear)
        }
        .scrollIndicators(.hidden)
        .background(AppTheme.Colors.background.ignoresSafeArea())
        .onAppear {
            didAppear = true
            resetRecordingScreenIfNeeded()
        }
        .onReceive(recorder.$elapsedTime) { time in
            if recorder.isRecording, time >= maxDurationSec {
                viewModel.stopAndProcess(
                    topic: currentTopic,
                    maxDurationSec: maxDurationSec,
                    recorder: recorder,
                    sessionStore: environment.sessionStore,
                    transcriptionService: environment.transcriptionService,
                    analysisService: environment.analysisService
                )
            }
        }
        .onReceive(recorder.$interruptionNotice.compactMap { $0 }) { message in
            interruptionAlertMessage = message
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
        .onChange(of: showingResults) { isShowing in
            if !isShowing {
                resetRecordingScreenIfNeeded()
            }
        }
        .alert("Minimum recording length is 10 seconds.", isPresented: $viewModel.showMinimumDurationError) {
            Button("OK", role: .cancel) {}
        }
        .alert("Recording Interrupted", isPresented: Binding(get: { interruptionAlertMessage != nil }, set: { if !$0 { interruptionAlertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(interruptionAlertMessage ?? "")
        }
        .navigationDestination(isPresented: $showingResults) {
            if let session = viewModel.completedSession {
                ResultsView(session: session)
            }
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
    }

    private func refreshSurpriseTopic() {
        let candidates = environment.topicService.allTopics().filter { $0.id != currentTopic.id }
        guard let nextTopic = candidates.randomElement() else { return }
        AppHaptics.tap()
        currentTopic = nextTopic
    }

    private func resetRecordingScreenIfNeeded() {
        let shouldReset = viewModel.completedSession != nil || viewModel.processingSession != nil || recorder.elapsedTime > 0 || recorder.averagePowerLevel > -160
        guard shouldReset, !showingProcessingScreen else { return }
        currentTopic = initialTopic
        viewModel.resetScreenState(using: recorder)
    }
}

private struct TipRow: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(Color(hex: "FFB800"))
                .frame(width: 4, height: 4)
                .padding(.top, 7)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppTheme.Colors.textSecondary)
        }
    }
}

struct RecordingProcessingView: View {
    @ObservedObject var viewModel: RecordingViewModel
    let onRetry: () -> Void
    let onBackToRecording: () -> Void

    private let orderedStages: [RecordingViewModel.ProcessingStage] = [.uploading, .transcribing, .analyzing, .almostDone]

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            VStack {
                Spacer()

                VStack(spacing: 18) {
                    Image("PaywallIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Text("Processing your speech")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(AppTheme.Colors.textPrimary)

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(orderedStages.enumerated()), id: \.offset) { index, stage in
                            HStack(alignment: .center, spacing: 12) {
                                stageIcon(for: stage, index: index)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stage.rawValue)
                                        .font(.subheadline.weight(stage == viewModel.processingStage ? .semibold : .regular))
                                        .foregroundStyle(textColor(for: stage))

                                    if stage == viewModel.processingStage && viewModel.isProcessing {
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
                    .padding(20)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AppTheme.Colors.brandTintBg)
                    )
                    .padding(.horizontal, 24)

                    if !viewModel.isProcessing, let errorMessage = viewModel.errorMessage {
                        VStack(spacing: 14) {
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)

                            if viewModel.canRetryProcessing {
                                PrimaryButton(title: "Retry", icon: "arrow.clockwise") {
                                    onRetry()
                                }
                                .padding(.horizontal, 24)
                            }

                            Button("Back to Recording") {
                                onBackToRecording()
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.Colors.textSecondary)
                        }
                    }
                }

                Spacer()
            }
            .padding(.vertical, 36)
        }
    }

    @ViewBuilder
    private func stageIcon(for stage: RecordingViewModel.ProcessingStage, index: Int) -> some View {
        if isCompleted(stage) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(AppTheme.Colors.success)
        } else if stage == viewModel.processingStage && viewModel.isProcessing {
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
    }

    private func isCompleted(_ stage: RecordingViewModel.ProcessingStage) -> Bool {
        guard let currentIndex = orderedStages.firstIndex(of: viewModel.processingStage),
              let stageIndex = orderedStages.firstIndex(of: stage) else {
            return false
        }
        return stageIndex < currentIndex || (viewModel.didCompleteProcessingStages && stageIndex <= currentIndex)
    }

    private func textColor(for stage: RecordingViewModel.ProcessingStage) -> Color {
        if isCompleted(stage) || (stage == viewModel.processingStage && viewModel.isProcessing) {
            return AppTheme.Colors.textPrimary
        }
        return AppTheme.Colors.textSecondary
    }
}
