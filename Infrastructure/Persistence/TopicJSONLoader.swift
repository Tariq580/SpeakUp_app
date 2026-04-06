import Foundation

enum TopicJSONLoader {
    static func loadFromBundle(fileName: String = "topics") -> [Topic]? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([TopicRow].self, from: data) else {
            return nil
        }

        return rows.compactMap { row in
            guard let category = Topic.Category(rawValue: row.category) else { return nil }
            return Topic(title: row.title, prompt: row.prompt, category: category)
        }
    }

    private struct TopicRow: Codable {
        let title: String
        let prompt: String
        let category: String
    }
}
