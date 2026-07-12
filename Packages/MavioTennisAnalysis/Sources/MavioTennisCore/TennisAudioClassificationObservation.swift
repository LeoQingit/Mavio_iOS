import CoreMedia
import Foundation

public struct TennisAudioClassificationObservation: Sendable, Equatable, Comparable {
    public let timeRange: CMTimeRange
    public let topLabel: String
    public let topConfidence: Double
    public let ballHitConfidence: Double?

    public init(
        timeRange: CMTimeRange,
        topLabel: String,
        topConfidence: Double,
        ballHitConfidence: Double?
    ) {
        self.timeRange = timeRange
        self.topLabel = topLabel
        self.topConfidence = topConfidence
        self.ballHitConfidence = ballHitConfidence
    }

    public static func < (lhs: TennisAudioClassificationObservation, rhs: TennisAudioClassificationObservation) -> Bool {
        CMTimeCompare(lhs.timeRange.start, rhs.timeRange.start) < 0
    }
}
