import CoreData
import Foundation

enum SessionStoreError: LocalizedError {
    case invalidSession(String)
    case sessionNotFound(UUID)

    var errorDescription: String? {
        switch self {
        case .invalidSession(let reason):
            return "Invalid session data: \(reason)"
        case .sessionNotFound(let id):
            return "Session not found: \(id.uuidString)"
        }
    }
}

final class CoreDataSessionStore: SessionStoreProtocol {
    private let context: NSManagedObjectContext
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let streakCalculator = StreakCalculator()

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func save(session: PracticeSession) throws {
        let normalized = try validateAndNormalize(session: session)
        let request = SessionEntity.fetchRequestByID(normalized.id)
        let entity = try context.fetch(request).first ?? SessionEntity(context: context)
        map(normalized, to: entity)
        try context.save()
    }

    func update(session: PracticeSession) throws {
        let normalized = try validateAndNormalize(session: session)
        let request = SessionEntity.fetchRequestByID(normalized.id)

        guard let entity = try context.fetch(request).first else {
            throw SessionStoreError.sessionNotFound(normalized.id)
        }

        map(normalized, to: entity)
        try context.save()
    }

    func fetchSessions(filter: SessionFilter) throws -> [PracticeSession] {
        let request = NSFetchRequest<SessionEntity>(entityName: "SessionEntity")
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]

        if let fromDate = filter.dateCutoff {
            request.predicate = NSPredicate(format: "createdAt >= %@", fromDate as NSDate)
        }

