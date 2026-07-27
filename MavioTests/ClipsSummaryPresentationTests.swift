import CoreGraphics
import XCTest
@testable import Mavio

final class ClipsSummaryPresentationTests: XCTestCase {
    func testFormattingUsesConfirmedDurationAndCopyRules() {
        XCTAssertEqual(ClipsSummaryFormatting.clock(0), "0:00")
        XCTAssertEqual(ClipsSummaryFormatting.clock(65.99), "1:05")
        XCTAssertEqual(ClipsSummaryFormatting.clock(3_665.99), "1:01:05")
        XCTAssertEqual(ClipsSummaryFormatting.compact(0), "0m 0s")
        XCTAssertEqual(ClipsSummaryFormatting.compact(991), "16m 31s")
        XCTAssertEqual(ClipsSummaryFormatting.compact(3_691), "1h 1m 31s")
        XCTAssertEqual(ClipsSummaryFormatting.roundedMinutes(991), "17m")
        XCTAssertEqual(ClipsSummaryFormatting.roundedMinutes(3_624), "60m")
        XCTAssertEqual(ClipsSummaryFormatting.axis(30), "30 sec")
        XCTAssertEqual(ClipsSummaryFormatting.axis(1_799), "29 min")
        XCTAssertEqual(ClipsSummaryFormatting.axis(4_500), "1h 15m")
    }

    func testFormattingUsesConfirmedPluralization() {
        XCTAssertEqual(ClipsSummaryFormatting.foundShots(1), "shot found")
        XCTAssertEqual(ClipsSummaryFormatting.foundShots(2), "shots found")
        XCTAssertEqual(ClipsSummaryFormatting.activeSegments(1), "active segment")
        XCTAssertEqual(ClipsSummaryFormatting.activeSegments(2), "active segments")
        XCTAssertEqual(ClipsSummaryFormatting.longestClip(shots: 1, seconds: 39), "shot • 0:39")
        XCTAssertEqual(ClipsSummaryFormatting.longestClip(shots: 2, seconds: 39), "shots • 0:39")
        XCTAssertEqual(ClipsSummaryFormatting.peakRange(bucketIndex: 60), "min 60-61")
        XCTAssertEqual(ClipsSummaryFormatting.peakShots(1), "1 shot")
        XCTAssertEqual(ClipsSummaryFormatting.peakShots(2), "2 shots")
    }

    func testTimelineLayoutCapsSparseBarsAndAlignsOuterEdges() {
        let singleLayout = ClipsSummaryTimelineLayout.make(bucketCount: 1, availableWidth: 303)
        XCTAssertEqual(singleLayout.barWidth, 12)
        XCTAssertEqual(singleLayout.gap, 0)
        XCTAssertEqual(singleLayout.barCornerRadius, 6)

        let sparseLayout = ClipsSummaryTimelineLayout.make(bucketCount: 2, availableWidth: 303)
        XCTAssertEqual(sparseLayout.barWidth, 12)
        XCTAssertEqual(sparseLayout.gap, 279)
        XCTAssertEqual(2 * sparseLayout.barWidth + sparseLayout.gap, 303)

        let denseLayout = ClipsSummaryTimelineLayout.make(bucketCount: 35, availableWidth: 303)
        XCTAssertEqual(denseLayout.barWidth / denseLayout.gap, 5.0 / 6.0, accuracy: 0.0001)
        XCTAssertEqual(35 * denseLayout.barWidth + 34 * denseLayout.gap, 303, accuracy: 0.0001)
        XCTAssertEqual(denseLayout.barCornerRadius, denseLayout.barWidth / 2, accuracy: 0.0001)
        XCTAssertLessThan(
            ClipsSummaryTimelineLayout.make(bucketCount: 600, availableWidth: 303).barWidth,
            1
        )
    }

