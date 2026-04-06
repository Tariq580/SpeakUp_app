import Foundation

enum TopicSeed {
    static let defaultTopics: [Topic] = [
        Topic(title: "Job Interview", prompt: "Explain why you are the best candidate for your dream role.", category: .professional, iconEmoji: "🎤", difficulty: .medium, isFeatured: true),
        Topic(title: "Elevator Pitch", prompt: "Describe what you do in 60 seconds.", category: .professional, iconEmoji: "💡", difficulty: .easy, isFeatured: true),
        Topic(title: "Project Update", prompt: "Give a concise project update with next steps.", category: .professional, iconEmoji: "📈", difficulty: .easy, isFeatured: true),
        Topic(title: "Meeting Recommendation", prompt: "Present one clear recommendation to your team in under 2 minutes.", category: .professional, iconEmoji: "🧭", difficulty: .medium, isFeatured: true),
        Topic(title: "Client Introduction", prompt: "Introduce your company and value clearly to a new client.", category: .professional, iconEmoji: "🤝", difficulty: .medium, isFeatured: true),

        Topic(title: "Networking Intro", prompt: "Introduce yourself at a networking event.", category: .professional, iconEmoji: "👋", difficulty: .easy),
        Topic(title: "Performance Highlight", prompt: "Summarize your top achievement from this month.", category: .professional, iconEmoji: "🏆", difficulty: .medium),
        Topic(title: "Difficult Conversation", prompt: "Role-play a respectful conversation to resolve a conflict.", category: .professional, iconEmoji: "🗨️", difficulty: .advanced),

        Topic(title: "Weekend Story", prompt: "Tell a short story about your weekend with a clear beginning, middle, and end.", category: .conversational, iconEmoji: "🌤️", difficulty: .easy),
        Topic(title: "Favorite Hobby", prompt: "Convince someone to try your favorite hobby.", category: .conversational, iconEmoji: "🎯", difficulty: .easy),
        Topic(title: "Travel Memory", prompt: "Describe a memorable travel experience with vivid details.", category: .conversational, iconEmoji: "✈️", difficulty: .medium),
        Topic(title: "Book Recommendation", prompt: "Recommend a book and explain why it matters.", category: .conversational, iconEmoji: "📚", difficulty: .medium),
        Topic(title: "Daily Routine", prompt: "Explain your daily routine in a clear, engaging way.", category: .conversational, iconEmoji: "⏰", difficulty: .easy),
        Topic(title: "Lesson Learned", prompt: "Share a recent lesson and what changed after it.", category: .conversational, iconEmoji: "🧠", difficulty: .medium),

        Topic(title: "Persuasive Speech", prompt: "Convince your audience to adopt one healthy habit.", category: .creative, iconEmoji: "🗣️", difficulty: .medium),
        Topic(title: "Debate Opening", prompt: "Open a debate on remote work vs office work.", category: .creative, iconEmoji: "⚖️", difficulty: .advanced),
        Topic(title: "Teach a Concept", prompt: "Explain a complex concept in simple terms.", category: .creative, iconEmoji: "🧩", difficulty: .medium),
        Topic(title: "Motivational Talk", prompt: "Give a short motivational speech to someone starting over.", category: .creative, iconEmoji: "🔥", difficulty: .medium),
        Topic(title: "Future Vision", prompt: "Describe your ideal life in 10 years.", category: .creative, iconEmoji: "🚀", difficulty: .easy),
        Topic(title: "Short Toast", prompt: "Give a memorable toast for a celebration.", category: .creative, iconEmoji: "🥂", difficulty: .easy)
    ]
}
