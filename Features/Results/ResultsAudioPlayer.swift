import AVFoundation
import Foundation

@MainActor
final class ResultsAudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    @Published var errorMessage: String?

    private var player: AVAudioPlayer?

    func togglePlayback(fileURL: URL) {
        if isPlaying {
            stop()
        } else {
            play(fileURL: fileURL)
        }
    }

    func stop() {
        player?.stop()
        isPlaying = false
    }

    private func play(fileURL: URL) {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            errorMessage = "Recording file not found on device."
            return
        }

        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: fileURL)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
            isPlaying = true
            errorMessage = nil
        } catch {
            errorMessage = "Unable to play this recording."
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.isPlaying = false
        }
    }
}
