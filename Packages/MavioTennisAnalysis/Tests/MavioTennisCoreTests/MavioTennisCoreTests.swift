import CoreMedia
import XCTest
@testable import MavioTennisCore

final class MavioTennisCoreTests: XCTestCase {
    func testVideoClipperOptionsDefaultsMatchProductRules() {
        let options = VideoClipperOptions.default

        XCTAssertEqual(options.maxSilentGap, 5.0)
        XCTAssertEqual(options.hitPaddingBefore, 1.0)
        XCTAssertEqual(options.hitPaddingAfter, 1.0)
        XCTAssertEqual(options.leadingContext, 3.0)
        XCTAssertEqual(options.trailingContext, 3.0)
        XCTAssertEqual(options.minimumKeptSegmentDuration, 0.5)
    }

    func testTimeRangeHelpersClampToAssetDuration() {
        let duration = CMTime(seconds: 20, preferredTimescale: 600)
        let range = CMTimeRange(
            start: CMTime(seconds: -2, preferredTimescale: 600),
            end: CMTime(seconds: 25, preferredTimescale: 600)
        )

        let clamped = range.mavioClamped(to: duration)

        XCTAssertEqual(clamped.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(clamped.end.seconds, 20, accuracy: 0.001)
    }

    func testTennisHitSortsByStartTime() {
        let later = TennisHit(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 10, preferredTimescale: 600),
                duration: CMTime(seconds: 1, preferredTimescale: 600)
            ),
            confidence: 0.9,
            label: "ball-hit"
        )
        let earlier = TennisHit(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 3, preferredTimescale: 600),
                duration: CMTime(seconds: 1, preferredTimescale: 600)
            ),
            confidence: 0.8,
            label: "ball-hit"
        )

        XCTAssertEqual([later, earlier].sorted().map(\.timeRange.start.seconds), [3, 10])
    }
}
