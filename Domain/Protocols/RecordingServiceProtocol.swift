import Foundation

@MainActor
protocol RecordingServiceProtocol: AnyObject {
    var isRecording: Bool { get }
    var elapsedTime: TimeInterval { get }
    var averagePowerLevel: Float { get }

    func requestPermission() async -> Bool
    func startRecording() throws
    func stopRecording() throws -> RecordingResult
    func cancelRecording()
    func resetState()
}

struct RecordingResult {
    let fileURL: URL
    let duration: TimeInterval
}