        return try context.fetch(request).map(map)
    }

    func fetchRecent(limit: Int) throws -> [PracticeSession] {
        let request = NSFetchRequest<SessionEntity>(entityName: "SessionEntity")
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        request.fetchLimit = limit
        return try context.fetch(request).map(map)
    }

    func delete(sessionID: UUID) throws {
        let request = SessionEntity.fetchRequestByID(sessionID)
        if let entity = try context.fetch(request).first {
            deleteAudioFile(named: entity.audioFileName)
            context.delete(entity)
            try context.save()
        }
    }

    func clearAll() throws {
        let request = NSFetchRequest<SessionEntity>(entityName: "SessionEntity")
        let entities = try context.fetch(request)

        for entity in entities {
            deleteAudioFile(named: entity.audioFileName)
            context.delete(entity)
        }

        try context.save()
    }

    func progressSnapshot() throws -> ProgressSnapshot {
        let all = try fetchSessions(filter: .all)
        let scores = all.compactMap { $0.analysis?.overallScore }
        let avgScore = scores.isEmpty ? 0 : scores.reduce(0, +) / Double(scores.count)
        let totalSeconds = all.reduce(0) { $0 + $1.durationSec }
        let streak = streakCalculator.currentStreak(from: all.map(\.createdAt))

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today

        let weeklySessions = all.filter {
            let day = calendar.startOfDay(for: $0.createdAt)
            return day >= weekStart && day <= today
        }

        let weeklyPracticeCount = weeklySessions.count
        let weeklyPracticeSeconds = weeklySessions.reduce(0) { $0 + $1.durationSec }
        let weeklyActivity = buildWeeklyActivity(from: weeklySessions, weekStart: weekStart, calendar: calendar)

        let scoredSessions = all.filter { $0.analysis != nil }
        let scoreTrend = buildScoreTrend(from: scoredSessions)

        return ProgressSnapshot(
            totalPractices: all.count,
            averageScore: avgScore,
            totalPracticeSeconds: totalSeconds,
            currentStreakDays: streak,
            recentSessions: Array(all.prefix(5)),
            weeklyPracticeCount: weeklyPracticeCount,
            weeklyPracticeSeconds: weeklyPracticeSeconds,
            weeklyActivity: weeklyActivity,
            scoreTrend: scoreTrend
        )
    }

    private func buildWeeklyActivity(
        from sessions: [PracticeSession],
        weekStart: Date,
        calendar: Calendar
    ) -> [ProgressSnapshot.DailyActivity] {
        let grouped = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.createdAt) }

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }

            let daySessions = grouped[date] ?? []
            let dayScores = daySessions.compactMap { $0.analysis?.overallScore }
            let dayAverage = dayScores.isEmpty ? nil : dayScores.reduce(0, +) / Double(dayScores.count)

            return ProgressSnapshot.DailyActivity(
                date: date,
                practiceCount: daySessions.count,
                averageScore: dayAverage
            )
        }
    }

    private func buildScoreTrend(from sessions: [PracticeSession]) -> ProgressSnapshot.ScoreTrend {
        let scored = sessions.compactMap { $0.analysis?.overallScore }

        let recent = Array(scored.prefix(4))
        let previous = Array(scored.dropFirst(4).prefix(4))

        guard recent.count >= 2, previous.count >= 2 else {
            return .empty
        }

        let recentAverage = recent.reduce(0, +) / Double(recent.count)
        let previousAverage = previous.reduce(0, +) / Double(previous.count)
        let delta = recentAverage - previousAverage

        let direction: ProgressSnapshot.ScoreTrend.Direction
        if delta > 0.2 {
            direction = .up
        } else if delta < -0.2 {
            direction = .down
        } else {
            direction = .flat
        }

        return ProgressSnapshot.ScoreTrend(
            direction: direction,
            delta: delta,
            recentAverage: recentAverage,
            previousAverage: previousAverage
        )
    }

    private func map(_ session: PracticeSession, to entity: SessionEntity) {
        entity.id = session.id
        entity.topicId = session.topicId
        entity.topicTitle = session.topicTitle
        entity.createdAt = session.createdAt
        entity.durationSec = session.durationSec
        entity.audioFileName = session.audioFileName
        entity.transcript = session.transcript
        entity.statusRaw = session.status.rawValue
        entity.sourceRaw = session.source.rawValue
        entity.clipLabel = session.clipLabel
        entity.clipContext = session.clipContext

        if let analysis = session.analysis,
           let data = try? encoder.encode(analysis),
           let json = String(data: data, encoding: .utf8) {
            entity.analysisJSON = json
        } else {
            entity.analysisJSON = nil
        }

        if let wordTimestamps = session.wordTimestamps,
           let data = try? encoder.encode(wordTimestamps),
           let json = String(data: data, encoding: .utf8) {
            entity.wordTimestampsJSON = json
        } else {
            entity.wordTimestampsJSON = nil
        }
    }

    private func map(_ entity: SessionEntity) -> PracticeSession {
        let analysis: AnalysisResult?
        if let json = entity.analysisJSON,
           let data = json.data(using: .utf8) {
            analysis = try? decoder.decode(AnalysisResult.self, from: data)
        } else {
            analysis = nil
        }

        let wordTimestamps: [WordTimestamp]?
        if let json = entity.wordTimestampsJSON,
           let data = json.data(using: .utf8) {
            wordTimestamps = try? decoder.decode([WordTimestamp].self, from: data)
        } else {
            wordTimestamps = nil
        }

        let status = PracticeSession.Status(rawValue: entity.statusRaw) ?? .failed
        let source = PracticeSession.Source(rawValue: entity.sourceRaw ?? "") ?? .liveRecording
        let safeTopicTitle = entity.topicTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Topic" : entity.topicTitle
        let safeDuration = min(max(entity.durationSec, 0), 300)
        let safeAudioFileName = entity.audioFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "missing-\(entity.id.uuidString).m4a"
            : entity.audioFileName

        return PracticeSession(
            id: entity.id,
            topicId: entity.topicId,
            topicTitle: safeTopicTitle,
            createdAt: entity.createdAt,
            durationSec: safeDuration,
            audioFileName: safeAudioFileName,
            transcript: entity.transcript,
            analysis: analysis,
            wordTimestamps: wordTimestamps,
            status: status,
            source: source,
            clipLabel: entity.clipLabel,
            clipContext: entity.clipContext
        )
    }

    private func validateAndNormalize(session: PracticeSession) throws -> PracticeSession {
        let trimmedTitle = session.topicTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            throw SessionStoreError.invalidSession("topicTitle is empty")
        }

        let trimmedAudio = session.audioFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAudio.isEmpty else {
            throw SessionStoreError.invalidSession("audioFileName is empty")
        }

        let normalizedDuration = min(max(session.durationSec, 0), 300)

        return PracticeSession(
            id: session.id,
            topicId: session.topicId,
            topicTitle: trimmedTitle,
            createdAt: session.createdAt,
            durationSec: normalizedDuration,
            audioFileName: trimmedAudio,
            transcript: session.transcript,
            analysis: session.analysis,
            wordTimestamps: session.wordTimestamps,
            status: session.status,
            source: session.source,
            clipLabel: session.clipLabel?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            clipContext: session.clipContext?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
    }

    private func deleteAudioFile(named fileName: String) {
        let sanitized = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sanitized.isEmpty else { return }

        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(sanitized)

        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private extension SessionFilter {
    var dateCutoff: Date? {
        let calendar = Calendar.current
        switch self {
        case .all:
            return nil
        case .week:
            return calendar.date(byAdding: .day, value: -7, to: Date())
        case .month:
            return calendar.date(byAdding: .month, value: -1, to: Date())
        }
    }
}

private extension SessionEntity {
    static func fetchRequestByID(_ id: UUID) -> NSFetchRequest<SessionEntity> {
        let request = NSFetchRequest<SessionEntity>(entityName: "SessionEntity")
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return request
    }
}
