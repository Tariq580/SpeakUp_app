import Foundation

@MainActor
final class RecordingViewModel: ObservableObject {
    enum ProcessingStage: String, CaseIterable {
        case idle
        case uploading = "Uploading recording..."
        case transcribing = "Transcribing speech..."
        case analyzing = "Analyzing with AI..."
        case almostDone = "Almost done..."
    }

    @Published var isProcessing = false
    @Published var processingStage: ProcessingStage = .idle
    @Published var errorMessage: String?
    @Published var showMinimumDurationError = false
    @Published var completedSession: PracticeSession?
    @Published var showLanguageError = false
    @Published private(set) var processingSession: PracticeSession?
    @Published private(set) var didCompleteProcessingStages = false

    private let minimumDurationSec: TimeInterval = 10

    func handleStart(using recorder: RecordingServiceProtocol) {
        Task {
            let granted = await recorder.requestPermission()
            guard granted else {
                AppHaptics.error()
                errorMessage = "Microphone permission is required to record practice sessions."
                return
            }

            do {
                try recorder.startRecording()
                AppHaptics.recordStart()
            } catch {
                AppHaptics.error()
                errorMessage = error.localizedDescription
            }
        }
    }

    func stopAndProcess(
        topic: Topic,
        maxDurationSec: TimeInterval,
        recorder: RecordingServiceProtocol,
        sessionStore: SessionStoreProtocol,
        transcriptionService: TranscriptionServiceProtocol,
        analysisService: AnalysisServiceProtocol
    ) {
        errorMessage = nil
        showLanguageError = false
        completedSession = nil
        didCompleteProcessingStages = false
        processingStage = .idle

        Task {
            do {
                let result = try recorder.stopRecording()

                guard result.duration >= minimumDurationSec else {
                    AppHaptics.warning()
                    showMinimumDurationError = true
                    try? FileManager.default.removeItem(at: result.fileURL)
                    return
                }

                let safeMaxDuration = min(max(maxDurationSec, 60), 180)
                let session = PracticeSession(
                    id: UUID(),
                    topicId: topic.id,
                    topicTitle: topic.title,
                    createdAt: Date(),
                    durationSec: min(result.duration, safeMaxDuration),
                    audioFileName: result.fileURL.lastPathComponent,
                    transcript: "",
                    analysis: nil,
                    status: .recorded
                )

                try sessionStore.save(session: session)
                processingSession = session

                await process(
                    session: session,
                    audioURL: result.fileURL,
                    sessionStore: sessionStore,
                    transcriptionService: transcriptionService,
                    analysisService: analysisService
                )
            } catch {
                AppHaptics.error()
                errorMessage = error.localizedDescription
            }
        }
    }

    func retryProcessing(
        sessionStore: SessionStoreProtocol,
        transcriptionService: TranscriptionServiceProtocol,
        analysisService: AnalysisServiceProtocol
    ) {
        guard let session = processingSession else {
            AppHaptics.error()
            errorMessage = "No saved recording is available to retry."
            return
        }

        let audioURL = session.audioFileURL
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            AppHaptics.error()
            errorMessage = "Audio file is missing, so processing cannot be retried."
            return
        }

        errorMessage = nil
        showLanguageError = false
        completedSession = nil
        didCompleteProcessingStages = false
        processingStage = .idle

