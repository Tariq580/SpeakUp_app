import SwiftUI

struct WaveformView: View {
    let words: [WordTimestamp]
    let totalDuration: Double
    let audioLevels: [Float]

    private var safeDuration: Double {
        max(totalDuration, words.last?.end ?? 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Audio Waveform")
                .font(.headline)

            if audioLevels.isEmpty {
                Text("Waveform data unavailable.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        HStack(alignment: .bottom, spacing: 1) {
                            ForEach(audioLevels.indices, id: \.self) { index in
                                WaveformBar(
                                    level: audioLevels[index],
                                    maxHeight: geometry.size.height - 8
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

                        ForEach(fillerWords) { word in
                            WordMarker(
                                word: word,
                                totalDuration: safeDuration,
                                totalWidth: geometry.size.width,
                                height: geometry.size.height
                            )
                        }
                    }
                }
                .frame(height: 120)

                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                    Text("Red markers show filler words")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }

    private var fillerWords: [WordTimestamp] {
        words.enumerated().compactMap { index, word in
            FillerWordDetector.isFiller(word: word, in: words, at: index) ? word : nil
        }
    }
}

private struct WaveformBar: View {
    let level: Float
    let maxHeight: CGFloat

    var body: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [AppTheme.Colors.brandYellow.opacity(0.95), AppTheme.Colors.brandOrange.opacity(0.75)],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
            .frame(width: 3, height: CGFloat(max(0.05, min(level, 1))) * maxHeight)
            .cornerRadius(1)
    }
}

private struct WordMarker: View {
    let word: WordTimestamp
    let totalDuration: Double
    let totalWidth: CGFloat
    let height: CGFloat

    private var xPosition: CGFloat {
        CGFloat(word.start / max(totalDuration, 1)) * totalWidth
    }

    var body: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
            Rectangle()
                .fill(Color.red.opacity(0.9))
                .frame(width: 2, height: max(height - 12, 16))
        }
        .offset(x: xPosition)
    }
}

extension WaveformView {
    static func generateMockAudioLevels(duration: Double, sampleCount: Int = 100) -> [Float] {
        guard sampleCount > 0 else { return [] }

        var levels: [Float] = []
        levels.reserveCapacity(sampleCount)

        for i in 0..<sampleCount {
            let normalized = Float(i) / Float(sampleCount)
            let level = sin(normalized * .pi * 4) * 0.5 + 0.5
            levels.append(level * 0.8 + 0.2)
        }

        return levels
    }
}
