import UIKit
import XCTest
@testable import Mavio

final class RecordingGuideLayoutTests: XCTestCase {
    func testReferenceChromeUsesPhysicalCoordinates() {
        let viewport = makeViewport(width: 812, safeArea: .init(top: 17, leading: 59, bottom: 21, trailing: 59))

        XCTAssertEqual(
            RecordingGuideLayout.designTitleFrame(in: viewport),
            CGRect(x: 0, y: 60, width: 812, height: 24)
        )
        XCTAssertEqual(
            RecordingGuideLayout.closeVisualFrame(in: viewport),
            CGRect(x: 24, y: 62, width: 20, height: 20)
        )
        XCTAssertEqual(
            RecordingGuideLayout.closeHitFrame(in: viewport),
            CGRect(x: 12, y: 50, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.indicatorFrame(in: viewport),
            CGRect(x: 740, y: 70, width: 48, height: 4)
        )
        XCTAssertEqual(
            RecordingGuideLayout.indicatorSegmentFrames(activeIndex: 1, in: viewport),
            [
                CGRect(x: 740, y: 70, width: 10, height: 4),
                CGRect(x: 754, y: 70, width: 20, height: 4),
                CGRect(x: 778, y: 70, width: 10, height: 4)
            ]
        )
        XCTAssertEqual(
            RecordingGuideLayout.indicatorFrame(in: viewport).midY,
            RecordingGuideLayout.closeVisualFrame(in: viewport).midY
        )
    }

    func testReferenceCardAndBadgeGeometry() {
        let viewport = makeViewport(width: 812)
        let mountCards = RecordingGuideLayout.cardFrames(for: .mountItHigh, in: viewport)
        let frameCards = RecordingGuideLayout.cardFrames(for: .fillTheFrame, in: viewport)

        XCTAssertEqual(
            mountCards,
            [
                CGRect(x: 78, y: 111, width: 320, height: 148),
                CGRect(x: 414, y: 111, width: 320, height: 148)
            ]
        )
        XCTAssertEqual(
            frameCards,
            [
                CGRect(x: 78, y: 111, width: 208, height: 148),
                CGRect(x: 302, y: 111, width: 208, height: 148),
                CGRect(x: 526, y: 111, width: 208, height: 148)
            ]
        )
        XCTAssertEqual(
            RecordingGuideLayout.badgeFrames(for: .mountItHigh, in: viewport),
            [
                CGRect(x: 218, y: 239, width: 40, height: 40),
                CGRect(x: 554, y: 239, width: 40, height: 40)
            ]
        )
        XCTAssertEqual(
            RecordingGuideLayout.badgeFrames(for: .fillTheFrame, in: viewport).map(\.midY),
            [259, 259, 259]
        )
        XCTAssertTrue(RecordingGuideLayout.badgeFrames(for: .betterResults, in: viewport).isEmpty)

        XCTAssertEqual(
            RecordingGuideLayout.cardFrames(for: .betterResults, in: viewport),
            frameCards
        )
    }

    func testCompactCardsScaleButFixedGapsAndMarginsDoNot() {
        let viewport = makeViewport(width: 667)
        let mountScale = RecordingGuideLayout.cardScale(for: .mountItHigh, in: viewport)
        let frameScale = RecordingGuideLayout.cardScale(for: .fillTheFrame, in: viewport)
        let mountCards = RecordingGuideLayout.cardFrames(for: .mountItHigh, in: viewport)
        let frameCards = RecordingGuideLayout.cardFrames(for: .fillTheFrame, in: viewport)

        XCTAssertEqual(mountScale, 495 / 640, accuracy: 0.000_001)
        XCTAssertEqual(frameScale, 479 / 624, accuracy: 0.000_001)
        XCTAssertEqual(mountCards.first?.minX, 78)
        XCTAssertEqual(mountCards.last?.maxX, 589)
        XCTAssertEqual(mountCards[1].minX - mountCards[0].maxX, 16)
        XCTAssertEqual(frameCards[0].minX, 78, accuracy: 0.000_001)
        XCTAssertEqual(frameCards[2].maxX, 589, accuracy: 0.000_001)
        XCTAssertEqual(frameCards[1].minX - frameCards[0].maxX, 16, accuracy: 0.000_001)
        XCTAssertEqual(frameCards[2].minX - frameCards[1].maxX, 16, accuracy: 0.000_001)
        XCTAssertEqual(mountCards.map(\.midY), [185, 185])
        XCTAssertEqual(frameCards.map(\.midY), [185, 185, 185])

        let badges = RecordingGuideLayout.badgeFrames(for: .fillTheFrame, in: viewport)
        XCTAssertEqual(badges[0].midX, frameCards[0].midX, accuracy: 0.000_001)
        XCTAssertEqual(badges[0].midY, frameCards[0].maxY, accuracy: 0.000_001)
        XCTAssertEqual(badges[0].width, 40 * frameScale, accuracy: 0.000_001)
    }

    func testCardsScaleBelowReferenceAndNeverScaleAboveIt() {
        let narrow = makeViewport(width: 600)
        let wide = makeViewport(width: 900)

        XCTAssertEqual(
            RecordingGuideLayout.cardScale(for: .mountItHigh, in: narrow),
            428 / 640,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            RecordingGuideLayout.cardScale(for: .fillTheFrame, in: narrow),
            412 / 624,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            RecordingGuideLayout.cardFrames(for: .mountItHigh, in: narrow)[0].minX,
            78,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            RecordingGuideLayout.cardFrames(for: .fillTheFrame, in: narrow)[2].maxX,
            522,
            accuracy: 0.000_001
        )

        XCTAssertEqual(RecordingGuideLayout.cardScale(for: .mountItHigh, in: wide), 1)
        XCTAssertEqual(RecordingGuideLayout.cardScale(for: .betterResults, in: wide), 1)
        XCTAssertEqual(
            RecordingGuideLayout.cardFrames(for: .mountItHigh, in: wide).first?.minX,
            122
        )
        XCTAssertEqual(
            RecordingGuideLayout.cardFrames(for: .betterResults, in: wide).last?.maxX,
            778
        )
    }

    func testBottomControlsAndSkipPreserveSpacingAtEveryWidth() {
        let reference = makeViewport(width: 812)
        let compact = makeViewport(width: 667)
        let narrow = makeViewport(width: 600)
        let wide = makeViewport(width: 900)

        let referencePageButtons = RecordingGuideLayout.bottomButtonFrames(
            for: .fillTheFrame,
            in: reference
        )
        XCTAssertEqual(referencePageButtons.back, CGRect(x: 312, y: 295, width: 86, height: 48))
        XCTAssertEqual(referencePageButtons.primary, CGRect(x: 414, y: 295, width: 86, height: 48))

        let referenceFinal = RecordingGuideLayout.bottomButtonFrames(
            for: .betterResults,
            in: reference
        )
        XCTAssertEqual(referenceFinal.back, CGRect(x: 225, y: 295, width: 86, height: 48))
        XCTAssertEqual(referenceFinal.primary, CGRect(x: 327, y: 295, width: 260, height: 48))
        XCTAssertEqual(
            RecordingGuideLayout.skipFrame(in: reference),
            CGRect(x: 666, y: 309, width: 122, height: 20)
        )

        assertFinalSpacing(viewport: compact, expectedPrimaryWidth: 241, expectedGap: 16)
        assertFinalSpacing(viewport: narrow, expectedPrimaryWidth: 174, expectedGap: 16)
        assertFinalSpacing(viewport: wide, expectedPrimaryWidth: 260, expectedGap: 123)
    }

    func testLanhuColorsAndSizingContract() {
        XCTAssertEqual(RecordingGuideLayout.designBackgroundHex, 0x0C0C10)
        XCTAssertEqual(RecordingGuideLayout.accentHex, 0xCBFF3D)
        XCTAssertEqual(RecordingGuideLayout.activeContentHex, 0x1D1D1D)
        XCTAssertEqual(RecordingGuideLayout.secondaryHex, 0x727285)
        XCTAssertEqual(RecordingGuideLayout.disabledBackHex, 0x202026)
        XCTAssertEqual(RecordingGuideLayout.disabledBackBorderOpacity, 0.05)
        XCTAssertEqual(RecordingGuideLayout.cardCornerRadius, 12)
        XCTAssertEqual(RecordingGuideLayout.bottomButtonCornerRadius, 30)
        XCTAssertEqual(RecordingGuideLayout.skipSize, CGSize(width: 122, height: 20))
        XCTAssertEqual(RecordingGuideLayout.skipCheckboxCornerRadius, 6)
    }

    func testApprovedLanhuVectorAssetsLoadAtExportedSizes() throws {
        let expectedSizes: [String: CGSize] = [
            MavioUI.Assets.recordingGuideMountTooLowCard: CGSize(width: 320, height: 148),
            MavioUI.Assets.recordingGuideMountHighCard: CGSize(width: 320, height: 148),
            MavioUI.Assets.recordingGuideFrameTooWideCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideFrameCorrectCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideFrameTooTightCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideShadeCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideCallsMutedCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideSteadyMountCard: CGSize(width: 208, height: 148),
            MavioUI.Assets.recordingGuideMountCorrectBadge: CGSize(width: 40, height: 40),
            MavioUI.Assets.recordingGuideMountWrongBadge: CGSize(width: 40, height: 40),
            MavioUI.Assets.recordingGuideFrameTooWideBadge: CGSize(width: 40, height: 40),
            MavioUI.Assets.recordingGuideFrameCorrectBadge: CGSize(width: 40, height: 40),
            MavioUI.Assets.recordingGuideFrameTooTightBadge: CGSize(width: 40, height: 40),
            MavioUI.Assets.recordingGuideCloseIcon: CGSize(width: 20, height: 20),
            MavioUI.Assets.recordingGuideBackDisabledIcon: CGSize(width: 24, height: 24),
            MavioUI.Assets.recordingGuideBackActiveIcon: CGSize(width: 24, height: 24),
            MavioUI.Assets.recordingGuideNextActiveIcon: CGSize(width: 24, height: 24),
            MavioUI.Assets.recordingGuideStartIcon: CGSize(width: 18, height: 18),
            MavioUI.Assets.recordingGuideCheckboxChecked: CGSize(width: 20, height: 20)
        ]

        for (name, expectedSize) in expectedSizes {
            XCTAssertEqual(try XCTUnwrap(UIImage(named: name), name).size, expectedSize, name)
        }
    }

    private func makeViewport(
        width: CGFloat,
        safeArea: RecordingGuideSafeArea = .zero
    ) -> RecordingGuideViewport {
        RecordingGuideViewport(
            size: CGSize(width: width, height: 375),
            safeArea: safeArea,
            displayScale: 3
        )
    }

    private func assertFinalSpacing(
        viewport: RecordingGuideViewport,
        expectedPrimaryWidth: CGFloat,
        expectedGap: CGFloat
    ) {
        let buttons = RecordingGuideLayout.bottomButtonFrames(for: .betterResults, in: viewport)
        let skip = RecordingGuideLayout.skipFrame(in: viewport)

        XCTAssertEqual(buttons.primary.width, expectedPrimaryWidth)
        XCTAssertEqual(skip.minX - buttons.primary.maxX, expectedGap)
        XCTAssertEqual(buttons.back.midY, viewport.size.height - 56)
        XCTAssertEqual(buttons.primary.midY, skip.midY)
        XCTAssertEqual(buttons.back.minX + buttons.primary.maxX, viewport.size.width)
    }
}
