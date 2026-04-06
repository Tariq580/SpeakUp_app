import SwiftUI

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.title3)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(AppTheme.Typography.body)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(AppTheme.Typography.cardTitle)
                    .foregroundStyle(AppTheme.Colors.textPrimary)
            }
            Spacer()
        }
        .padding(.horizontal, AppTheme.Spacing.cardHorizontal)
        .padding(.vertical, AppTheme.Spacing.cardVertical)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(AppTheme.Colors.card)
                .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
        )
    }
}

struct BrandSectionHeader: View {
    let title: String
    let systemIcon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemIcon)
                .foregroundStyle(AppTheme.Colors.brandYellow)
            Text(title)
                .font(AppTheme.Typography.sectionHeader)
                .foregroundStyle(AppTheme.Colors.textPrimary)
        }
    }
}

struct BrandPillButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.Colors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(Color.clear)
                        .overlay(
                            Capsule()
                                .stroke(AppTheme.Colors.brandBorder, lineWidth: 1.2)
                        )
                )
        }
        .buttonStyle(.plain)
    }
}

struct BrandSegmentedControl<Selection: Hashable>: View {
    struct Option: Identifiable {
        let id = UUID()
        let title: String
        let value: Selection
    }

    let options: [Option]
    @Binding var selection: Selection

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options) { option in
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == option.value ? Color.black : AppTheme.Colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(selection == option.value ? AppTheme.Colors.brandYellow : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(Color.white)
                .overlay(
                    Capsule()
                        .stroke(AppTheme.Colors.brandBorder.opacity(0.7), lineWidth: 1)
                )
        )
    }
}

struct EmptyStateCard: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppTheme.Colors.brandYellow)
            Text(title)
                .font(AppTheme.Typography.cardTitle)
                .foregroundStyle(AppTheme.Colors.textPrimary)
            Text(subtitle)
                .font(AppTheme.Typography.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AppTheme.Spacing.cardHorizontal)
        .padding(.vertical, AppTheme.Spacing.cardVertical)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppTheme.Colors.card)
        )
    }
}

struct SummaryStatsCard: View {
    let items: [SummaryItem]

    struct SummaryItem: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let value: String
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach(items) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.icon)
                        .foregroundStyle(AppTheme.Colors.brandYellow)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(AppTheme.Typography.meta)
                            .foregroundStyle(.secondary)
                        Text(item.value)
                            .font(AppTheme.Typography.cardTitle)
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, AppTheme.Spacing.cardHorizontal)
        .padding(.vertical, AppTheme.Spacing.cardVertical)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white)
        )
    }
}

struct MetricProgressBar: View {
    let value: Double
    var color: Color = AppTheme.Colors.brandYellow

    private var clamped: Double {
        min(max(value / 10, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppTheme.Colors.brandYellowSoft)
                    .frame(height: 8)
                Capsule()
                    .fill(color)
                    .frame(width: geometry.size.width * clamped, height: 8)
            }
        }
        .frame(height: 8)
    }
}

struct ScoreRingView: View {
    let score: Double
    var lineWidth: CGFloat = 14

    private var progress: Double { min(max(score / 10, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(AppTheme.Colors.brandYellowSoft, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [AppTheme.Colors.brandYellow, AppTheme.Colors.brandOrange]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Text(String(format: "%.1f/10", score))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(AppTheme.Colors.textPrimary)
        }
        .frame(width: 170, height: 170)
    }
}
