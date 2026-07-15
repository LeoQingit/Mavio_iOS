import CoreMedia
import Foundation
import MavioVideoClipper

enum AnalysisSessionState: String, Codable, Sendable {
    case active, paused, failed, completed

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        switch try container.decode(String.self) {
        case "active": self = .active
        case "paused", "preparing", "analyzing": self = .paused
        case "failed": self = .failed
        case "completed": self = .completed
        case let raw:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown analysis session state: \(raw)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum AnalysisPhase: String, Codable, CaseIterable, Sendable {
    case downloadingSource, preparingVideo, detectingBallHits
    case creatingClips, generatingSummary, finalizingResults

    var baseFraction: Double {
        switch self {
        case .downloadingSource, .preparingVideo: 0
        case .detectingBallHits: 0.20
        case .creatingClips: 0.40
        case .generatingSummary: 0.60
        case .finalizingResults: 0.80
        }
    }

    init(legacyStageName: String) {
        let value = legacyStageName.lowercased()
        if value.contains("detecting") { self = .detectingBallHits }
        else if value.contains("creating") { self = .creatingClips }
        else if value.contains("summary") { self = .generatingSummary }
        else if value.contains("finalizing") { self = .finalizingResults }
        else { self = .preparingVideo }
    }
}

enum AnalysisFailureKind: String, Codable, Sendable { case download, preparing, analysis }
enum AnalysisSourceAvailability: String, Codable, Sendable { case photoAsset, localFile }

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
    var phase: AnalysisPhase?
    var failureKind: AnalysisFailureKind?
    var sourceAvailability: AnalysisSourceAvailability?
    var sourceAssetIdentifier: String?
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

    var resolvedPhase: AnalysisPhase { phase ?? .init(legacyStageName: stageName) }
    var resolvedSourceAvailability: AnalysisSourceAvailability {
        sourceAvailability ?? (sourceAssetIdentifier == nil ? .localFile : .photoAsset)
    }
    var ballHitCount: Int { state == .completed ? hits.count : detectedHitCount }
    var clipCount: Int { state == .completed ? clips.count : detectedClipCount }
    var maximumClipOrdinal: Int {
        originalMaximumClipOrdinal ?? clips.map(\.displayOrder).max() ?? 0
    }

    static func provisionalRecorded(
        from draft: RecordingDraft,
        duration: CMTime,
        calendar: Calendar = .current
    ) -> AnalysisSession {
        AnalysisSession(
            id: draft.sessionID,
            ownerUserID: draft.ownerUserID,
            title: sessionTitle(for: draft.startedAt, calendar: calendar),
            createdAt: draft.startedAt,
            sourceFileName: "source.mov",
            cardThumbnailFileName: "session.png",
            sourceByteCount: 0,
            sourceModificationDate: draft.startedAt,
            originalDuration: PersistedMediaTime(duration),
            analysisOptionsVersion: TennisVideoAnalysisOptions.currentVersion,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: TennisVideoAnalysisStage.preparingVideo.title,
            stageFraction: 0,
            overallFraction: 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )
    }

    static func sessionTitle(for date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let daypart: String
        switch hour {
        case 5..<12: daypart = "Morning"
        case 12..<17: daypart = "Afternoon"
        case 17..<22: daypart = "Evening"
        default: daypart = "Night"
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE"
        return "\(formatter.string(from: date)) \(daypart) Session"
    }

    func correctedSourceMetadata(
        byteCount: Int64,
        modificationDate: Date,
        duration: CMTime
    ) -> AnalysisSession {
        AnalysisSession(
            id: id,
            ownerUserID: ownerUserID,
            title: title,
            createdAt: createdAt,
            sourceFileName: sourceFileName,
            cardThumbnailFileName: cardThumbnailFileName,
            sourceByteCount: byteCount,
            sourceModificationDate: modificationDate,
            originalDuration: PersistedMediaTime(duration),
            analysisOptionsVersion: analysisOptionsVersion,
            state: state,
            phase: phase,
            failureKind: failureKind,
            sourceAvailability: sourceAvailability,
            sourceAssetIdentifier: sourceAssetIdentifier,
            stageName: stageName,
            stageFraction: stageFraction,
            overallFraction: overallFraction,
            detectedHitCount: detectedHitCount,
            detectedClipCount: detectedClipCount,
            hits: hits,
            clips: clips,
            keepRanges: keepRanges,
            removedRanges: removedRanges,
            activeDuration: activeDuration,
            deadDuration: deadDuration,
            reviewReductionFraction: reviewReductionFraction,
            errorMessage: errorMessage,
            selectedClipID: selectedClipID,
            selectedPlaybackPosition: selectedPlaybackPosition,
            originalMaximumClipOrdinal: originalMaximumClipOrdinal
        )
    }
}
