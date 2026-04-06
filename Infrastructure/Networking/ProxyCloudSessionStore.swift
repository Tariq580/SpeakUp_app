import Foundation

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore) && canImport(FirebaseStorage)
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
#endif

final class ProxyCloudSessionStore: CloudSessionStoreProtocol {
    private struct SyncRequest: Encodable {
        let upserts: [PracticeSession]
        let deletedSessionIds: [UUID]
    }

    private struct SyncResponse: Decodable {
        let sessions: [PracticeSession]
    }

    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func syncUp(session: PracticeSession) async throws {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/sessions/sync"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(SyncRequest(upserts: [session], deletedSessionIds: []))

        _ = try await client.perform(request) as SyncResponse
    }

    func syncDown() async throws -> [PracticeSession] {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/sessions"))
        request.httpMethod = "GET"

        let response: SyncResponse = try await client.perform(request)
        return response.sessions
    }

    func deleteRemote(sessionID: UUID) async throws {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/sessions/sync"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(SyncRequest(upserts: [], deletedSessionIds: [sessionID]))

        _ = try await client.perform(request) as SyncResponse
    }

    func clearRemote() async throws {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/compliance/data"))
        request.httpMethod = "DELETE"

        struct EmptyResponse: Decodable { let ok: Bool }
        _ = try await client.perform(request) as EmptyResponse
    }

    func resolveConflicts(local: [PracticeSession], remote: [PracticeSession]) -> [PracticeSession] {
        var merged = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0) })

        for remoteSession in remote {
            if let localSession = merged[remoteSession.id] {
                merged[remoteSession.id] = preferredSession(local: localSession, remote: remoteSession)
            } else {
                merged[remoteSession.id] = remoteSession
            }
        }

        return merged.values.sorted { $0.createdAt > $1.createdAt }
    }

    private func preferredSession(local: PracticeSession, remote: PracticeSession) -> PracticeSession {
        let localRank = statusRank(local.status)
        let remoteRank = statusRank(remote.status)

        if remoteRank != localRank {
            return remoteRank > localRank ? remote : local
        }

        if remote.transcript.count != local.transcript.count {
            return remote.transcript.count > local.transcript.count ? remote : local
        }

        if local.analysis == nil, remote.analysis != nil {
            return remote
        }

        return local
    }

    private func statusRank(_ status: PracticeSession.Status) -> Int {
        switch status {
        case .recorded:
            return 1
        case .transcribed:
            return 2
        case .analyzed:
            return 3
        case .failed:
            return 0
        }
    }
}

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore) && canImport(FirebaseStorage)
struct FirestoreService {
    private let db = Firestore.firestore()

    func upsertSession(userID: String, session: PracticeSession, remoteAudioPath: String?) async throws {
        let docRef = db.collection("users").document(userID).collection("sessions").document(session.id.uuidString)
        let payload = try encodeSessionPayload(session)

        var data: [String: Any] = [
            "payload": payload,
            "updatedAtMs": Date().timeIntervalSince1970 * 1000,
            "createdAtMs": session.createdAt.timeIntervalSince1970 * 1000
        ]

        if let remoteAudioPath {
            data["remoteAudioPath"] = remoteAudioPath
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            docRef.setData(data, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    func fetchSessions(userID: String) async throws -> [PracticeSession] {
        let query = db.collection("users").document(userID).collection("sessions")

        let documents: [QueryDocumentSnapshot] = try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                continuation.resume(returning: snapshot?.documents ?? [])
            }
        }

        var sessions: [PracticeSession] = []
        for doc in documents {
            guard let payload = doc.data()["payload"] as? String,
                  let data = payload.data(using: .utf8) else { continue }

            if let decoded = try? decodeSession(data) {
                sessions.append(decoded)
            }
        }

        return sessions.sorted { $0.createdAt > $1.createdAt }
    }

    func deleteSession(userID: String, sessionID: UUID) async throws {
        let docRef = db.collection("users").document(userID).collection("sessions").document(sessionID.uuidString)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            docRef.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    func clearSessions(userID: String) async throws {
        let query = db.collection("users").document(userID).collection("sessions")
        let documents: [QueryDocumentSnapshot] = try await withCheckedThrowingContinuation { continuation in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                continuation.resume(returning: snapshot?.documents ?? [])
            }
        }

        guard !documents.isEmpty else { return }

        let batch = db.batch()
        for doc in documents {
            batch.deleteDocument(doc.reference)
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            batch.commit { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }

    private func encodeSessionPayload(_ session: PracticeSession) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(session)

        guard let json = String(data: data, encoding: .utf8) else {
            throw APIValidationError.request("Failed to encode session payload.")
        }

        return json
    }

    private func decodeSession(_ data: Data) throws -> PracticeSession {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PracticeSession.self, from: data)
    }
}

struct StorageService {
    private let storage = Storage.storage()

