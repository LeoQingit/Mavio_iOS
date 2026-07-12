import Foundation

public struct VideoClipperOptions: Sendable, Equatable {
    public static let `default` = VideoClipperOptions()

    public var maxSilentGap: TimeInterval
    public var hitPaddingBefore: TimeInterval
    public var hitPaddingAfter: TimeInterval
    public var leadingContext: TimeInterval
    public var trailingContext: TimeInterval
    public var minimumKeptSegmentDuration: TimeInterval

    public init(
        maxSilentGap: TimeInterval = 5.0,
        hitPaddingBefore: TimeInterval = 1.0,
        hitPaddingAfter: TimeInterval = 1.0,
        leadingContext: TimeInterval = 3.0,
        trailingContext: TimeInterval = 3.0,
        minimumKeptSegmentDuration: TimeInterval = 0.5
    ) {
        self.maxSilentGap = maxSilentGap
        self.hitPaddingBefore = hitPaddingBefore
        self.hitPaddingAfter = hitPaddingAfter
        self.leadingContext = leadingContext
        self.trailingContext = trailingContext
        self.minimumKeptSegmentDuration = minimumKeptSegmentDuration
    }
}
