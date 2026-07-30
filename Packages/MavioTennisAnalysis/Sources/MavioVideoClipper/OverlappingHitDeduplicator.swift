import CoreMedia
import MavioTennisCore

struct OverlappingHitDeduplicator: Sendable {
    func deduplicate(_ hits: [TennisHit]) -> [TennisHit] {
        let sorted = hits.sorted()
        guard var best = sorted.first else { return [] }

        var result: [TennisHit] = []
        var groupEnd = best.timeRange.end

        for hit in sorted.dropFirst() {
            if CMTimeCompare(hit.timeRange.start, groupEnd) < 0 {
                groupEnd = CMTimeMaximum(groupEnd, hit.timeRange.end)
                if hit.confidence > best.confidence {
                    best = hit
                }
            } else {
                result.append(best)
                best = hit
                groupEnd = hit.timeRange.end
            }
        }

        result.append(best)
        return result
    }
}
