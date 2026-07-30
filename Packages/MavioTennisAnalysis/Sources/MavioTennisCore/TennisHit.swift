import CoreMedia
import Foundation

public struct TennisHit: Sendable, Equatable, Comparable {
    public let timeRange: CMTimeRange
    public let confidence: Double
    public let label: String

    public init(timeRange: CMTimeRange, confidence: Double, label: String) {
        self.timeRange = timeRange
        self.confidence = confidence
        self.label = label
    }

    public static func < (lhs: TennisHit, rhs: TennisHit) -> Bool {
        CMTimeCompare(lhs.timeRange.start, rhs.timeRange.start) < 0
    }
}
