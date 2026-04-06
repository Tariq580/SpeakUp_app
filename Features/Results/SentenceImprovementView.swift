import SwiftUI

struct SentenceImprovementView: View {
    let improvements: [SentenceImprovement]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "text.alignleft")
                    .foregroundColor(AppTheme.Colors.brandYellow)
                Text("Sentence Structure")
                    .font(.headline)
            }

            Text("Improve clarity and impact")
                .font(.subheadline)
                .foregroundColor(.secondary)

            ForEach(improvements) { improvement in
                SentenceCard(improvement: improvement)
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

private struct SentenceCard: View {
    let improvement: SentenceImprovement
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(improvement.original)
                    .font(.subheadline)
                    .lineLimit(isExpanded ? nil : 1)
                    .foregroundStyle(AppTheme.Colors.textPrimary)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation { isExpanded.toggle() }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Original:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.red)
                            .font(.caption)
                    }

                    Text(improvement.original)
                        .font(.body)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.05))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.red.opacity(0.2), lineWidth: 1)
                        )
                }

                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(AppTheme.Colors.brandYellow)
                    .font(.title2)
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Improved:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                    }

                    Text(improvement.improved)
                        .font(.body)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.05))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.green.opacity(0.2), lineWidth: 1)
                        )
                }

                Button(action: { withAnimation { isExpanded.toggle() } }) {
                    HStack {
                        Text("See what was improved")
                            .font(.caption)
                            .foregroundColor(AppTheme.Colors.brandYellow)
                        Image(systemName: "chevron.down")
                            .font(.caption)
                            .foregroundColor(AppTheme.Colors.brandYellow)
                        Spacer()
                    }
                }

                Text(improvement.explanation)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding()
        .background(AppTheme.Colors.brandTintBg)
        .cornerRadius(10)
    }
}
