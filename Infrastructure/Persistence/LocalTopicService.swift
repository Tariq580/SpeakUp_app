import Foundation

final class LocalTopicService: TopicServiceProtocol {
    private let customKey = "speakup.custom_topics"
    private let userDefaults: UserDefaults
    private let bundledTopics: [Topic]

    init(userDefaults: UserDefaults = .standard, bundledTopics: [Topic]? = nil) {
        self.userDefaults = userDefaults
        self.bundledTopics = bundledTopics ?? TopicJSONLoader.loadFromBundle() ?? TopicSeed.defaultTopics
    }

    func allTopics() -> [Topic] {
        bundledTopics + customTopics()
    }

    func topics(for category: Topic.Category) -> [Topic] {
        allTopics().filter { $0.category == category }
    }

    func featuredTopics(limit: Int = 5) -> [Topic] {
        let featured = allTopics().filter { $0.isFeatured == true }
        if !featured.isEmpty {
            return Array(featured.prefix(max(limit, 1)))
        }
        return Array(allTopics().prefix(max(limit, 1)))
    }

    func randomTopic() -> Topic {
        allTopics().randomElement() ?? Topic(
            title: "Quick Intro",
            prompt: "Introduce yourself in 60 seconds.",
            category: .conversational,
            iconEmoji: "🗣️",
            difficulty: .easy,
            isFeatured: true
        )
    }

    func addCustomTopic(title: String, prompt: String) {
        var items = customTopics()
        items.append(Topic(title: title, prompt: prompt, category: .custom, iconEmoji: "✏️", difficulty: .medium))
        if let data = try? JSONEncoder().encode(items) {
            userDefaults.set(data, forKey: customKey)
        }
    }

    private func customTopics() -> [Topic] {
        guard let data = userDefaults.data(forKey: customKey),
              let topics = try? JSONDecoder().decode([Topic].self, from: data) else {
            return []
        }
        return topics
    }
}
