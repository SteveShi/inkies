import Foundation
import SwiftData

@Model
final class DeletedDocumentTombstone {
    var uuid: UUID = UUID()
    var deletedAt: Date = Date()
    var lastKnownTitle: String = ""

    init(uuid: UUID, deletedAt: Date = Date(), lastKnownTitle: String = "") {
        self.uuid = uuid
        self.deletedAt = deletedAt
        self.lastKnownTitle = lastKnownTitle
    }
}