        Task {
            await process(
                session: session,
                audioURL: audioURL,
                sessionStore: sessionStore,
                transcriptionService: transcriptionService,
                analysisService: analysisService
            )
        }
    }

    func cancel(using recorder: RecordingServiceProtocol) {
        recorder.cancelRecording()
        AppHaptics.warning()
    }

    func clearProcessingError() {
        errorMessage = nil
        showLanguageError = false
        didCompleteProcessingStages = false
        processingStage = .idle
    }

    func resetScreenState(using recorder: RecordingServiceProtocol) {
        recorder.resetState()
        isProcessing = false
        processingStage = .idle
        errorMessage = nil
        showMinimumDurationError = false
        completedSession = nil
        showLanguageError = false
        processingSession = nil
        didCompleteProcessingStages = false
    }

    private func process(
        session initialSession: PracticeSession,
        audioURL: URL,
        sessionStore: SessionStoreProtocol,
        transcriptionService: TranscriptionServiceProtocol,
        analysisService: AnalysisServiceProtocol
    ) async {
        var session = initialSession
        isProcessing = true
        didCompleteProcessingStages = false
        processingStage = session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .uploading : .analyzing

        if let progressReporting = transcriptionService as? TranscriptionProgressReporting {
            progressReporting.setProgressHandler { [weak self] event in
                Task { @MainActor in
                    self?.handle(progressEvent: event)
                }
            }
        }
        defer {
            (transcriptionService as? TranscriptionProgressReporting)?.setProgressHandler(nil)
        }

        do {
            if session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                processingStage = .uploading
                (transcriptionService as? TranscriptionContextConfigurable)?
                    .setTranscriptionContext(topicTitle: session.topicTitle, durationSec: session.durationSec)
                let transcriptResponse = try await transcriptionService.transcribe(audioURL: audioURL)


                session = PracticeSession(
                    id: session.id,
                    topicId: session.topicId,
                    topicTitle: session.topicTitle,
                    createdAt: session.createdAt,
                    durationSec: session.durationSec,
                    audioFileName: session.audioFileName,
                    transcript: transcriptResponse.transcript,
                    analysis: nil,
                    wordTimestamps: transcriptResponse.wordTimestamps,
                    status: .transcribed
                )
                processingSession = session
                try sessionStore.update(session: session)
            }

            processingStage = .analyzing
            let analysis = try await analysisService.analyze(
                request: AnalysisRequest(
                    topicTitle: session.topicTitle,
                    durationSec: session.durationSec,
                    transcript: session.transcript
                )
            )

            let analyzedSession = PracticeSession(
                id: session.id,
                topicId: session.topicId,
                topicTitle: session.topicTitle,
                createdAt: session.createdAt,
                durationSec: session.durationSec,
                audioFileName: session.audioFileName,
                transcript: session.transcript,
                analysis: analysis,
                wordTimestamps: session.wordTimestamps,
                status: .analyzed
            )

            processingStage = .almostDone
            try sessionStore.update(session: analyzedSession)
            processingSession = analyzedSession
            didCompleteProcessingStages = true
            isProcessing = false
            AppHaptics.success()

            try? await Task.sleep(nanoseconds: 600_000_000)
            completedSession = analyzedSession
        } catch let backendError as BackendError {
            AppHaptics.warning()
            let failedSession = markFailedIfNeeded(session, store: sessionStore)
            processingSession = failedSession
            isProcessing = false
            didCompleteProcessingStages = false
            errorMessage = backendError.errorDescription ?? "Processing failed."

            switch backendError {
            case .languageNotSupported:
                showLanguageError = true
            }
        } catch let apiError as APIClientError {
            AppHaptics.error()
            let failedSession = markFailedIfNeeded(session, store: sessionStore)
            processingSession = failedSession
            isProcessing = false
            didCompleteProcessingStages = false
            let baseMessage = apiError.errorDescription ?? "Network request failed."
            errorMessage = apiError.isRetryable ? "\(baseMessage) Please retry in a moment." : baseMessage
        } catch {
            AppHaptics.error()
            let failedSession = markFailedIfNeeded(session, store: sessionStore)
            processingSession = failedSession
            isProcessing = false
            didCompleteProcessingStages = false
            errorMessage = error.localizedDescription
        }
    }

    private func handle(progressEvent: TranscriptionProgressEvent) {
        guard isProcessing else { return }

        switch progressEvent {
        case .requestStarted:
            if processingStage == .uploading {
                processingStage = .analyzing
            }
        }
    }

    @discardableResult
    private func markFailedIfNeeded(_ session: PracticeSession, store: SessionStoreProtocol) -> PracticeSession {
        let failed = PracticeSession(
            id: session.id,
            topicId: session.topicId,
            topicTitle: session.topicTitle,
            createdAt: session.createdAt,
            durationSec: session.durationSec,
            audioFileName: session.audioFileName,
            transcript: session.transcript,
            analysis: session.analysis,
            wordTimestamps: session.wordTimestamps,
            status: .failed
        )
        try? store.update(session: failed)
        return failed
    }
}
