import SwiftUI

struct TranscriptHighlightView: View {
    let words: [WordTimestamp]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Transcript")
                .font(.headline)
                .foregroundColor(.primary)

            if words.isEmpty {
                Text("Transcript timing data will appear after processing.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                ScrollView {
                    FlowLayout(spacing: 6) {
                        ForEach(Array(words.enumerated()), id: \.element.id) { index, word in
                            WordChip(word: word, isFiller: FillerWordDetector.isFiller(word: word, in: words, at: index))
                        }
                    }
                }
                .frame(maxHeight: 200)
            }

            HStack(spacing: 20) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.red.opacity(0.25))
                        .frame(width: 12, height: 12)
                    Text("Filler words")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 4) {
                    Circle()
                        .fill(AppTheme.Colors.brandYellowSoft)
                        .frame(width: 12, height: 12)
                    Text("Regular words")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.top, 8)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

private struct WordChip: View {
    let word: WordTimestamp
    let isFiller: Bool

    var body: some View {
        Text(word.word)
            .font(.body)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isFiller ? Color.red.opacity(0.14) : AppTheme.Colors.brandYellowSoft.opacity(0.55))
            .foregroundColor(isFiller ? .red : AppTheme.Colors.textPrimary)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isFiller ? Color.red.opacity(0.25) : Color.clear, lineWidth: 1)
            )
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(
            in: proposal.replacingUnspecifiedDimensions().width,
            subviews: subviews,
            spacing: spacing
        )
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(
            in: bounds.width,
            subviews: subviews,
            spacing: spacing
        )

        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + result.positions[index].x, y: bounds.minY + result.positions[index].y),
                proposal: .unspecified
            )
        }
    }

    struct FlowResult {
        var size: CGSize
        var positions: [CGPoint]

        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var positions: [CGPoint] = []
            var size: CGSize = .zero
            var x: CGFloat = 0
            var y: CGFloat = 0
            var lineHeight: CGFloat = 0

            for subview in subviews {
                let subviewSize = subview.sizeThatFits(.unspecified)

                if x + subviewSize.width > maxWidth {
                    x = 0
                    y += lineHeight + spacing
                    lineHeight = 0
                }

                positions.append(CGPoint(x: x, y: y))
                lineHeight = max(lineHeight, subviewSize.height)
                x += subviewSize.width + spacing
                size.width = max(size.width, x)
            }

            size.height = y + lineHeight
            self.size = size
            self.positions = positions
        }
    }
}