    func uploadAudioIfPresent(localURL: URL, userID: String, sessionID: UUID) async throws -> String {
        guard FileManager.default.fileExists(atPath: localURL.path) else {
            return ""
        }

        let remotePath = "audio/\(userID)/\(sessionID.uuidString).m4a"
        let ref = storage.reference(withPath: remotePath)

        let metadata = StorageMetadata()
        metadata.contentType = "audio/m4a"

        _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<StorageMetadata?, Error>) in
            ref.putFile(from: localURL, metadata: metadata) { metadata, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: metadata)
            }
        }

        return remotePath
    }

    func deleteAudio(path: String) async {
        guard !path.isEmpty else { return }

        let ref = storage.reference(withPath: path)
        _ = try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ref.delete { error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: ())
            }
        }
    }
}

final class FirebaseCloudSessionStore: CloudSessionStoreProtocol {
    private let authenticationManager: AuthenticationManager
    private let firestoreService: FirestoreService
    private let storageService: StorageService

    init(
        authenticationManager: AuthenticationManager,
        firestoreService: FirestoreService = FirestoreService(),
        storageService: StorageService = StorageService()
    ) {
        self.authenticationManager = authenticationManager
        self.firestoreService = firestoreService
        self.storageService = storageService
    }

    func syncUp(session: PracticeSession) async throws {
        guard let userID = authenticationManager.currentUserID() else { return }

        let remoteAudioPath = try await storageService.uploadAudioIfPresent(
            localURL: session.audioFileURL,
            userID: userID,
            sessionID: session.id
        )

        try await firestoreService.upsertSession(
            userID: userID,
            session: session,
            remoteAudioPath: remoteAudioPath
        )
    }

    func syncDown() async throws -> [PracticeSession] {
        guard let userID = authenticationManager.currentUserID() else { return [] }
        return try await firestoreService.fetchSessions(userID: userID)
    }

    func deleteRemote(sessionID: UUID) async throws {
        guard let userID = authenticationManager.currentUserID() else { return }

        let remotePath = "audio/\(userID)/\(sessionID.uuidString).m4a"
        await storageService.deleteAudio(path: remotePath)
        try await firestoreService.deleteSession(userID: userID, sessionID: sessionID)
    }

    func clearRemote() async throws {
        guard let userID = authenticationManager.currentUserID() else { return }
        try await firestoreService.clearSessions(userID: userID)
    }

    func resolveConflicts(local: [PracticeSession], remote: [PracticeSession]) -> [PracticeSession] {
        var merged = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0) })

        for remoteSession in remote {
            if let localSession = merged[remoteSession.id] {
                merged[remoteSession.id] = preferredSession(local: localSession, remote: remoteSession)
            } else {
                merged[remoteSession.id] = remoteSession
            }
        }

        return merged.values.sorted { $0.createdAt > $1.createdAt }
    }

    private func preferredSession(local: PracticeSession, remote: PracticeSession) -> PracticeSession {
        let localRank = statusRank(local.status)
        let remoteRank = statusRank(remote.status)

        if remoteRank != localRank {
            return remoteRank > localRank ? remote : local
        }

        if remote.transcript.count != local.transcript.count {
            return remote.transcript.count > local.transcript.count ? remote : local
        }

        if local.analysis == nil, remote.analysis != nil {
            return remote
        }

        return local
    }

    private func statusRank(_ status: PracticeSession.Status) -> Int {
        switch status {
        case .recorded: return 1
        case .transcribed: return 2
        case .analyzed: return 3
        case .failed: return 0
        }
    }
}
#endif
