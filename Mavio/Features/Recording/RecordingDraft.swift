import Foundation

enum RecordingDraftFinalizationState: String, Codable, Equatable, Sendable {
    case recording
    case sourceMovePrepared
    case discarded
}

struct RecordingDraft: Codable, Equatable, Sendable {
    let sessionID: UUID
    let ownerUserID: String
    let userSessionGeneration: UInt64
    let finalizationOwnerGeneration: UInt64
    let startedAt: Date
    let outputFileName: String
    let finalizationState: RecordingDraftFinalizationState

    init(
        sessionID: UUID,
        ownerUserID: String,
        userSessionGeneration: UInt64,
        startedAt: Date
    ) {
        self.sessionID = sessionID
        self.ownerUserID = ownerUserID
        self.userSessionGeneration = userSessionGeneration
        finalizationOwnerGeneration = userSessionGeneration
        self.startedAt = startedAt
        outputFileName = Self.canonicalOutputFileName(for: sessionID)
        finalizationState = .recording
    }

    private init(
        sessionID: UUID,
        ownerUserID: String,
        userSessionGeneration: UInt64,
        finalizationOwnerGeneration: UInt64,
        startedAt: Date,
        outputFileName: String,
        finalizationState: RecordingDraftFinalizationState
    ) {
        self.sessionID = sessionID
        self.ownerUserID = ownerUserID
        self.userSessionGeneration = userSessionGeneration
        self.finalizationOwnerGeneration = finalizationOwnerGeneration
        self.startedAt = startedAt
        self.outputFileName = outputFileName
        self.finalizationState = finalizationState
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID
        case ownerUserID
        case userSessionGeneration
        case finalizationOwnerGeneration
        case startedAt
        case outputFileName
        case finalizationState
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionID = try container.decode(UUID.self, forKey: .sessionID)
        ownerUserID = try container.decode(String.self, forKey: .ownerUserID)
        userSessionGeneration = try container.decode(UInt64.self, forKey: .userSessionGeneration)
        finalizationOwnerGeneration = try container.decodeIfPresent(
            UInt64.self,
            forKey: .finalizationOwnerGeneration
        ) ?? userSessionGeneration
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        outputFileName = try container.decode(String.self, forKey: .outputFileName)
        finalizationState = try container.decodeIfPresent(
            RecordingDraftFinalizationState.self,
            forKey: .finalizationState
        ) ?? .recording
    }

    static func canonicalOutputFileName(for sessionID: UUID) -> String {
        "recording_\(sessionID.uuidString.lowercased()).mov"
    }

    func isValid(sessionID: UUID, ownerUserID: String) -> Bool {
        self.sessionID == sessionID
            && self.ownerUserID == ownerUserID
            && outputFileName == Self.canonicalOutputFileName(for: sessionID)
    }

    func preparingSourceMove() -> RecordingDraft {
        RecordingDraft(
            sessionID: sessionID,
            ownerUserID: ownerUserID,
            userSessionGeneration: userSessionGeneration,
            finalizationOwnerGeneration: finalizationOwnerGeneration,
            startedAt: startedAt,
            outputFileName: outputFileName,
            finalizationState: .sourceMovePrepared
        )
    }

    func adopting(userSessionGeneration: UInt64) -> RecordingDraft {
        RecordingDraft(
            sessionID: sessionID,
            ownerUserID: ownerUserID,
            userSessionGeneration: userSessionGeneration,
            finalizationOwnerGeneration: finalizationOwnerGeneration,
            startedAt: startedAt,
            outputFileName: outputFileName,
            finalizationState: finalizationState
        )
    }

    func discarding() -> RecordingDraft {
        RecordingDraft(
            sessionID: sessionID,
            ownerUserID: ownerUserID,
            userSessionGeneration: userSessionGeneration,
            finalizationOwnerGeneration: finalizationOwnerGeneration,
            startedAt: startedAt,
            outputFileName: outputFileName,
            finalizationState: .discarded
        )
    }
}

struct RecordingDraftPaths: Sendable {
    let draft: RecordingDraft
    let directory: URL
    let manifest: URL
    let output: URL
}
