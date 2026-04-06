import SwiftUI
import UIKit

enum AppTheme {
    enum Colors {
        static let primary = Color(hex: "FFD00B")
        static let secondary = Color(hex: "FF9F0A")

        static let brandYellow = Color(hex: "FFD00B")
        static let brandYellowSoft = Color(hex: "FFF7CC")
        static let brandOrange = Color(hex: "FF9F0A")
        static let brandTintBg = Color(hex: "FFFBF5")
        static let brandBorder = Color(hex: "FFE082")

        static let success = Color(hex: "10B981")
        static let warning = Color(hex: "F59E0B")
        static let danger = Color(hex: "EF4444")

        static let background = Color(hex: "F5F6FA")
        static let textPrimary = Color(hex: "1F2937")
        static let textSecondary = Color(hex: "6B7280")
        static let card = Color.white
    }

    enum Typography {
        static let screenTitle = Font.system(size: 28, weight: .bold, design: .default)
        static let sectionTitle = Font.system(size: 20, weight: .semibold, design: .default)
        static let sectionHeader = Font.system(size: 17, weight: .semibold, design: .default)
        static let cardTitle = Font.system(size: 16, weight: .semibold, design: .default)
        static let body = Font.system(size: 15, weight: .regular, design: .default)
        static let bodyStrong = Font.system(size: 15, weight: .semibold, design: .default)
        static let meta = Font.system(size: 13, weight: .regular, design: .default)
        static let button = Font.system(size: 17, weight: .semibold, design: .default)
        static let heroScore = Font.system(size: 54, weight: .bold, design: .rounded)
    }

    enum Spacing {
        static let pageHorizontal: CGFloat = 16
        static let pageVertical: CGFloat = 16
        static let section: CGFloat = 16
        static let card: CGFloat = 12
        static let cardHorizontal: CGFloat = 16
        static let cardVertical: CGFloat = 14
    }

    enum CornerRadius {
        static let card: CGFloat = 12
        static let button: CGFloat = 14
    }
}

enum AppHaptics {
    @MainActor static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @MainActor static func recordStart() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @MainActor static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    @MainActor static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    @MainActor static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)

        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 255, 255)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}
