import Foundation

struct RecordingDraft: Codable, Equatable, Sendable {
    let sessionID: UUID
    let ownerUserID: String
    let userSessionGeneration: UInt64
    let startedAt: Date
    let outputFileName: String

    init(
        sessionID: UUID,
        ownerUserID: String,
        userSessionGeneration: UInt64,
        startedAt: Date
    ) {
        self.sessionID = sessionID
        self.ownerUserID = ownerUserID
        self.userSessionGeneration = userSessionGeneration
        self.startedAt = startedAt
        outputFileName = "recording_\(sessionID.uuidString.lowercased()).mov"
    }
}

struct RecordingDraftPaths: Sendable {
    let draft: RecordingDraft
    let directory: URL
    let manifest: URL
    let output: URL
}
