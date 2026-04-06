import AVFoundation
import Foundation

@MainActor
final class LocalRecordingService: NSObject, ObservableObject, RecordingServiceProtocol {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsedTime: TimeInterval = 0
    @Published private(set) var averagePowerLevel: Float = -160
    @Published var interruptionNotice: String?

    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?
    private var startDate: Date?

    override init() {
        super.init()
        observeAudioSessionEvents()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func startRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)

        let url = Self.makeFileURL()
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder?.isMeteringEnabled = true
        recorder?.record()

        interruptionNotice = nil
        startDate = Date()
        isRecording = true
        startMetering()
    }

    func stopRecording() throws -> RecordingResult {
        guard let recorder, let startDate else {
            throw RecordingError.notRecording
        }

        recorder.stop()
        let duration = Date().timeIntervalSince(startDate)
        stopMetering()
        isRecording = false
        elapsedTime = duration

        return RecordingResult(fileURL: recorder.url, duration: duration)
    }

    func cancelRecording() {
        guard let recorder else {
            resetState()
            return
        }
        recorder.stop()
        try? FileManager.default.removeItem(at: recorder.url)
        resetState()
    }

    func resetState() {
        recorder?.stop()
        recorder = nil
        stopMetering()
        startDate = nil
        isRecording = false
        elapsedTime = 0
        averagePowerLevel = -160
        interruptionNotice = nil
    }

    private func startMetering() {
        stopMetering()
        meterTimer = Timer.scheduledTimer(timeInterval: 0.1, target: self, selector: #selector(updateMeterTick), userInfo: nil, repeats: true)
    }

    @objc private func updateMeterTick() {
        guard let recorder, let startDate else { return }
        recorder.updateMeters()
        averagePowerLevel = recorder.averagePower(forChannel: 0)
        elapsedTime = Date().timeIntervalSince(startDate)
    }

    private func stopMetering() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func observeAudioSessionEvents() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard isRecording else { return }

        cancelRecording()
        interruptionNotice = "Recording stopped because of an interruption (call or other audio event). Please start again."

        if let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
           AVAudioSession.InterruptionType(rawValue: value) == .ended {
            interruptionNotice = "Audio interruption ended. You can start a new recording now."
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard isRecording else { return }

        guard let value = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: value) else {
            return
        }

        if reason == .oldDeviceUnavailable {
            cancelRecording()
            interruptionNotice = "Audio route changed (for example, headphones disconnected). Recording was stopped for safety."
        }
    }

    private static func makeFileURL() -> URL {
        let fileName = "practice-\(UUID().uuidString).m4a"
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }
}

enum RecordingError: LocalizedError {
    case notRecording

    var errorDescription: String? {
        switch self {
        case .notRecording:
            return "Recording has not started yet."
        }
    }
}
