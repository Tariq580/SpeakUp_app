import SwiftUI

struct PauseAnalysisView: View {
    let words: [WordTimestamp]

    private var pauses: [SpeechPause] {
        detectPauses(words: words)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pauses Detected")
                    .font(.headline)
                Spacer()
                Text("\(pauses.count) pauses")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            if words.count < 2 {
                Text("Not enough timing data to calculate pauses.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if pauses.isEmpty {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Great! No significant pauses detected")
                        .foregroundColor(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.green.opacity(0.1))
                .cornerRadius(8)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(pauses) { pause in
                            PauseRow(pause: pause, word: getWordAt(index: pause.afterWordIndex))
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }

    private func getWordAt(index: Int) -> String {
        guard index >= 0 && index < words.count else { return "" }
        return words[index].word
    }

    private func detectPauses(words: [WordTimestamp]) -> [SpeechPause] {
        guard words.count > 1 else { return [] }

        var pauses: [SpeechPause] = []

        for i in 0..<(words.count - 1) {
            let currentEnd = words[i].end
            let nextStart = words[i + 1].start
            let pauseDuration = nextStart - currentEnd

            if pauseDuration > 0.5 {
                pauses.append(SpeechPause(
                    afterWordIndex: i,
                    duration: pauseDuration,
                    timestamp: currentEnd
                ))
            }
        }

        return pauses
    }
}

private struct PauseRow: View {
    let pause: SpeechPause
    let word: String

    private var severity: PauseSeverity {
        if pause.duration > 2.0 {
            return .long
        } else if pause.duration > 1.0 {
            return .medium
        } else {
            return .short
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle.fill")
                .foregroundColor(severity.color)
                .font(.title3)

            VStack(alignment: .leading, spacing: 4) {
                Text("After \"\(word)\"")
                    .font(.subheadline)
                    .foregroundColor(.primary)

                HStack(spacing: 4) {
                    Text("\(String(format: "%.1f", pause.duration))s pause")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text("at \(String(format: "%.1f", pause.timestamp))s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Text(severity.label)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(severity.color.opacity(0.2))
                .foregroundColor(severity.color)
                .cornerRadius(4)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(8)
    }
}

private enum PauseSeverity {
    case short
    case medium
    case long

    var color: Color {
        switch self {
        case .short: return .yellow
        case .medium: return .orange
        case .long: return .red
        }
    }

    var label: String {
        switch self {
        case .short: return "Brief"
        case .medium: return "Noticeable"
        case .long: return "Long"
        }
    }
}
