import SwiftUI

struct VocabularyEnhancementView: View {
    let enhancements: [VocabularyEnhancement]
    let isUploadedClip: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "text.book.closed.fill")
                    .foregroundColor(AppTheme.Colors.brandYellow)
                Text("Vocabulary Enhancement")
                    .font(.headline)
            }

            Text("Upgrade your word choice")
                .font(.subheadline)
                .foregroundColor(.secondary)

            ForEach(enhancements) { enhancement in
                VocabularyCard(enhancement: enhancement, isUploadedClip: isUploadedClip)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

private struct VocabularyCard: View {
    let enhancement: VocabularyEnhancement
    let isUploadedClip: Bool
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isUploadedClip ? "Speaker said:" : "You said:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text("\"\(enhancement.original)\"")
                    .font(.body)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.1))
                    .foregroundColor(.red)
                    .cornerRadius(6)
            }

            if !enhancement.alternatives.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Try instead:")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    ForEach(enhancement.alternatives, id: \.self) { alternative in
                        Text("\"\(alternative)\"")
                            .font(.body)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.green.opacity(0.1))
                            .foregroundColor(.green)
                            .cornerRadius(6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(action: { withAnimation { isExpanded.toggle() } }) {
                HStack(spacing: 8) {
                    Text(isExpanded ? "Why?" : "Why is this better?")
                        .font(.caption.weight(.semibold))
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(AppTheme.Colors.brandOrange)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(AppTheme.Colors.brandYellowSoft)
                )
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    if !enhancement.reason.isEmpty {
                        Text(enhancement.reason)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !enhancement.context.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Context:")
                                .font(.caption)
                                .fontWeight(.semibold)
                            Text(enhancement.context)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .italic()
                        }
                        .padding(.top, 4)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.Colors.brandTintBg)
        .cornerRadius(10)
    }
}
