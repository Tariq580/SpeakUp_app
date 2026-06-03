import CoreData
import Foundation

enum PersistenceSchema {
    static let currentVersion = 2
    static let defaultsKey = "speakup.persistence.schema.version"
}

enum PersistenceMigrationManager {
    static func migrateIfNeeded(context: NSManagedObjectContext, defaults: UserDefaults = .standard) throws {
        let appliedVersion = defaults.integer(forKey: PersistenceSchema.defaultsKey)
        guard appliedVersion < PersistenceSchema.currentVersion else { return }

        try context.performAndWait {
            if appliedVersion < 1 {
                try migrateToV1(context: context)
            }
        }

        defaults.set(PersistenceSchema.currentVersion, forKey: PersistenceSchema.defaultsKey)
    }

    private static func migrateToV1(context: NSManagedObjectContext) throws {
        let request = NSFetchRequest<SessionEntity>(entityName: "SessionEntity")
        let entities = try context.fetch(request)

        for entity in entities {
            let title = entity.topicTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty {
                entity.topicTitle = "Untitled Topic"
            }

            let audioName = entity.audioFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            if audioName.isEmpty {
                entity.audioFileName = "missing-\(entity.id.uuidString).m4a"
                entity.statusRaw = PracticeSession.Status.failed.rawValue
            }

            if entity.durationSec < 0 {
                entity.durationSec = 0
            }
            if entity.durationSec > 300 {
                entity.durationSec = 300
            }

            if PracticeSession.Status(rawValue: entity.statusRaw) == nil {
                entity.statusRaw = PracticeSession.Status.failed.rawValue
            }

            if entity.transcript.isEmpty,
               entity.statusRaw == PracticeSession.Status.analyzed.rawValue {
                entity.statusRaw = PracticeSession.Status.failed.rawValue
            }
        }

        if context.hasChanges {
            try context.save()
        }
    }
}

final class PersistenceController {
    static let shared = PersistenceController()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        let model = Self.makeModel()
        container = NSPersistentContainer(name: "SpeakUpModel", managedObjectModel: model)

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }

        if let description = container.persistentStoreDescriptions.first {
            description.setOption(true as NSNumber, forKey: NSMigratePersistentStoresAutomaticallyOption)
            description.setOption(true as NSNumber, forKey: NSInferMappingModelAutomaticallyOption)
        }

        container.loadPersistentStores { _, error in
            if let error {
                fatalError("Failed to load persistent store: \(error)")
            }
        }

        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.automaticallyMergesChangesFromParent = true

        do {
            try PersistenceMigrationManager.migrateIfNeeded(context: container.viewContext)
        } catch {
            assertionFailure("Persistence migration failed: \(error.localizedDescription)")
        }
    }

    private static func makeModel() -> NSManagedObjectModel {
        let model = NSManagedObjectModel()

        let entity = NSEntityDescription()
        entity.name = "SessionEntity"
        entity.managedObjectClassName = NSStringFromClass(SessionEntity.self)

        let id = NSAttributeDescription()
        id.name = "id"
        id.attributeType = .UUIDAttributeType
        id.isOptional = false

        let topicId = NSAttributeDescription()
        topicId.name = "topicId"
        topicId.attributeType = .UUIDAttributeType
        topicId.isOptional = false

        let topicTitle = NSAttributeDescription()
        topicTitle.name = "topicTitle"
        topicTitle.attributeType = .stringAttributeType
        topicTitle.isOptional = false

        let createdAt = NSAttributeDescription()
        createdAt.name = "createdAt"
        createdAt.attributeType = .dateAttributeType
        createdAt.isOptional = false

        let durationSec = NSAttributeDescription()
        durationSec.name = "durationSec"
        durationSec.attributeType = .doubleAttributeType
        durationSec.isOptional = false

        let audioFileName = NSAttributeDescription()
        audioFileName.name = "audioFileName"
        audioFileName.attributeType = .stringAttributeType
        audioFileName.isOptional = false

        let transcript = NSAttributeDescription()
        transcript.name = "transcript"
        transcript.attributeType = .stringAttributeType
        transcript.isOptional = false

        let analysisJSON = NSAttributeDescription()
        analysisJSON.name = "analysisJSON"
        analysisJSON.attributeType = .stringAttributeType
        analysisJSON.isOptional = true

        let wordTimestampsJSON = NSAttributeDescription()
        wordTimestampsJSON.name = "wordTimestampsJSON"
        wordTimestampsJSON.attributeType = .stringAttributeType
        wordTimestampsJSON.isOptional = true

        let statusRaw = NSAttributeDescription()
        statusRaw.name = "statusRaw"
        statusRaw.attributeType = .stringAttributeType
        statusRaw.isOptional = false

        let sourceRaw = NSAttributeDescription()
        sourceRaw.name = "sourceRaw"
        sourceRaw.attributeType = .stringAttributeType
        sourceRaw.isOptional = true

        let clipLabel = NSAttributeDescription()
        clipLabel.name = "clipLabel"
        clipLabel.attributeType = .stringAttributeType
        clipLabel.isOptional = true

        let clipContext = NSAttributeDescription()
        clipContext.name = "clipContext"
        clipContext.attributeType = .stringAttributeType
        clipContext.isOptional = true

        entity.properties = [id, topicId, topicTitle, createdAt, durationSec, audioFileName, transcript, analysisJSON, wordTimestampsJSON, statusRaw, sourceRaw, clipLabel, clipContext]
        model.entities = [entity]

        return model
    }
}
