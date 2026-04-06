import Foundation

protocol CloudSyncBootstrapper {
    func bootstrapFromCloud() async throws
}

final class SyncedSessionStore: SessionStoreProtocol, CloudSyncBootstrapper {
    private let localStore: SessionStoreProtocol
    private let cloudStore: CloudSessionStoreProtocol
    private let canSync: () -> Bool

    init(localStore: SessionStoreProtocol, cloudStore: CloudSessionStoreProtocol, canSync: @escaping () -> Bool) {
        self.localStore = localStore
        self.cloudStore = cloudStore
        self.canSync = canSync
    }

    func save(session: PracticeSession) throws {
        try localStore.save(session: session)
        scheduleSyncUp(session)
    }

    func update(session: PracticeSession) throws {
        try localStore.update(session: session)
        scheduleSyncUp(session)
    }

    func fetchSessions(filter: SessionFilter) throws -> [PracticeSession] {
        try localStore.fetchSessions(filter: filter)
    }

    func fetchRecent(limit: Int) throws -> [PracticeSession] {
        try localStore.fetchRecent(limit: limit)
    }

    func delete(sessionID: UUID) throws {
        try localStore.delete(sessionID: sessionID)
        scheduleDelete(sessionID)
    }

    func clearAll() throws {
        try localStore.clearAll()
        scheduleClear()
    }

    func progressSnapshot() throws -> ProgressSnapshot {
        try localStore.progressSnapshot()
    }

    func bootstrapFromCloud() async throws {
        guard canSync() else { return }

        let local = try localStore.fetchSessions(filter: .all)
        let remote = try await cloudStore.syncDown()
        let resolved = cloudStore.resolveConflicts(local: local, remote: remote)

        let resolvedIDs = Set(resolved.map(\.id))
        let localIDs = Set(local.map(\.id))
        let idsToDelete = localIDs.subtracting(resolvedIDs)

        for id in idsToDelete {
            try localStore.delete(sessionID: id)
        }

        for session in resolved {
            try localStore.save(session: session)
        }
    }

    private func scheduleSyncUp(_ session: PracticeSession) {
        runWithRetry {
            try await self.cloudStore.syncUp(session: session)
        }
    }

    private func scheduleDelete(_ sessionID: UUID) {
        runWithRetry {
            try await self.cloudStore.deleteRemote(sessionID: sessionID)
        }
    }

    private func scheduleClear() {
        runWithRetry {
            try await self.cloudStore.clearRemote()
        }
    }

    private func runWithRetry(_ operation: @escaping () async throws -> Void) {
        guard canSync() else { return }

        Task {
            do {
                try await retry(maxAttempts: 3, initialDelaySeconds: 0.8, operation: operation)
            } catch {
                // Keep local-first behavior. Interactive sync errors are surfaced by explicit sync actions.
            }
        }
    }

    private func retry(
        maxAttempts: Int,
        initialDelaySeconds: Double,
        operation: @escaping () async throws -> Void
    ) async throws {
        var delaySeconds = initialDelaySeconds

        for attempt in 1...maxAttempts {
            do {
                try await operation()
                return
            } catch {
                guard attempt < maxAttempts else { throw error }
                let nanos = UInt64(delaySeconds * 1_000_000_000)
                try await Task.sleep(nanoseconds: nanos)
                delaySeconds *= 2
            }
        }
    }
}
