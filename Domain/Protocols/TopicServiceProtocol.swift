import Foundation

protocol TopicServiceProtocol {
    func allTopics() -> [Topic]
    func topics(for category: Topic.Category) -> [Topic]
    func featuredTopics(limit: Int) -> [Topic]
    func randomTopic() -> Topic
    func addCustomTopic(title: String, prompt: String)
}
