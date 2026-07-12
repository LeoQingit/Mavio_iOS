import CoreMedia
import XCTest
@testable import MavioTennisCore
@testable import MavioVideoClipper

final class HitIntervalClipPlannerTests: XCTestCase {
    private let timescale: CMTimeScale = 600

    func testEmptyHitsProduceAnEmptySuccessfulPlan() {
        let plan = HitIntervalClipPlanner().makePlan(
            hits: [],
            assetDuration: time(30),
            options: .default
        )

        XCTAssertTrue(plan.keepRanges.isEmpty)
        XCTAssertEqual(plan.removedRanges.count, 1)
        assertRange(plan.removedRanges[0], start: 0, end: 30)
    }

    func testShortGapBetweenExpandedHitRangesMergesIntoOneKeepRange() {
        let hits = [
            hit(start: 10, duration: 0.2),
            hit(start: 14, duration: 0.2),
            hit(start: 18, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(60),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 1)
        assertRange(plan.keepRanges[0], start: 7, end: 21.2)
        XCTAssertEqual(plan.removedRanges.count, 2)
        assertRange(plan.removedRanges[0], start: 0, end: 7)
        assertRange(plan.removedRanges[1], start: 21.2, end: 60)
    }

    func testGapGreaterThanMaxSilentGapIsRemoved() {
        let hits = [
            hit(start: 10, duration: 0.2),
            hit(start: 17, duration: 0.2),
            hit(start: 40, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(60),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 2)
        assertRange(plan.keepRanges[0], start: 7, end: 18.2)
        assertRange(plan.keepRanges[1], start: 39, end: 43.2)
        XCTAssertTrue(plan.removedRanges.contains { removed in
            abs(removed.start.seconds - 18.2) < 0.001 && abs(removed.end.seconds - 39) < 0.001
        })
    }

    func testLeadingAndTrailingContextUseFirstAndLastHitOnly() {
        let hits = [
            hit(start: 20, duration: 0.2),
            hit(start: 30, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(80),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 2)
        assertRange(plan.keepRanges[0], start: 17, end: 21.2)
        assertRange(plan.keepRanges[1], start: 29, end: 33.2)
    }

    func testKeepRangesClampToAssetEdges() {
        let hits = [
            hit(start: 1, duration: 0.2),
            hit(start: 9.5, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(10),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 2)
        assertRange(plan.keepRanges[0], start: 0, end: 2.2)
        assertRange(plan.keepRanges[1], start: 8.5, end: 10)
    }

    func testMinimumKeptSegmentDurationFiltersShortKeepRanges() {
        let options = VideoClipperOptions(
            maxSilentGap: 5,
            hitPaddingBefore: 0.1,
            hitPaddingAfter: 0.1,
            leadingContext: 0.1,
            trailingContext: 0.1,
            minimumKeptSegmentDuration: 0.5
        )

        let plan = HitIntervalClipPlanner().makePlan(
            hits: [hit(start: 4, duration: 0.1)],
            assetDuration: time(10),
            options: options
        )

        XCTAssertTrue(plan.keepRanges.isEmpty)
        XCTAssertEqual(plan.removedRanges.count, 1)
        assertRange(plan.removedRanges[0], start: 0, end: 10)
    }

    private func hit(start: Double, duration: Double) -> TennisHit {
        TennisHit(
            timeRange: CMTimeRange(start: time(start), duration: time(duration)),
            confidence: 0.9,
            label: "ball-hit"
        )
    }

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: timescale)
    }

    private func assertRange(
        _ range: CMTimeRange,
        start: Double,
        end: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(range.start.seconds, start, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(range.end.seconds, end, accuracy: 0.001, file: file, line: line)
    }
}
