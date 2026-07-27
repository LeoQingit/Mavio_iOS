import CoreMedia
import CoreGraphics
import XCTest
@testable import Mavio

final class ClipsFormattingTests: XCTestCase {
    func testTimeFormatsUseFlooredSecondsAndConfirmedUnits() {
        XCTAssertEqual(ClipsFormatting.timestamp(seconds: 65.99), "1:05")
        XCTAssertEqual(ClipsFormatting.timestamp(seconds: 3_665.9), "1:01:05")
        XCTAssertEqual(
            ClipsFormatting.clipDuration(CMTime(seconds: 65.99, preferredTimescale: 600)),
            "01:05"
        )
        XCTAssertEqual(
            ClipsFormatting.compactDuration(CMTime(seconds: 3_605, preferredTimescale: 600)),
            "1h 5s"
        )
    }

    func testOrdinalsShotsAndReductionFollowClipsCopyRules() {
        XCTAssertEqual(ClipsFormatting.ordinal(4), "04")
        XCTAssertEqual(ClipsFormatting.ordinal(104), "104")
        XCTAssertEqual(ClipsFormatting.shots(1), "1 shot")
        XCTAssertEqual(ClipsFormatting.shots(0), "0 shots")
        XCTAssertEqual(
            ClipsFormatting.reviewReduction(
                original: CMTime(seconds: 100, preferredTimescale: 600),
                active: CMTime(seconds: 24.5, preferredTimescale: 600)
            ),
            76
        )
    }

    func testSpeedMenuAlignsToButtonTrailingEdgeAndOverlapsByTwoPoints() {
        let button = CGRect(x: 240, y: 400, width: 44, height: 44)

        let menu = ClipsMetrics.speedMenuFrame(buttonFrame: button)

        XCTAssertEqual(menu, CGRect(x: 212, y: 442, width: 72, height: 89))
    }

    func testPlaybackRateSpacingIsOnlyAppliedBesideDownloadButton() {
        XCTAssertEqual(playbackRateText(1), "1x")
        XCTAssertEqual(playbackRateText(0.5), "0.5x")
        XCTAssertEqual(playbackRateText(0.75), "0.75x")

        XCTAssertEqual(playbackRateButtonText(1), "1 x")
        XCTAssertEqual(playbackRateButtonText(0.5), "0.5 x")
        XCTAssertEqual(playbackRateButtonText(0.75), "0.75 x")
    }

    func testPlayerWidthNeverBecomesNegativeDuringInitialLayout() {
        XCTAssertEqual(ClipsMetrics.playerWidth(containerWidth: 0), 0)
        XCTAssertEqual(ClipsMetrics.playerWidth(containerWidth: 47), 0)
        XCTAssertEqual(ClipsMetrics.playerWidth(containerWidth: 375), 327)
    }

    func testFullScreenCloseButtonUsesLanhuGeometry() {
        XCTAssertEqual(FullScreenPlaybackLayout.closeIconSize, 24)
        XCTAssertEqual(FullScreenPlaybackLayout.closeButtonHitSize, 44)
        XCTAssertEqual(FullScreenPlaybackLayout.closeButtonTopGap, 20)
        XCTAssertEqual(FullScreenPlaybackLayout.closeButtonCenterY(playerBottom: 494), 536)
    }

    func testMultiSelectCancelUsesConfirmedLayout() {
        XCTAssertEqual(AllClipsToolbar.Metrics.cancelIconSize, 16)
        XCTAssertEqual(AllClipsToolbar.Metrics.cancelItemSpacing, 4)
        XCTAssertEqual(AllClipsToolbar.Metrics.cancelButtonSize, CGSize(width: 72, height: 22))
    }

    func testScrubTranslationUsesFixedTrackWidthAndClampsToEndpoints() {
        XCTAssertEqual(
            ClipScrubTranslation.fraction(start: 0.25, translationX: 50, trackWidth: 200),
            0.5
        )
        XCTAssertEqual(
            ClipScrubTranslation.fraction(start: 0.1, translationX: -100, trackWidth: 200),
            0
        )
        XCTAssertEqual(
            ClipScrubTranslation.fraction(start: 0.9, translationX: 100, trackWidth: 200),
            1
        )
    }

    func testCancelledScrubFinishesAtLastValidFractionAndResetsState() {
        var interaction = ClipScrubInteraction()
        XCTAssertEqual(interaction.begin(progress: 0.25, locationX: 10), 0.25)
        XCTAssertEqual(interaction.update(locationX: 110, trackWidth: 200), 0.75)

        XCTAssertEqual(interaction.finish(locationX: nil, trackWidth: 200), 0.75)
        XCTAssertNil(interaction.finish(locationX: nil, trackWidth: 200))

        XCTAssertEqual(interaction.begin(progress: 0.75, locationX: 110), 0.75)
        XCTAssertEqual(interaction.update(locationX: 150, trackWidth: 200), 0.95)
        XCTAssertEqual(interaction.finish(locationX: 150, trackWidth: 200), 0.95)
    }
}
