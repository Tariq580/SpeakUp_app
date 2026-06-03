import SwiftUI

struct ImprovedSpeechView: View {
    let improvedSpeech: ImprovedSpeech
    let originalTranscript: String
    let isUploadedClip: Bool
    @State private var showingComparison = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "star.fill")
                    .foregroundColor(AppTheme.Colors.brandYellow)
                Text("10/10 Version")
                    .font(.headline)
                Spacer()
                Text("EXAMPLE")
                    .font(.caption)
                    .fontWeight(.bold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.Colors.brandYellowSoft)
                    .foregroundColor(Color.black.opacity(0.8))
                    .cornerRadius(4)
            }

            Text("See what excellence looks like")
                .font(.subheadline)
                .foregroundColor(.secondary)

            BrandSegmentedControl(
                options: [
                    .init(title: "Improved", value: false),
                    .init(title: "Side-by-Side", value: true)
                ],
                selection: $showingComparison
            )

            if showingComparison {
                ComparisonView(
                    original: originalTranscript,
                    improved: improvedSpeech.text,
                    isUploadedClip: isUploadedClip
                )
            } else {
                ImprovedTextView(improvedSpeech: improvedSpeech)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

private struct ImprovedTextView: View {
    let improvedSpeech: ImprovedSpeech
    @State private var showExplanation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                Text(improvedSpeech.text)
                    .font(.body)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "F0FFF0"))
                    .cornerRadius(10)
            }
            .frame(maxHeight: 300)

            Button(action: { withAnimation { showExplanation.toggle() } }) {
                HStack {
                    Image(systemName: "lightbulb.fill")
                        .foregroundColor(AppTheme.Colors.brandOrange)
                    Text(showExplanation ? "Hide Changes" : "What was improved?")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Spacer()
                    Image(systemName: showExplanation ? "chevron.up" : "chevron.down")
                }
                .padding()
                .background(AppTheme.Colors.brandYellowSoft.opacity(0.55))
                .cornerRadius(8)
            }
            .foregroundStyle(AppTheme.Colors.textPrimary)

            if showExplanation {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Key Improvements", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.green)

                    Text(improvedSpeech.improvements)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(8)
                .transition(.opacity)
            }
        }
    }
}

private struct ComparisonView: View {
    let original: String
    let improved: String
    let isUploadedClip: Bool

    var body: some View {
        HStack(spacing: 12) {
            comparisonColumn(
                title: isUploadedClip ? "Original Clip" : "Your Version",
                icon: "xmark.circle.fill",
                iconColor: .red,
                background: Color.red.opacity(0.06),
                text: original
            )

            Divider()

            comparisonColumn(
                title: "10/10 Version",
                icon: "checkmark.circle.fill",
                iconColor: .green,
                background: Color(hex: "F0FFF0"),
                text: improved
            )
        }
    }

    @ViewBuilder
    private func comparisonColumn(
        title: String,
        icon: String,
        iconColor: Color,
        background: Color,
        text: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(iconColor)
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.Colors.textPrimary)
            }

            ScrollView {
                Text(text)
                    .font(.caption)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(background)
                    .cornerRadius(6)
            }
            .frame(maxHeight: 250)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
