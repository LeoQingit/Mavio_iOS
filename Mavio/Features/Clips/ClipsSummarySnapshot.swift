import CoreMedia
import Foundation

struct ClipsSummarySnapshot: Equatable {
    struct Peak: Equatable {
        let bucketIndex: Int
        let shotCount: Int
    }

    let totalShots: Int
    let clipCount: Int
    let originalSeconds: Double
    let longestClipShotCount: Int
    let longestClipSeconds: Double
    let activeSeconds: Double
    let deadSeconds: Double
    let activePercent: Int
    let reviewReductionPercent: Int
    let minuteShotCounts: [Int]
    let peak: Peak?

    static func make(session: AnalysisSession) -> Self {
        let original = finiteNonnegative(session.originalDuration.cmTime.seconds)
        let hitByID = Dictionary(uniqueKeysWithValues: session.hits.map { ($0.id, $0) })
        let remainingIDs = Set(session.clips.flatMap(\.memberHitIDs))
        let remainingHits = remainingIDs.compactMap { hitByID[$0] }
        let active = unionDuration(
            session.clips.map { $0.sourceRange.cmTimeRange },
            limitedTo: original
        )
        let activePercent = original > 0
            ? Int((min(max(active, 0), original) * 100 / original).rounded())
            : 0
        let longest = longestClip(in: session.clips)
        let buckets = minuteBuckets(
            originalSeconds: original,
            hits: remainingHits
        )
        let maximum = buckets.max() ?? 0
        let peak = maximum > 0
            ? buckets.firstIndex(of: maximum).map { Peak(bucketIndex: $0, shotCount: maximum) }
            : nil

        return Self(
            totalShots: remainingHits.count,
            clipCount: session.clips.count,
            originalSeconds: original,
            longestClipShotCount: longest.map {
                Set($0.memberHitIDs).intersection(remainingIDs).filter { hitByID[$0] != nil }.count
            } ?? 0,
            longestClipSeconds: longest.map {
                finiteNonnegative($0.sourceRange.cmTimeRange.duration.seconds)
            } ?? 0,
            activeSeconds: active,
            deadSeconds: max(original - active, 0),
            activePercent: activePercent,
            reviewReductionPercent: original > 0 ? 100 - activePercent : 0,
            minuteShotCounts: buckets,
            peak: peak
        )
    }

    private static func finiteNonnegative(_ value: Double) -> Double {
        value.isFinite && value >= 0 ? value : 0
    }

    private static func unionDuration(_ ranges: [CMTimeRange], limitedTo original: Double) -> Double {
        guard original.isFinite, original > 0 else { return 0 }

        let intervals = ranges.compactMap { range -> (start: Double, end: Double)? in
            let start = range.start.seconds
            let duration = range.duration.seconds
            let end = start + duration
            guard start.isFinite, duration.isFinite, duration >= 0, end.isFinite else { return nil }

            let clampedStart = max(start, 0)
            let clampedEnd = min(end, original)
            guard clampedEnd > clampedStart else { return nil }
            return (clampedStart, clampedEnd)
        }
        .sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }

        var total = 0.0
        var current = intervals.first
        for next in intervals.dropFirst() {
            guard let interval = current else {
                current = next
                continue
            }

            if next.start <= interval.end {
                current = (interval.start, max(interval.end, next.end))
            } else {
                total += interval.end - interval.start
                current = next
            }
        }
        if let interval = current {
            total += interval.end - interval.start
        }
        return total
    }

    private static func longestClip(in clips: [AnalysisSessionClip]) -> AnalysisSessionClip? {
        clips.min { lhs, rhs in
            let left = finiteNonnegative(lhs.sourceRange.cmTimeRange.duration.seconds)
            let right = finiteNonnegative(rhs.sourceRange.cmTimeRange.duration.seconds)
            if left != right { return left > right }
            return lhs.displayOrder < rhs.displayOrder
        }
    }

    private static func minuteBuckets(
        originalSeconds: Double,
        hits: [AnalysisSessionHit]
    ) -> [Int] {
        guard originalSeconds > 0 else { return [] }
        let bucketCount = Int(ceil(originalSeconds / 60))
        guard bucketCount > 0 else { return [] }

        var buckets = Array(repeating: 0, count: bucketCount)
        for hit in hits {
            let range = hit.timeRange.cmTimeRange
            let start = range.start.seconds
            let duration = range.duration.seconds
            let midpoint = start + duration / 2
            guard start.isFinite, duration.isFinite, midpoint.isFinite,
                  midpoint >= 0, midpoint <= originalSeconds else { continue }

            let bucketIndex = min(Int(floor(midpoint / 60)), buckets.index(before: buckets.endIndex))
            buckets[bucketIndex] += 1
        }
        return buckets
    }
}
