import CoreData
import Foundation

@objc(SessionEntity)
final class SessionEntity: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var topicId: UUID
    @NSManaged var topicTitle: String
    @NSManaged var createdAt: Date
    @NSManaged var durationSec: Double
    @NSManaged var audioFileName: String
    @NSManaged var transcript: String
    @NSManaged var analysisJSON: String?
    @NSManaged var wordTimestampsJSON: String?
    @NSManaged var statusRaw: String
    @NSManaged var sourceRaw: String?
    @NSManaged var clipLabel: String?
    @NSManaged var clipContext: String?
}
