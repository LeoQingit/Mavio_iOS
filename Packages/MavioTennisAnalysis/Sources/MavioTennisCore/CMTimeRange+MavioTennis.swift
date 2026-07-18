import CoreMedia

public extension CMTimeRange {
    var mavioIsPositive: Bool {
        CMTimeCompare(duration, .zero) > 0
    }

    func mavioClamped(to assetDuration: CMTime) -> CMTimeRange {
        let zero = CMTime.zero
        let upperBound = CMTimeMaximum(assetDuration, zero)
        let clampedStart = CMTimeMinimum(CMTimeMaximum(start, zero), upperBound)
        let clampedEnd = CMTimeMinimum(CMTimeMaximum(end, zero), upperBound)

        guard CMTimeCompare(clampedEnd, clampedStart) > 0 else {
            return CMTimeRange(start: clampedStart, duration: .zero)
        }

        return CMTimeRange(start: clampedStart, end: clampedEnd)
    }

    func mavioGap(to next: CMTimeRange) -> CMTime {
        CMTimeSubtract(next.start, end)
    }
}