    func testTimelineHeightScalesToTheConfirmedMaximum() {
        XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 0, maximum: 10), 0)
        XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 10, maximum: 10), 128)
        XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 5, maximum: 10), 64)
    }

    func testProgressLabelLeadingClampsAtBothTrackEdgesAndCentersAtHalfFill() {
        XCTAssertEqual(
            ClipsSummaryProgressLabelLayout.leading(fillX: 0, labelWidth: 30, trackWidth: 303),
            0
        )
        XCTAssertEqual(
            ClipsSummaryProgressLabelLayout.leading(fillX: 151.5, labelWidth: 30, trackWidth: 303),
            136.5,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            ClipsSummaryProgressLabelLayout.leading(fillX: 303, labelWidth: 30, trackWidth: 303),
            273
        )
    }

    func testProgressLabelStartsSixPointsBelowTheTrack() {
        XCTAssertEqual(
            ClipsSummaryProgressLabelLayout.topOffset(trackHeight: 9, gap: 6),
            15
        )
    }

    func testSummaryRatioRingUsesConfirmedOuterGeometryAndDotEndpoints() {
        XCTAssertEqual(SummaryRatioRingGeometry.outerDiameter, 132)
        XCTAssertEqual(SummaryRatioRingGeometry.lineWidth, 17)
        XCTAssertEqual(SummaryRatioRingGeometry.centerlineDiameter, 115)
        XCTAssertEqual(SummaryRatioRingGeometry.dotDiameter, 8)
        XCTAssertEqual((SummaryRatioRingGeometry.lineWidth - SummaryRatioRingGeometry.dotDiameter) / 2, 4.5)
        XCTAssertEqual(SummaryRatioRingGeometry.strokeInset, 8.5)
        XCTAssertEqual(SummaryRatioRingGeometry.dotCenterRadius, 57.5)
        XCTAssertEqual(SummaryRatioRingGeometry.startRotationDegrees, 90)
        XCTAssertFalse(SummaryRatioRingGeometry.showsDot(fraction: 0))
        XCTAssertTrue(SummaryRatioRingGeometry.showsDot(fraction: 0.5))
        XCTAssertFalse(SummaryRatioRingGeometry.showsDot(fraction: 1))

        let start = SummaryRatioRingGeometry.dotOffset(fraction: 0)
        XCTAssertEqual(start.width, 0, accuracy: 0.0001)
        XCTAssertEqual(start.height, 57.5, accuracy: 0.0001)

        let quarter = SummaryRatioRingGeometry.dotOffset(fraction: 0.25)
        XCTAssertEqual(quarter.width, -57.5, accuracy: 0.0001)
        XCTAssertEqual(quarter.height, 0, accuracy: 0.0001)
    }

    func testSummaryRatioArcIsEmptyAtZeroAndClampsToUnitRange() {
        XCTAssertEqual(SummaryRatioRingGeometry.arcFraction(fraction: -1), 0)
        XCTAssertEqual(SummaryRatioRingGeometry.arcFraction(fraction: 0), 0)
        XCTAssertEqual(SummaryRatioRingGeometry.arcFraction(fraction: 0.5), 0.5)
        XCTAssertEqual(SummaryRatioRingGeometry.arcFraction(fraction: 2), 1)
    }

    func testSectionSelectionRejectsRepeatedAndOverlayBlockedChangesButNotLegacyOperationLock() {
        XCTAssertNil(ClipsSectionSelectionPolicy.decision(
            current: .clips,
            target: .clips,
            hasBlockingOverlay: false
        ))
        XCTAssertEqual(
            ClipsSectionSelectionPolicy.decision(
                current: .clips,
                target: .summary,
                hasBlockingOverlay: false
            ),
            ClipsSectionSelectionDecision(
                section: .summary,
                pausesPlayback: true,
                dismissesSpeedMenu: true
            )
        )
        XCTAssertNil(ClipsSectionSelectionPolicy.decision(
            current: .clips,
            target: .summary,
            hasBlockingOverlay: true
        ))
    }

    func testSectionSelectionPausesOnlyWhenEnteringSummary() {
        XCTAssertEqual(
            ClipsSectionSelectionPolicy.decision(
                current: .clips,
                target: .summary,
                hasBlockingOverlay: false
            ),
            ClipsSectionSelectionDecision(
                section: .summary,
                pausesPlayback: true,
                dismissesSpeedMenu: true
            )
        )
        XCTAssertEqual(
            ClipsSectionSelectionPolicy.decision(
                current: .summary,
                target: .clips,
                hasBlockingOverlay: false
            ),
            ClipsSectionSelectionDecision(
                section: .clips,
                pausesPlayback: false,
                dismissesSpeedMenu: false
            )
        )
    }
}
