import Foundation

enum AnalysisSessionState: String, Codable, Sendable {
    case preparing
    case analyzing
    case completed
    case failed
}

struct AnalysisSessionHit: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let timeRange: PersistedMediaTimeRange
    let confidence: Double
    let label: String
}

struct AnalysisSessionClip: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let displayOrder: Int
    let sourceRange: PersistedMediaTimeRange
    let memberHitIDs: [UUID]
    let thumbnailFileName: String
    var cachedExportFileName: String?
}

struct AnalysisSession: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let ownerUserID: String
    let title: String
    let createdAt: Date
    let sourceFileName: String
    let cardThumbnailFileName: String?
    let sourceByteCount: Int64
    let sourceModificationDate: Date
    let originalDuration: PersistedMediaTime
    let analysisOptionsVersion: Int
    var state: AnalysisSessionState
    var stageName: String
    var stageFraction: Double
    var overallFraction: Double
    var detectedHitCount: Int
    var detectedClipCount: Int
    var hits: [AnalysisSessionHit]
    var clips: [AnalysisSessionClip]
    var keepRanges: [PersistedMediaTimeRange]
    var removedRanges: [PersistedMediaTimeRange]
    var activeDuration: PersistedMediaTime
    var deadDuration: PersistedMediaTime
    var reviewReductionFraction: Double
    var errorMessage: String?
    var selectedClipID: UUID?
    var selectedPlaybackPosition: PersistedMediaTime?
    var originalMaximumClipOrdinal: Int?

    var ballHitCount: Int { state == .completed ? hits.count : detectedHitCount }
    var clipCount: Int { state == .completed ? clips.count : detectedClipCount }
    var maximumClipOrdinal: Int {
        originalMaximumClipOrdinal ?? clips.map(\.displayOrder).max() ?? 0
    }
}
