import CoreMedia
import Foundation
import MavioTennisCore

public struct ClipPlan: Sendable, Equatable {
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]

    public init(keepRanges: [CMTimeRange], removedRanges: [CMTimeRange]) {
        self.keepRanges = keepRanges
        self.removedRanges = removedRanges
    }
}

public struct HitIntervalClipPlanner: Sendable {
    private let timescale: CMTimeScale

    public init(timescale: CMTimeScale = 600) {
        self.timescale = timescale
    }

    public func makeKeepRanges(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) -> [CMTimeRange] {
        makePlan(hits: hits, assetDuration: assetDuration, options: options).keepRanges
    }

    public func makePlan(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) -> ClipPlan {
        let clampedDuration = CMTimeMaximum(assetDuration, .zero)
        let sortedHits = hits.sorted()

        guard !sortedHits.isEmpty else {
            let fullRange = CMTimeRange(start: .zero, end: clampedDuration)
            let keepRanges = filteredKeepRanges([fullRange], options: options)
            return ClipPlan(
                keepRanges: keepRanges,
                removedRanges: removedRanges(from: keepRanges, assetDuration: clampedDuration)
            )
        }

        var ranges = sortedHits.map { hit in
            CMTimeRange(
                start: CMTimeSubtract(hit.timeRange.start, seconds(options.hitPaddingBefore)),
                end: CMTimeAdd(hit.timeRange.end, seconds(options.hitPaddingAfter))
            ).mavioClamped(to: clampedDuration)
        }

        if let firstHit = sortedHits.first, let firstRange = ranges.first {
            ranges[0] = CMTimeRange(
                start: CMTimeSubtract(firstHit.timeRange.start, seconds(options.leadingContext)),
                end: firstRange.end
            ).mavioClamped(to: clampedDuration)
        }

        if let lastHit = sortedHits.last, let lastRange = ranges.last {
            ranges[ranges.count - 1] = CMTimeRange(
                start: lastRange.start,
                end: CMTimeAdd(lastHit.timeRange.end, seconds(options.trailingContext))
            ).mavioClamped(to: clampedDuration)
        }

        let merged = merge(ranges: ranges, maxGap: seconds(options.maxSilentGap))
        let keepRanges = filteredKeepRanges(merged, options: options)

        return ClipPlan(
            keepRanges: keepRanges,
            removedRanges: removedRanges(from: keepRanges, assetDuration: clampedDuration)
        )
    }

    private func merge(ranges: [CMTimeRange], maxGap: CMTime) -> [CMTimeRange] {
        var merged: [CMTimeRange] = []

        for range in ranges where range.mavioIsPositive {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }

            let gap = last.mavioGap(to: range)
            if CMTimeCompare(gap, maxGap) <= 0 {
                merged[merged.count - 1] = CMTimeRange(
                    start: last.start,
                    end: CMTimeMaximum(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }

        return merged
    }

    private func filteredKeepRanges(_ ranges: [CMTimeRange], options: VideoClipperOptions) -> [CMTimeRange] {
        ranges.filter { range in
            range.mavioIsPositive && range.duration.seconds >= options.minimumKeptSegmentDuration
        }
    }

    private func removedRanges(from keepRanges: [CMTimeRange], assetDuration: CMTime) -> [CMTimeRange] {
        var removed: [CMTimeRange] = []
        var cursor = CMTime.zero

        for keepRange in keepRanges {
            if CMTimeCompare(keepRange.start, cursor) > 0 {
                removed.append(CMTimeRange(start: cursor, end: keepRange.start))
            }
            cursor = CMTimeMaximum(cursor, keepRange.end)
        }

        if CMTimeCompare(cursor, assetDuration) < 0 {
            removed.append(CMTimeRange(start: cursor, end: assetDuration))
        }

        return removed.filter(\.mavioIsPositive)
    }

    private func seconds(_ value: TimeInterval) -> CMTime {
        CMTime(seconds: value, preferredTimescale: timescale)
    }
}
