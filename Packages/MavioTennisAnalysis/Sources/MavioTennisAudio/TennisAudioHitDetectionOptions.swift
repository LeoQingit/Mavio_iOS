import CoreMedia
import Foundation

public struct TennisAudioHitDetectionOptions: Sendable, Equatable {
    public static let `default` = TennisAudioHitDetectionOptions()

    public var minimumConfidence: Double
    public var analysisWindowDuration: CMTime
    public var overlapFactor: Double
    public var labelAllowList: Set<String>
    public var targetSampleRate: Double
    public var minimumDiagnosticCandidateConfidence: Double

    public init(
        minimumConfidence: Double = 0.75,
        analysisWindowDuration: CMTime = CMTime(seconds: 0.5, preferredTimescale: 600),
        overlapFactor: Double = 0.25,
        labelAllowList: Set<String> = ["ball-hit"],
        targetSampleRate: Double = 16_000,
        minimumDiagnosticCandidateConfidence: Double = 0.25
    ) {
        self.minimumConfidence = minimumConfidence
        self.analysisWindowDuration = analysisWindowDuration
        self.overlapFactor = overlapFactor
        self.labelAllowList = labelAllowList
        self.targetSampleRate = targetSampleRate
        self.minimumDiagnosticCandidateConfidence = minimumDiagnosticCandidateConfidence
    }
}
