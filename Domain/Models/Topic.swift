import Foundation

struct Topic: Identifiable, Codable, Hashable {
    enum Category: String, Codable, CaseIterable {
        case professional
        case conversational
        case creative
        case custom

        var title: String {
            switch self {
            case .professional: return "Professional"
            case .conversational: return "Conversational"
            case .creative: return "Creative"
            case .custom: return "Custom"
            }
        }

        var icon: String {
            switch self {
            case .professional: return "briefcase.fill"
            case .conversational: return "bubble.left.and.bubble.right.fill"
            case .creative: return "sparkles"
            case .custom: return "pencil.and.outline"
            }
        }
    }

    enum Difficulty: String, Codable, CaseIterable {
        case easy
        case medium
        case advanced
    }

    let id: UUID
    let title: String
    let prompt: String
    let category: Category
    let iconEmoji: String?
    let difficulty: Difficulty?
    let isFeatured: Bool?

    init(
        id: UUID = UUID(),
        title: String,
        prompt: String,
        category: Category,
        iconEmoji: String? = nil,
        difficulty: Difficulty? = nil,
        isFeatured: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.category = category
        self.iconEmoji = iconEmoji
        self.difficulty = difficulty
        self.isFeatured = isFeatured
    }

    var symbolName: String {
        let lower = title.lowercased()

        switch lower {
        case let value where value.contains("interview"):
            return "person.crop.rectangle"
        case let value where value.contains("elevator"):
            return "lightbulb.fill"
        case let value where value.contains("project"):
            return "chart.line.uptrend.xyaxis"
        case let value where value.contains("meeting"):
            return "person.3.fill"
        case let value where value.contains("client"):
            return "person.2.fill"
        case let value where value.contains("network"):
            return "person.2.fill"
        case let value where value.contains("performance"):
            return "rosette"
        case let value where value.contains("difficult") || value.contains("conflict"):
            return "bubble.left.and.exclamationmark.bubble.right.fill"
        case let value where value.contains("weekend"):
            return "sun.max.fill"
        case let value where value.contains("hobby"):
            return "figure.run"
        case let value where value.contains("travel"):
            return "airplane"
        case let value where value.contains("book"):
            return "book.fill"
        case let value where value.contains("routine"):
            return "calendar"
        case let value where value.contains("lesson"):
            return "brain.head.profile"
        case let value where value.contains("persuasive"):
            return "megaphone.fill"
        case let value where value.contains("debate"):
            return "scale.3d"
        case let value where value.contains("teach"):
            return "graduationcap.fill"
        case let value where value.contains("motivational"):
            return "flame.fill"
        case let value where value.contains("future"):
            return "sparkles"
        case let value where value.contains("toast"):
            return "wineglass.fill"
        default:
            switch category {
            case .professional: return "briefcase.fill"
            case .conversational: return "bubble.left.and.bubble.right.fill"
            case .creative: return "sparkles"
            case .custom: return "pencil.and.outline"
            }
        }
    }
}
