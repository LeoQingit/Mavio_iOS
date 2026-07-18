import CoreMedia
import Foundation
import MavioTennisAudio
import MavioTennisCore

public enum TennisVideoAnalysisStage: Int, CaseIterable, Codable, Sendable {
    case preparingVideo
    case detectingBallHits
    case creatingClips
    case generatingSummary
    case finalizingResults

    public var title: String {
        switch self {
        case .preparingVideo: "Preparing video"
        case .detectingBallHits: "Detecting ball hits"
        case .creatingClips: "Creating clips"
        case .generatingSummary: "Generating summary"
        case .finalizingResults: "Finalizing results"
        }
    }
}

public struct TennisVideoAnalysisProgress: Sendable, Equatable {
    public let stage: TennisVideoAnalysisStage
    public let stageFraction: Double
    public let overallFraction: Double
    public let detectedHitCount: Int
    public let clipCount: Int

    public init(
        stage: TennisVideoAnalysisStage,
        stageFraction: Double,
        detectedHitCount: Int,
        clipCount: Int
    ) {
        self.stage = stage
        self.stageFraction = min(max(stageFraction, 0), 1)
        self.overallFraction = (Double(stage.rawValue) + self.stageFraction)
            / Double(TennisVideoAnalysisStage.allCases.count)
        self.detectedHitCount = detectedHitCount
        self.clipCount = clipCount
    }
}

public struct TennisVideoAnalysisOptions: Sendable, Equatable {
    public static let currentVersion = 1
    public static let `default` = TennisVideoAnalysisOptions()

    public var audioDetection: TennisAudioHitDetectionOptions
    public var clipping: VideoClipperOptions

    public init(
        audioDetection: TennisAudioHitDetectionOptions = .default,
        clipping: VideoClipperOptions = .default
    ) {
        self.audioDetection = audioDetection
        self.clipping = clipping
    }
}

public struct TennisVideoAnalysisHit: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let timeRange: CMTimeRange
    public let confidence: Double
    public let label: String

    public init(id: UUID = UUID(), timeRange: CMTimeRange, confidence: Double, label: String) {
        self.id = id
        self.timeRange = timeRange
        self.confidence = confidence
        self.label = label
    }
}

public struct TennisVideoAnalysisClip: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let displayOrder: Int
    public let sourceRange: CMTimeRange
    public let memberHitIDs: [UUID]
    public let thumbnailURL: URL

    public init(
        id: UUID = UUID(),
        displayOrder: Int,
        sourceRange: CMTimeRange,
        memberHitIDs: [UUID],
        thumbnailURL: URL
    ) {
        self.id = id
        self.displayOrder = displayOrder
        self.sourceRange = sourceRange
        self.memberHitIDs = memberHitIDs
        self.thumbnailURL = thumbnailURL
    }
}

public struct TennisVideoAnalysisResult: Sendable, Equatable {
    public let optionsVersion: Int
    public let originalDuration: CMTime
    public let hits: [TennisVideoAnalysisHit]
    public let clips: [TennisVideoAnalysisClip]
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]
    public let activeDuration: CMTime
    public let deadDuration: CMTime
    public let reviewReductionFraction: Double
    public let detectionReport: TennisAudioDetectionReport

    public init(
        optionsVersion: Int = TennisVideoAnalysisOptions.currentVersion,
        originalDuration: CMTime,
        hits: [TennisVideoAnalysisHit],
        clips: [TennisVideoAnalysisClip],
        keepRanges: [CMTimeRange],
        removedRanges: [CMTimeRange],
        activeDuration: CMTime,
        deadDuration: CMTime,
        reviewReductionFraction: Double,
        detectionReport: TennisAudioDetectionReport
    ) {
        self.optionsVersion = optionsVersion
        self.originalDuration = originalDuration
        self.hits = hits
        self.clips = clips
        self.keepRanges = keepRanges
        self.removedRanges = removedRanges
        self.activeDuration = activeDuration
        self.deadDuration = deadDuration
        self.reviewReductionFraction = reviewReductionFraction
        self.detectionReport = detectionReport
    }
}

public typealias TennisVideoAnalysisProgressHandler =
    @Sendable (TennisVideoAnalysisProgress) -> Void
public typealias TennisVideoAnalysisCommitHandler =
    @Sendable (TennisVideoAnalysisResult) async throws -> Void
