import SwiftUI

struct ScoreBadge: View {
    let score: Double

    var body: some View {
        Text(String(format: "%.1f/10", score))
            .font(.headline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch score {
        case 8.5...10:
            return AppTheme.Colors.success
        case 7..<8.5:
            return AppTheme.Colors.brandYellow
        case 5..<7:
            return AppTheme.Colors.brandOrange
        default:
            return AppTheme.Colors.danger
        }
    }
}
