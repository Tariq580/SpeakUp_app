import Foundation

@MainActor
final class TopicSelectionViewModel: ObservableObject {
    @Published var groupedTopics: [Topic.Category: [Topic]] = [:]
    @Published var customTitle = ""
    @Published var customPrompt = ""
    @Published var visibleCountByCategory: [Topic.Category: Int] = [:]

    private let pageSize = 5

    func load(using service: TopicServiceProtocol) {
        var result: [Topic.Category: [Topic]] = [:]
        for category in Topic.Category.allCases where category != .custom {
            result[category] = service.topics(for: category)
        }
        let custom = service.topics(for: .custom)
        if !custom.isEmpty {
            result[.custom] = custom
        }
        groupedTopics = result

        for (category, topics) in result {
            let total = topics.count
            visibleCountByCategory[category] = min(adjustedInitialVisibleCount(forTotal: total), total)
        }
    }

    func visibleTopics(for category: Topic.Category) -> [Topic] {
        let topics = groupedTopics[category] ?? []
        let visibleCount = visibleCountByCategory[category] ?? adjustedInitialVisibleCount(forTotal: topics.count)
        return Array(topics.prefix(visibleCount))
    }

    func remainingCount(for category: Topic.Category) -> Int {
        let total = groupedTopics[category]?.count ?? 0
        let visible = visibleCountByCategory[category] ?? adjustedInitialVisibleCount(forTotal: total)
        return max(total - visible, 0)
    }

    func canLoadMore(_ category: Topic.Category) -> Bool {
        remainingCount(for: category) > 2
    }

    func loadMore(for category: Topic.Category) {
        let total = groupedTopics[category]?.count ?? 0
        let current = visibleCountByCategory[category] ?? adjustedInitialVisibleCount(forTotal: total)
        visibleCountByCategory[category] = min(current + pageSize, total)
    }

    func addCustom(using service: TopicServiceProtocol) {
        let title = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !title.isEmpty, !prompt.isEmpty else { return }

        service.addCustomTopic(title: title, prompt: prompt)
        customTitle = ""
        customPrompt = ""
        load(using: service)
    }

    private func adjustedInitialVisibleCount(forTotal total: Int) -> Int {
        if total - pageSize <= 2 {
            return total
        }
        return pageSize
    }
}
