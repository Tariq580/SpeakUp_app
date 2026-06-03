import SwiftUI

struct SpeechTimelineView: View {
    let words: [WordTimestamp]
    let totalDuration: Double

    private var safeDuration: Double {
        max(totalDuration, words.last?.end ?? 1)
    }

    private var tickInterval: Int {
        safeDuration > 60 ? 10 : 5
    }

    private var tickValues: [Int] {
        var values = Array(stride(from: 0, through: Int(safeDuration), by: max(tickInterval, 1)))
        if values.last != Int(safeDuration) {
            values.append(Int(safeDuration))
        }
        return values
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Speech Timeline")
                .font(.headline)

            if words.isEmpty {
                Text("No word timing data available yet.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.1))
                            .frame(height: 80)

                        ForEach(tickValues, id: \.self) { second in
                            let ratio = CGFloat(Double(second) / max(safeDuration, 1))
                            Rectangle()
                                .fill(Color.gray.opacity(0.22))
                                .frame(width: 1, height: 80)
                                .offset(x: ratio * geometry.size.width)
                        }

                        ForEach(Array(words.enumerated()), id: \.element.id) { index, word in
                            TimelineWordBar(
                                word: word,
                                isFiller: FillerWordDetector.isFiller(word: word, in: words, at: index),
                                totalDuration: safeDuration,
                                totalWidth: geometry.size.width
                            )
                            .offset(y: 16)
                        }
                    }
                }
                .frame(height: 90)

                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppTheme.Colors.brandYellow)
                            .frame(width: 8, height: 8)
                        Text("Speech")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                        Text("Filler")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Text("0s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(safeDuration / 2))s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(safeDuration))s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

private struct TimelineWordBar: View {
    let word: WordTimestamp
    let isFiller: Bool
    let totalDuration: Double
    let totalWidth: CGFloat

    private var xPosition: CGFloat {
        CGFloat(word.start / max(totalDuration, 1)) * totalWidth
    }

    private var barWidth: CGFloat {
        max(CGFloat(word.duration / max(totalDuration, 1)) * totalWidth, 2)
    }

    var body: some View {
        Rectangle()
            .fill(isFiller ? Color.red : AppTheme.Colors.brandYellow)
            .frame(width: barWidth, height: 48)
            .cornerRadius(2)
            .offset(x: xPosition)
    }
}
