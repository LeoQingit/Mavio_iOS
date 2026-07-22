import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class RecordingGuideLayoutTests: XCTestCase {
    func testGlobalCanvasColorAndMotionContract() {
        XCTAssertEqual(RecordingGuideLayout.referenceCanvas, CGSize(width: 812, height: 375))
        XCTAssertEqual(RecordingGuideLayout.compactCanvas, CGSize(width: 667, height: 375))
        XCTAssertEqual(RecordingGuideLayout.backgroundHex, 0x0C0C10)
        XCTAssertEqual(RecordingGuideLayout.reminderCardHex, 0x131317)
        XCTAssertEqual(RecordingGuideLayout.secondaryTextOpacity, 0.8)
        XCTAssertEqual(RecordingGuideLayout.controlBackgroundOpacity, 0.1)
        XCTAssertEqual(RecordingGuideLayout.controlPressedBackgroundOpacity, 0.18)
        XCTAssertEqual(RecordingGuideLayout.closeBackgroundHex, 0xD9D9D9)
        XCTAssertEqual(RecordingGuideLayout.navigationBackgroundHex, 0xFFFFFF)
        XCTAssertEqual(RecordingGuideLayout.pressDuration, 0.1)
        XCTAssertEqual(RecordingGuideLayout.transitionDuration, 0.25)
        XCTAssertEqual(RecordingGuideLayout.pressCurve, .easeInOut)
        XCTAssertEqual(RecordingGuideLayout.transitionCurve, .easeInOut)
        XCTAssertEqual(RecordingGuideLayout.pressedScale, 1)
        XCTAssertFalse(RecordingGuideLayout.allowsScroll)
        XCTAssertFalse(RecordingGuideLayout.allowsSwipe)
        XCTAssertFalse(RecordingGuideLayout.showsPageControl)
        XCTAssertFalse(RecordingGuideLayout.allowsSystemEdgePop)
        XCTAssertTrue(RecordingGuideLayout.usesFixedTypography)
        XCTAssertEqual(RecordingDesign.Motion.guideTransitionDuration, 0.25)
    }

    func testControlSizesInsetsTypographyAndPressStates() {
        XCTAssertEqual(RecordingGuideLayout.closeControlSize, 44)
        XCTAssertEqual(RecordingGuideLayout.closeIconSize, 18)
        XCTAssertEqual(RecordingGuideLayout.closeSafeLeading, 24)
        XCTAssertEqual(RecordingGuideLayout.closeSafeTop, 56)
        XCTAssertEqual(RecordingGuideLayout.titleSafeTop, 38)
        XCTAssertEqual(RecordingGuideLayout.titleFontSize, 16)
        XCTAssertEqual(RecordingGuideLayout.titleLineHeight, 19)
        XCTAssertEqual(RecordingGuideLayout.titleFontWeight, .semibold)
        XCTAssertEqual(RecordingGuideLayout.skipSafeTop, 70)
        XCTAssertEqual(RecordingGuideLayout.skipSafeTrailing, 32)
        XCTAssertEqual(RecordingGuideLayout.skipHitSize, 44)
        XCTAssertEqual(RecordingGuideLayout.skipFontSize, 14)
        XCTAssertEqual(RecordingGuideLayout.skipLineHeight, 17)
        XCTAssertEqual(RecordingGuideLayout.skipFontWeight, .regular)
        XCTAssertEqual(RecordingGuideLayout.skipOpacity, 0.5)
        XCTAssertEqual(RecordingGuideLayout.skipPressedOpacity, 0.8)
        XCTAssertEqual(RecordingGuideLayout.navigationControlDiameter, 56)
        XCTAssertEqual(RecordingGuideLayout.backIconSize, 20)
        XCTAssertEqual(RecordingGuideLayout.navigationIconSize, 32)
        XCTAssertEqual(RecordingGuideLayout.navigationOuterScreenEdge, 32)
        XCTAssertEqual(RecordingGuideLayout.finalActionDiameter, 80)
        XCTAssertEqual(RecordingGuideLayout.finalActionIconSize, 40)
        XCTAssertTrue(RecordingGuideLayout.controlsEnabled(isTransitioning: false))
        XCTAssertFalse(RecordingGuideLayout.controlsEnabled(isTransitioning: true))
    }

    func testGuideChromeOpacityChangesMatchPageSemantics() {
        XCTAssertEqual(
            RecordingGuideChromeState(page: .tripod),
            .init(backOpacity: 0, skipOpacity: 1, nextOpacity: 1, finalActionOpacity: 0)
        )
        XCTAssertEqual(
            RecordingGuideChromeState(page: .height),
            .init(backOpacity: 1, skipOpacity: 1, nextOpacity: 1, finalActionOpacity: 0)
        )
        XCTAssertEqual(
            RecordingGuideChromeState(page: .zoom),
            .init(backOpacity: 1, skipOpacity: 1, nextOpacity: 1, finalActionOpacity: 0)
        )
        XCTAssertEqual(
            RecordingGuideChromeState(page: .reminders),
            .init(backOpacity: 1, skipOpacity: 0, nextOpacity: 0, finalActionOpacity: 1)
        )
    }

    func testGuideTransitionPresentationKeepsContentFixedAndCrossfadesAtExactProgress() {
        let transition = RecordingGuideTransition(
            id: 1,
            fromPage: .height,
            toPage: .zoom,
            direction: .forward
        )
        let expectations: [(Double, RecordingGuideTransitionOpacities)] = [
            (0, .init(outgoing: 1, incoming: 0)),
            (0.5, .init(outgoing: 0.5, incoming: 0.5)),
            (1, .init(outgoing: 0, incoming: 1))
        ]

        for (progress, expectedOpacities) in expectations {
            let presentation = transition.presentation(at: progress)

            XCTAssertEqual(presentation.contentOpacities, expectedOpacities)
            XCTAssertEqual(presentation.outgoingContentOffset, .zero)
            XCTAssertEqual(presentation.incomingContentOffset, .zero)
            XCTAssertEqual(presentation.chrome, RecordingGuideChromeState(page: .height))
            XCTAssertFalse(presentation.controlsEnabled)
        }
    }

    func testGuideTransitionPresentationInterpolatesOnlyChangingChrome() {
        let tripodToHeight = RecordingGuideTransition(
            id: 1,
            fromPage: .tripod,
            toPage: .height,
            direction: .forward
        )
        let heightToTripod = RecordingGuideTransition(
            id: 2,
            fromPage: .height,
            toPage: .tripod,
            direction: .backward
        )
        let zoomToReminders = RecordingGuideTransition(
            id: 3,
            fromPage: .zoom,
            toPage: .reminders,
            direction: .forward
        )
        let remindersToZoom = RecordingGuideTransition(
            id: 4,
            fromPage: .reminders,
            toPage: .zoom,
            direction: .backward
        )

        XCTAssertEqual(
            [0, 0.5, 1].map { tripodToHeight.presentation(at: $0).chrome.backOpacity },
            [0, 0.5, 1]
        )
        XCTAssertEqual(
            [0, 0.5, 1].map { heightToTripod.presentation(at: $0).chrome.backOpacity },
            [1, 0.5, 0]
        )
        XCTAssertEqual(
            zoomToReminders.presentation(at: 0.5).chrome,
            .init(backOpacity: 1, skipOpacity: 0.5, nextOpacity: 0.5, finalActionOpacity: 0.5)
        )
        XCTAssertEqual(
            remindersToZoom.presentation(at: 0.5).chrome,
            .init(backOpacity: 1, skipOpacity: 0.5, nextOpacity: 0.5, finalActionOpacity: 0.5)
        )

        for transition in [tripodToHeight, heightToTripod, zoomToReminders, remindersToZoom] {
            for progress in [0.0, 0.5, 1.0] {
                XCTAssertFalse(transition.presentation(at: progress).controlsEnabled)
            }
        }
    }

    @MainActor
    func testPixelSamplingRejectsOutOfBoundsCrop() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }

        XCTAssertNil(rgbaPixels(in: CGRect(x: 9, y: 9, width: 2, height: 2), image: image))
    }

    func testPageVisibilityAssetsAndExactCopy() {
        XCTAssertEqual(RecordingGuidePage.allCases, [.tripod, .height, .zoom, .reminders])
        XCTAssertEqual(RecordingGuidePage.tripod.title, "Tripod Setup")
        XCTAssertEqual(RecordingGuidePage.height.title, "Height Guidelines")
        XCTAssertEqual(RecordingGuidePage.zoom.title, "Zoom Guidelines")
        XCTAssertEqual(RecordingGuidePage.reminders.title, "Reminders")

        for page in RecordingGuidePage.allCases {
            XCTAssertTrue(page.controls.showsClose)
            XCTAssertEqual(page.controls.showsSkip, page != .reminders)
            XCTAssertEqual(page.controls.showsBack, page != .tripod)
        }

        XCTAssertEqual(RecordingGuidePage.tripod.controls.primaryAssetName, MavioUI.Assets.recordingGuideNext)
        XCTAssertEqual(RecordingGuidePage.height.controls.primaryAssetName, MavioUI.Assets.recordingGuideNext)
        XCTAssertEqual(RecordingGuidePage.zoom.controls.primaryAssetName, MavioUI.Assets.recordingGuideNext)
        XCTAssertEqual(RecordingGuidePage.reminders.controls.primaryAssetName, MavioUI.Assets.recordingGuideCamera)
        XCTAssertEqual(RecordingGuidePage.tripod.controls.primaryDiameter, 56)
        XCTAssertEqual(RecordingGuidePage.reminders.controls.primaryDiameter, 80)
        XCTAssertEqual(RecordingGuideCopy.tripodCaption, "Place your tripod in the green area")
        XCTAssertEqual(
            RecordingGuideCopy.heightDescription,
            "Ensure that a few feet behind each baseline is visible and that the top of the net doesn't overlap with the far service/base line."
        )
        XCTAssertEqual(
            RecordingGuideCopy.zoomDescription,
            "For optimal accuracy, zoom in as close to the court as you can while still keeping all corners of the singles court visible on screen."
        )
        XCTAssertEqual(
            RecordingGuideCopy.reminders,
            [
                "Try to position your device in the shade whenever possible.",
                "Enable Fitness Focus to ensure calls don\u{2019}t interrupt your recording.",
                "Turn on Low Power Mode to help your battery last longer."
            ]
        )
    }

    func testTripodGeometryAndCaptionTypography() {
        let viewport = regularViewport()
        let image = RecordingGuideLayout.tripodImageFrame(in: viewport)
        let caption = RecordingGuideLayout.tripodCaptionFrame(in: viewport)

        XCTAssertEqual(image, CGRect(x: 256, y: 84.5, width: 300, height: 200))
        XCTAssertEqual(image.midX, viewport.size.width / 2)
        XCTAssertEqual(image.midY, viewport.size.height / 2 - 3)
        XCTAssertEqual(caption, CGRect(x: 256, y: 308.5, width: 300, height: 17))
        XCTAssertEqual(caption.minY - image.maxY, 24)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionFontSize, 14)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionLineHeight, 17)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionFontWeight, .regular)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionOpacity, 0.8)
    }

    func testRegularGuidelineGeometryOrderTypographyAndColors() {
        let viewport = regularViewport()
        let frames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
        let labels = RecordingGuideLayout.guidelineLabelFrames(in: viewport)

        XCTAssertEqual(frames.count, 4)
        XCTAssertEqual(
            frames[0],
            CGRect(
                x: 139.5,
                y: 135.33333333333334,
                width: 135,
                height: 104.33333333333333
            )
        )
        XCTAssertEqual(frames[1].minX - frames[0].maxX, 7)
        XCTAssertEqual(frames[2].minX - frames[1].maxX, 7)
        XCTAssertEqual(frames[3].minX - frames[2].maxX, 7)
        XCTAssertEqual(frames[3].maxX, 700.5)
        XCTAssertEqual(labels.map(\.midX), frames.map(\.midX))
        XCTAssertTrue(zip(labels, frames).allSatisfy { label, image in
            label.minY - image.maxY == 12 && label.height == 16
        })
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelFontSize, 14)
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelLineHeight, 16)
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelFontWeight, .medium)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionFontSize, 14)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionLineHeight, 17)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionFontWeight, .regular)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionOpacity, 0.8)

        XCTAssertEqual(RecordingGuidelineSpec.labels, ["GOOD", "BETTER", "OPTIMAL", "SUBOPTIMAL"])
        XCTAssertEqual(RecordingGuidelineSpec.labelColorHexes, [0xFFCC00, 0xFF9500, 0x34C759, 0x93E003])
        XCTAssertEqual(
            RecordingGuidelineSpec.heightAssetNames,
            [
                MavioUI.Assets.recordingHeightGood,
                MavioUI.Assets.recordingHeightBetter,
                MavioUI.Assets.recordingHeightOptimal,
                MavioUI.Assets.recordingHeightSuboptimal
            ]
        )
        XCTAssertEqual(
            RecordingGuidelineSpec.zoomAssetNames,
            [
                MavioUI.Assets.recordingZoomGood,
                MavioUI.Assets.recordingZoomBetter,
                MavioUI.Assets.recordingZoomOptimal,
                MavioUI.Assets.recordingZoomSuboptimal
            ]
        )

        let heightDescription = RecordingGuideLayout.guidelineDescriptionFrame(for: .height, in: viewport)
        XCTAssertEqual(
            heightDescription,
            CGRect(x: 196.5, y: 290.6666666666667, width: 419, height: 34)
        )
        XCTAssertEqual(heightDescription.minY - labels[0].maxY, 23)
        let zoomDescription = RecordingGuideLayout.guidelineDescriptionFrame(for: .zoom, in: viewport)
        XCTAssertEqual(
            zoomDescription,
            CGRect(x: 185.5, y: 290.6666666666667, width: 441, height: 34)
        )
    }

    func testCompactGuidelineFramesPreserveControlGapsAndAlignBothAxesToPixels() {
        let viewport = compactViewport()
        let frames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
        let labels = RecordingGuideLayout.guidelineLabelFrames(in: viewport)
        let leftNavigation = RecordingGuideLayout.backControlFrame(in: viewport)
        let rightNavigation = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)

        XCTAssertEqual(RecordingGuideLayout.guidelineOuterImageGap, 23)
        XCTAssertEqual(frames.map(\.width), [110, 110, 110, 110])
        XCTAssertEqual(frames.map(\.height), [85, 85, 85, 85])
        XCTAssertEqual(frames[0].minX - leftNavigation.maxX, 23)
        XCTAssertEqual(rightNavigation.minX - frames[3].maxX, 23)
        XCTAssertEqual(frames[1].minX - frames[0].maxX, 7)
        XCTAssertEqual(frames[2].minX - frames[1].maxX, 7)
        XCTAssertEqual(frames[3].minX - frames[2].maxX, 7)
        XCTAssertLessThanOrEqual(frames[0].width, 142)
        XCTAssertLessThanOrEqual(frames[0].height, 110)
        XCTAssertEqual(labels.map(\.midX), frames.map(\.midX))
        XCTAssertTrue(zip(labels, frames).allSatisfy { label, image in
            label.minY - image.maxY == 12 && label.height == 16
        })

        for frame in frames {
            assertPixelAligned(frame.minX, scale: viewport.displayScale)
            assertPixelAligned(frame.midX, scale: viewport.displayScale)
            assertPixelAligned(frame.maxX, scale: viewport.displayScale)
            assertPixelAligned(frame.minY, scale: viewport.displayScale)
            assertPixelAligned(frame.midY, scale: viewport.displayScale)
            assertPixelAligned(frame.maxY, scale: viewport.displayScale)
        }

        XCTAssertEqual(
            RecordingGuideLayout.guidelineImageSize(contentWidth: 900, displayScale: 3),
            CGSize(width: 142, height: 110)
        )
    }

    func testControlFramesUsePhysicalScreenAndDefaultLeadingCameraSide() {
        let viewport = regularViewport()

        XCTAssertEqual(
            RecordingGuideLayout.closeControlFrame(in: viewport),
            CGRect(x: 24, y: 56, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.titleFrame(in: viewport),
            CGRect(x: 0, y: 38, width: 812, height: 19)
        )
        XCTAssertEqual(
            RecordingGuideLayout.skipHitFrame(in: viewport),
            CGRect(x: 736, y: 56.5, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.backControlFrame(in: viewport),
            CGRect(x: 60, y: 159.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport),
            CGRect(x: 724, y: 159.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .reminders, in: viewport),
            CGRect(x: 700, y: 147.5, width: 80, height: 80)
        )
    }

    func testLandscapeRightUsesLeadingCameraSafeEdgeAndPhysicalTrailingEdge() {
        let viewport = RecordingGuideViewport(
            size: CGSize(width: 852, height: 393),
            safeArea: .init(top: 0, leading: 59, bottom: 21, trailing: 0),
            displayScale: 3,
            landscapeOrientation: .landscapeRight
        )

        XCTAssertEqual(
            RecordingGuideLayout.closeControlFrame(in: viewport),
            CGRect(x: 24, y: 56, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.skipHitFrame(in: viewport),
            CGRect(x: 776, y: 56.5, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.backControlFrame(in: viewport),
            CGRect(x: 75, y: 168.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport),
            CGRect(x: 764, y: 168.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .reminders, in: viewport),
            CGRect(x: 740, y: 156.5, width: 80, height: 80)
        )
    }

    func testLandscapeLeftUsesPhysicalLeadingEdgeAndTrailingCameraSafeEdge() {
        let viewport = RecordingGuideViewport(
            size: CGSize(width: 852, height: 393),
            safeArea: .init(top: 0, leading: 0, bottom: 21, trailing: 59),
            displayScale: 3,
            landscapeOrientation: .landscapeLeft
        )

        XCTAssertEqual(
            RecordingGuideLayout.closeControlFrame(in: viewport),
            CGRect(x: 24, y: 56, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.skipHitFrame(in: viewport),
            CGRect(x: 776, y: 56.5, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.backControlFrame(in: viewport),
            CGRect(x: 32, y: 168.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport),
            CGRect(x: 721, y: 168.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .reminders, in: viewport),
            CGRect(x: 697, y: 156.5, width: 80, height: 80)
        )
    }

    func testLandscapeDirectionsKeepGuidelineImagesOutsideNavigationControls() {
        for orientation in [
            RecordingLandscapeOrientation.landscapeLeft,
            .landscapeRight
        ] {
            let viewport = regularViewport(orientation: orientation)
            let frames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
            let back = RecordingGuideLayout.backControlFrame(in: viewport)
            let primary = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)

            XCTAssertGreaterThanOrEqual(
                frames[0].minX - back.maxX,
                RecordingGuideLayout.guidelineOuterImageGap
            )
            XCTAssertGreaterThanOrEqual(
                primary.minX - frames[3].maxX,
                RecordingGuideLayout.guidelineOuterImageGap
            )
            XCTAssertLessThanOrEqual(
                abs(
                    (frames[0].minX - back.maxX)
                        - (primary.minX - frames[3].maxX)
                ),
                1 / viewport.displayScale
            )
        }
    }

    func testReminderCardRowsAndFinalActionGeometry() {
        let viewport = regularViewport()
        let card = RecordingGuideLayout.reminderCardFrame(in: viewport)
        let icons = RecordingGuideLayout.reminderIconFrames(in: viewport)
        let texts = RecordingGuideLayout.reminderTextFrames(in: viewport)

        XCTAssertEqual(card, CGRect(x: 226, y: 97, width: 360, height: 218))
        XCTAssertEqual(card.minY - 0, 97)
        XCTAssertEqual(viewport.size.height - card.maxY, 60)
        XCTAssertEqual(card.minY - (viewport.size.height - card.maxY), 37)
        XCTAssertEqual(RecordingGuideLayout.reminderCardCornerRadius, 16)
        XCTAssertEqual(RecordingGuideLayout.reminderIconSize, 40)
        XCTAssertEqual(RecordingGuideLayout.reminderIconLeading, 24)
        XCTAssertEqual(RecordingGuideLayout.reminderFirstTop, 27)
        XCTAssertEqual(RecordingGuideLayout.reminderRowCenterSpacing, 62)
        XCTAssertEqual(RecordingGuideLayout.reminderIconTextGap, 24)
        XCTAssertEqual(RecordingGuideLayout.reminderTextTrailing, 24)
        XCTAssertEqual(RecordingGuideLayout.reminderLastBottom, 27)
        XCTAssertEqual(RecordingGuideLayout.reminderTextMaximumLines, 2)
        XCTAssertEqual(icons[0], CGRect(x: 250, y: 124, width: 40, height: 40))
        XCTAssertEqual(icons[1].midY - icons[0].midY, 62)
        XCTAssertEqual(icons[2].midY - icons[1].midY, 62)
        XCTAssertEqual(card.maxY - icons[2].maxY, 27)
        XCTAssertEqual(texts.map(\.midY), icons.map(\.midY))
        XCTAssertTrue(texts.allSatisfy { $0.width == 248 && $0.height == 34 })
        XCTAssertEqual(
            RecordingGuidelineSpec.reminderAssetNames,
            [
                MavioUI.Assets.recordingReminderShade,
                MavioUI.Assets.recordingReminderFitnessFocus,
                MavioUI.Assets.recordingReminderLowPower
            ]
        )
    }

    @MainActor
    func testFixedBodyRendererFitsEveryApprovedCopyBlockInTwoExactLines() throws {
        let cases: [(text: String, width: CGFloat, alignment: NSTextAlignment)] = [
            (RecordingGuideCopy.heightDescription, 419, .center),
            (RecordingGuideCopy.zoomDescription, 441, .center)
        ] + RecordingGuideCopy.reminders.map { ($0, 248, .left) }

        for textCase in cases {
            let label = RecordingGuideFixedLineText.makeLabel(
                text: textCase.text,
                width: textCase.width,
                alignment: textCase.alignment
            )

            XCTAssertEqual(label.numberOfLines, 2)
            XCTAssertEqual(label.lineBreakMode, .byClipping)
            XCTAssertFalse(label.adjustsFontForContentSizeCategory)
            XCTAssertEqual(
                label.renderedLines.count,
                2,
                "Approved copy must fit two lines: \(textCase.text)"
            )
            XCTAssertEqual(
                label.renderedLines.map(\.string).joined(separator: " "),
                textCase.text
            )

            for attributedLine in label.renderedLines {
                let paragraph = try XCTUnwrap(
                    attributedLine.attribute(
                        .paragraphStyle,
                        at: 0,
                        effectiveRange: nil
                    ) as? NSParagraphStyle
                )
                let font = try XCTUnwrap(
                    attributedLine.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
                )
                let inkBounds = RecordingGuideFixedLineText.inkBounds(for: attributedLine)

                XCTAssertEqual(font.pointSize, 14)
                XCTAssertEqual(paragraph.minimumLineHeight, 17)
                XCTAssertEqual(paragraph.maximumLineHeight, 17)
                XCTAssertEqual(paragraph.alignment, textCase.alignment)
                XCTAssertLessThanOrEqual(
                    inkBounds.width,
                    textCase.width,
                    "Visible glyphs exceed approved width for: \(textCase.text)"
                )
            }
        }
    }

    @MainActor
    func testRenderedDirectionalTransitionCompletesAndUnlocksThroughViewCallback() async throws {
        let flow = makeHostedFlow()
        await flow.start(source: .profile)
        let viewport = regularViewport()
        let host = host(
            RecordingFlowView(flow: flow, onAction: { _ in })
                .environment(\.recordingGuideViewportOverride, viewport),
            size: viewport.size
        )
        defer { host.window.isHidden = true }

        await flow.advanceGuide()
        XCTAssertTrue(flow.isTransitioning)
        XCTAssertEqual(flow.guideTransition?.direction, .forward)
        _ = try XCTUnwrap(flow.guideTransition)
        addTransitionFixture(
            flow: flow,
            viewport: viewport,
            name: "transition-forward-midpoint-812x375"
        )
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.height))
        XCTAssertFalse(flow.isTransitioning)
        XCTAssertNil(flow.guideTransition)

        await flow.advanceGuide()
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.zoom))
        await flow.backGuide()
        XCTAssertEqual(flow.guideTransition?.direction, .backward)
        _ = try XCTUnwrap(flow.guideTransition)
        addTransitionFixture(
            flow: flow,
            viewport: viewport,
            name: "transition-backward-midpoint-812x375"
        )
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.height))
        XCTAssertFalse(flow.isTransitioning)
        XCTAssertNil(flow.guideTransition)
    }

    @MainActor
    func testHostedRecordingFlowViewKeepsChromeFixedDuringHeightToZoomCrossfade() async throws {
        let flow = makeHostedFlow()
        await flow.start(source: .profile)
        await flow.advanceGuide()
        let heightTransition = try XCTUnwrap(flow.guideTransition)
        flow.completeGuideTransition(id: heightTransition.id)

        XCTAssertEqual(flow.route, .guide(.height))
        XCTAssertFalse(flow.isPageTransitioning)

        await flow.advanceGuide()
        let zoomTransition = try XCTUnwrap(flow.guideTransition)

        XCTAssertEqual(zoomTransition.fromPage, .height)
        XCTAssertEqual(zoomTransition.toPage, .zoom)
        XCTAssertTrue(flow.isPageTransitioning)

        let snapshots = [0.0, 0.5, 1.0].map { progress in
            snapshotHostedFlowTransition(flow, progress: progress)
        }
        let viewport = try XCTUnwrap(snapshots.first?.viewport)
        let chromeFrames = [
            "close": RecordingGuideLayout.closeControlFrame(in: viewport),
            "back": RecordingGuideLayout.backControlFrame(in: viewport),
            "next": RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport),
            "skip": RecordingGuideLayout.skipHitFrame(in: viewport)
        ]

        for snapshot in snapshots {
            XCTAssertEqual(snapshot.viewport, viewport)
            XCTAssertEqual(snapshot.image.size, viewport.size)
            XCTAssertTrue(flow.isPageTransitioning)
        }

        for (name, frame) in chromeFrames {
            for snapshot in snapshots {
                assertControlVisible(frame, in: snapshot.image, name: name)
            }

            let firstDifference = try XCTUnwrap(
                meanRGBComponentDifference(in: frame, lhs: snapshots[0].image, rhs: snapshots[1].image),
                "Invalid \(name) chrome sample during the content crossfade"
            )
            XCTAssertLessThanOrEqual(
                firstDifference,
                1,
                "\(name) chrome changed during the content crossfade"
            )
            let secondDifference = try XCTUnwrap(
                meanRGBComponentDifference(in: frame, lhs: snapshots[1].image, rhs: snapshots[2].image),
                "Invalid \(name) chrome sample after the content crossfade"
            )
            XCTAssertLessThanOrEqual(
                secondDifference,
                1,
                "\(name) chrome changed after the content crossfade"
            )
        }

        let contentFrame = RecordingGuideLayout.guidelineImageFrames(in: viewport).reduce(CGRect.null) {
            $0.union($1)
        }
        let outgoingToIncomingDifference = try XCTUnwrap(
            meanRGBComponentDifference(
                in: contentFrame,
                lhs: snapshots[0].image,
                rhs: snapshots[2].image
            ),
            "Invalid outgoing or incoming guide-content sample"
        )
        XCTAssertGreaterThan(
            outgoingToIncomingDifference,
            5,
            "Height and Zoom content did not render distinct guide assets"
        )
        let outgoingToMidpointDifference = try XCTUnwrap(
            meanRGBComponentDifference(
                in: contentFrame,
                lhs: snapshots[0].image,
                rhs: snapshots[1].image
            ),
            "Invalid outgoing or midpoint guide-content sample"
        )
        XCTAssertGreaterThan(
            outgoingToMidpointDifference,
            1,
            "Midpoint did not include incoming Zoom content"
        )
        let midpointToIncomingDifference = try XCTUnwrap(
            meanRGBComponentDifference(
                in: contentFrame,
                lhs: snapshots[1].image,
                rhs: snapshots[2].image
            ),
            "Invalid midpoint or incoming guide-content sample"
        )
        XCTAssertGreaterThan(
            midpointToIncomingDifference,
            1,
            "Midpoint did not retain outgoing Height content"
        )
    }

    @MainActor
    func testHostedTripodHeightTransitionsKeepNextFixedAndDisableChromeHitTesting() async throws {
        let flow = makeHostedFlow()
        await flow.start(source: .profile)
        let staticTripod = snapshotHostedFlowTransition(flow, progress: 0)

        await flow.advanceGuide()
        let forward = [0.0, 0.5, 1.0].map {
            snapshotHostedFlowTransition(flow, progress: $0)
        }
        let viewport = staticTripod.viewport
        let nextFrame = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)
        let backFrame = RecordingGuideLayout.backControlFrame(in: viewport)

        for snapshot in forward {
            let difference = try XCTUnwrap(
                meanRGBComponentDifference(
                    in: nextFrame,
                    lhs: staticTripod.image,
                    rhs: snapshot.image
                )
            )
            XCTAssertLessThanOrEqual(difference, 1, "Next changed during Tripod to Height")
        }
        let forwardStartBack = try XCTUnwrap(
            brightPixelCoverage(in: backFrame, image: forward[0].image)
        )
        let forwardEndBack = try XCTUnwrap(
            brightPixelCoverage(in: backFrame, image: forward[2].image)
        )
        XCTAssertLessThan(forwardStartBack, 0.05)
        XCTAssertGreaterThan(forwardEndBack, 0.2)

        let disabledHost = host(
            RecordingFlowView(
                flow: flow,
                guideTransitionProgressOverride: 0.5,
                viewportOverride: viewport,
                onAction: { _ in }
            ),
            size: viewport.size
        )
        defer { disabledHost.window.isHidden = true }
        let disabledNextHit = disabledHost.window.hitTest(
            CGPoint(x: nextFrame.midX, y: nextFrame.midY),
            with: nil
        )
        let disabledBackgroundHit = disabledHost.window.hitTest(
            CGPoint(x: viewport.size.width / 2, y: viewport.size.height - 20),
            with: nil
        )
        XCTAssertTrue(flow.isPageTransitioning)
        XCTAssertNotNil(disabledBackgroundHit)
        XCTAssertTrue(disabledNextHit === disabledBackgroundHit)

        let forwardTransition = try XCTUnwrap(flow.guideTransition)
        flow.completeGuideTransition(id: forwardTransition.id)
        let staticHeight = snapshotHostedFlowTransition(flow, progress: 1)
        await flow.backGuide()
        let backward = [0.0, 0.5, 1.0].map {
            snapshotHostedFlowTransition(flow, progress: $0)
        }

        for snapshot in backward {
            let difference = try XCTUnwrap(
                meanRGBComponentDifference(
                    in: nextFrame,
                    lhs: staticHeight.image,
                    rhs: snapshot.image
                )
            )
            XCTAssertLessThanOrEqual(difference, 1, "Next changed during Height to Tripod")
        }
        let backwardStartBack = try XCTUnwrap(
            brightPixelCoverage(in: backFrame, image: backward[0].image)
        )
        let backwardEndBack = try XCTUnwrap(
            brightPixelCoverage(in: backFrame, image: backward[2].image)
        )
        XCTAssertGreaterThan(backwardStartBack, 0.2)
        XCTAssertLessThan(backwardEndBack, 0.05)
    }

    @MainActor
    func testHostedFlowUsesNativeLandscapeSafeAreaForControls() async throws {
        let flow = makeHostedFlow()
        await flow.start(source: .profile)
        let hosted = host(
            RecordingFlowView(flow: flow, onAction: { _ in }),
            size: RecordingGuideLayout.referenceCanvas,
            additionalSafeAreaInsets: UIEdgeInsets(top: 0, left: 44, bottom: 21, right: 44)
        )
        defer { hosted.window.isHidden = true }
        try? await Task.sleep(for: .milliseconds(300))
        let nativeInsets = hosted.controller.view.safeAreaInsets
        let viewport = RecordingGuideViewport(
            size: RecordingGuideLayout.referenceCanvas,
            safeArea: RecordingGuideSafeArea(
                top: nativeInsets.top,
                leading: nativeInsets.left,
                bottom: nativeInsets.bottom,
                trailing: nativeInsets.right
            ),
            displayScale: 3
        )
        let image = snapshot(host: hosted, size: viewport.size, scale: viewport.displayScale)
        let expectedCoverage = try XCTUnwrap(
            brightPixelCoverage(
                in: RecordingGuideLayout.closeControlFrame(in: viewport),
                image: image
            )
        )
        let legacySafeAreaCloseCoverage = try XCTUnwrap(
            brightPixelCoverage(
                in: CGRect(
                    x: viewport.safeArea.leading + RecordingGuideLayout.closeSafeLeading,
                    y: RecordingGuideLayout.closeSafeTop,
                    width: RecordingGuideLayout.closeControlSize,
                    height: RecordingGuideLayout.closeControlSize
                ),
                image: image
            )
        )
        XCTAssertGreaterThan(
            expectedCoverage,
            0.2,
            "root=\(hosted.controller.view.safeAreaInsets), expected=\(expectedCoverage), legacy=\(legacySafeAreaCloseCoverage)"
        )
        XCTAssertLessThan(
            legacySafeAreaCloseCoverage,
            0.1
        )

        let expectedPrimaryCoverage = try XCTUnwrap(
            brightPixelCoverage(
                in: RecordingGuideLayout.primaryControlFrame(for: .tripod, in: viewport),
                image: image
            )
        )
        let legacySafeAreaPrimaryCoverage = try XCTUnwrap(
            brightPixelCoverage(
                in: CGRect(
                    x: viewport.size.width
                        - viewport.safeArea.trailing
                        - RecordingGuideLayout.navigationOuterScreenEdge
                        - RecordingGuideLayout.navigationControlDiameter,
                    y: (viewport.size.height - RecordingGuideLayout.navigationControlDiameter) / 2,
                    width: RecordingGuideLayout.navigationControlDiameter,
                    height: RecordingGuideLayout.navigationControlDiameter
                ),
                image: image
            )
        )
        XCTAssertGreaterThan(expectedPrimaryCoverage, 0.5)
        XCTAssertLessThan(legacySafeAreaPrimaryCoverage, 0.2)
    }

    @MainActor
    func testRecordingFlowForwardsLockedOrientationWithoutViewportOverride() async throws {
        let size = CGSize(width: 852, height: 393)
        let cases: [(RecordingLandscapeOrientation, UIEdgeInsets)] = [
            (.landscapeRight, UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 0)),
            (.landscapeLeft, UIEdgeInsets(top: 0, left: 0, bottom: 21, right: 59)),
        ]

        for (orientation, additionalInsets) in cases {
            let flow = makeHostedFlow(
                orientation: RecordingGuideFixtureOrientation(lockedLandscape: orientation)
            )
            await flow.start(source: .profile)
            await flow.advanceGuide()
            let transition = try XCTUnwrap(flow.guideTransition)
            flow.completeGuideTransition(id: transition.id)
            XCTAssertEqual(flow.route, .guide(.height))

            let hosted = host(
                RecordingFlowView(flow: flow, onAction: { _ in }),
                size: size,
                additionalSafeAreaInsets: additionalInsets
            )
            defer { hosted.window.isHidden = true }
            let insets = hosted.controller.view.safeAreaInsets
            let viewport = RecordingGuideViewport(
                size: hosted.controller.view.bounds.size,
                safeArea: RecordingGuideSafeArea(
                    top: insets.top,
                    leading: insets.left,
                    bottom: insets.bottom,
                    trailing: insets.right
                ),
                displayScale: 1,
                landscapeOrientation: flow.lockedLandscape
            )

            let image = snapshot(host: hosted, size: viewport.size, scale: viewport.displayScale)
            let oppositeOrientation: RecordingLandscapeOrientation = orientation == .landscapeRight
                ? .landscapeLeft
                : .landscapeRight
            let oppositeViewport = RecordingGuideViewport(
                size: viewport.size,
                safeArea: viewport.safeArea,
                displayScale: viewport.displayScale,
                landscapeOrientation: oppositeOrientation
            )
            let backFrame = RecordingGuideLayout.backControlFrame(in: viewport)
            let primaryFrame = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)
            XCTAssertEqual(viewport.landscapeOrientation, flow.lockedLandscape)
            XCTAssertNotEqual(backFrame, RecordingGuideLayout.backControlFrame(in: oppositeViewport))
            XCTAssertNotEqual(
                primaryFrame,
                RecordingGuideLayout.primaryControlFrame(for: .height, in: oppositeViewport)
            )
            assertControlVisible(backFrame, in: image, name: "back")
            assertControlVisible(primaryFrame, in: image, name: "next")
        }
    }

    @MainActor
    func testFlowProvidesLockedLandscapeDirectionToProductionShell() async {
        let orientation = RecordingGuideFixtureOrientation(lockedLandscape: .landscapeLeft)
        let flow = makeHostedFlow(orientation: orientation)

        await flow.start(source: .profile)

        XCTAssertEqual(flow.lockedLandscape, .landscapeLeft)
    }

    #if DEBUG
    func testDebugLaunchFixtureRequiresExplicitPageCanvasAndOrientation() throws {
        XCTAssertEqual(
            RecordingGuideDebugFixtureConfiguration.landscapeCanvas(
                forScreenSize: CGSize(width: 375, height: 812)
            ),
            RecordingGuideLayout.referenceCanvas
        )
        XCTAssertEqual(
            RecordingGuideDebugFixtureConfiguration.landscapeCanvas(
                forScreenSize: CGSize(width: 667, height: 375)
            ),
            RecordingGuideLayout.compactCanvas
        )

        for page in RecordingGuidePage.allCases {
            for (canvasName, canvas) in [
                ("812x375", RecordingGuideLayout.referenceCanvas),
                ("667x375", RecordingGuideLayout.compactCanvas)
            ] {
                for (orientationName, orientation, fileOrientation) in [
                    ("landscapeLeft", RecordingLandscapeOrientation.landscapeLeft, "landscape-left"),
                    ("landscapeRight", RecordingLandscapeOrientation.landscapeRight, "landscape-right")
                ] {
                    let configuration = try XCTUnwrap(
                        RecordingGuideDebugFixtureConfiguration(arguments: [
                            "Mavio",
                            "--recording-guide-fixture",
                            "--recording-guide-page", String(describing: page),
                            "--recording-guide-canvas", canvasName,
                            "--recording-guide-orientation", orientationName
                        ])
                    )

                    XCTAssertEqual(configuration.page, page)
                    XCTAssertEqual(configuration.canvas, canvas)
                    XCTAssertEqual(configuration.orientation, orientation)
                    XCTAssertEqual(
                        configuration.screenshotName,
                        "guide-\(page)-\(fileOrientation)-\(canvasName).png"
                    )
                    XCTAssertTrue(
                        configuration.matches(
                            currentOrientation: orientation,
                            canvas: canvas
                        )
                    )
                    XCTAssertFalse(
                        configuration.matches(
                            currentOrientation: orientation == .landscapeLeft
                                ? .landscapeRight
                                : .landscapeLeft,
                            canvas: canvas
                        )
                    )
                    XCTAssertFalse(
                        configuration.matches(
                            currentOrientation: orientation,
                            canvas: CGSize(width: canvas.width - 1, height: canvas.height)
                        )
                    )
                    XCTAssertTrue(configuration.isReady(
                        route: .guide(page),
                        isContentVisible: true,
                        hasTransition: false
                    ))
                    XCTAssertFalse(configuration.isReady(
                        route: nil,
                        isContentVisible: true,
                        hasTransition: false
                    ))
                    XCTAssertFalse(configuration.isReady(
                        route: .guide(page),
                        isContentVisible: false,
                        hasTransition: false
                    ))
                    XCTAssertFalse(configuration.isReady(
                        route: .guide(page),
                        isContentVisible: true,
                        hasTransition: true
                    ))
                }
            }
        }

        XCTAssertNil(RecordingGuideDebugFixtureConfiguration(arguments: [
            "Mavio",
            "--recording-guide-fixture",
            "--recording-guide-page", "height",
            "--recording-guide-canvas", "812x375"
        ]))
    }
    #endif

    private func regularViewport(
        orientation: RecordingLandscapeOrientation = .landscapeRight
    ) -> RecordingGuideViewport {
        RecordingGuideViewport(
            size: RecordingGuideLayout.referenceCanvas,
            safeArea: RecordingGuideSafeArea(top: 0, leading: 44, bottom: 21, trailing: 44),
            displayScale: 3,
            landscapeOrientation: orientation
        )
    }

    private func compactViewport() -> RecordingGuideViewport {
        RecordingGuideViewport(
            size: RecordingGuideLayout.compactCanvas,
            safeArea: .zero,
            displayScale: 2
        )
    }

    private func assertPixelAligned(
        _ value: CGFloat,
        scale: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(value * scale, (value * scale).rounded(), accuracy: 0.000_001, file: file, line: line)
    }

    @MainActor
    private func assertControlVisible(
        _ frame: CGRect,
        in image: UIImage,
        name: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let coverage = brightPixelCoverage(in: frame, image: image) else {
            XCTFail("Invalid \(name) control sample", file: file, line: line)
            return
        }
        let minimumCoverage = name == "skip" ? 0.005 : 0.2
        XCTAssertGreaterThan(
            coverage,
            minimumCoverage,
            "Missing \(name) control",
            file: file,
            line: line
        )
    }

    @MainActor
    private func brightPixelCoverage(in frame: CGRect, image: UIImage) -> CGFloat? {
        guard let pixels = rgbaPixels(in: frame, image: image) else { return nil }

        let brightPixelCount = stride(from: 0, to: pixels.count, by: 4).reduce(0) { count, index in
            let maximum = max(pixels[index], pixels[index + 1], pixels[index + 2])
            return count + (maximum > 24 ? 1 : 0)
        }
        return CGFloat(brightPixelCount) / CGFloat(pixels.count / 4)
    }

    @MainActor
    private func meanRGBComponentDifference(
        in frame: CGRect,
        lhs: UIImage,
        rhs: UIImage
    ) -> CGFloat? {
        guard
            let lhsPixels = rgbaPixels(in: frame, image: lhs),
            let rhsPixels = rgbaPixels(in: frame, image: rhs),
            lhsPixels.count == rhsPixels.count,
            !lhsPixels.isEmpty
        else {
            return nil
        }

        var total = 0
        for index in stride(from: 0, to: lhsPixels.count, by: 4) {
            total += abs(Int(lhsPixels[index]) - Int(rhsPixels[index]))
            total += abs(Int(lhsPixels[index + 1]) - Int(rhsPixels[index + 1]))
            total += abs(Int(lhsPixels[index + 2]) - Int(rhsPixels[index + 2]))
        }
        return CGFloat(total) / CGFloat(lhsPixels.count / 4 * 3)
    }

    @MainActor
    private func rgbaPixels(in frame: CGRect, image: UIImage) -> [UInt8]? {
        guard
            !frame.isNull,
            !frame.isEmpty,
            frame.minX >= 0,
            frame.minY >= 0,
            frame.maxX <= image.size.width,
            frame.maxY <= image.size.height,
            let cgImage = image.cgImage,
            image.size.width > 0,
            image.size.height > 0,
            let cropped = cgImage.cropping(to: CGRect(
                x: frame.minX * CGFloat(cgImage.width) / image.size.width,
                y: frame.minY * CGFloat(cgImage.height) / image.size.height,
                width: frame.width * CGFloat(cgImage.width) / image.size.width,
                height: frame.height * CGFloat(cgImage.height) / image.size.height
            ))
        else {
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: cropped.width * cropped.height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: &pixels,
            width: cropped.width,
            height: cropped.height,
            bitsPerComponent: 8,
            bytesPerRow: cropped.width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))
        return pixels
    }

    @MainActor
    private func snapshotHostedFlowTransition(
        _ flow: RecordingFlow,
        progress: Double
    ) -> (image: UIImage, viewport: RecordingGuideViewport) {
        let hosted = host(
            RecordingFlowView(
                flow: flow,
                guideTransitionProgressOverride: progress,
                onAction: { _ in }
            ),
            size: RecordingGuideLayout.referenceCanvas,
            additionalSafeAreaInsets: UIEdgeInsets(top: 0, left: 44, bottom: 21, right: 44)
        )
        defer { hosted.window.isHidden = true }
        let insets = hosted.controller.view.safeAreaInsets
        let viewport = RecordingGuideViewport(
            size: hosted.controller.view.bounds.size,
            safeArea: RecordingGuideSafeArea(
                top: insets.top,
                leading: insets.left,
                bottom: insets.bottom,
                trailing: insets.right
            ),
            displayScale: hosted.window.screen.scale,
            landscapeOrientation: flow.lockedLandscape
        )
        return (
            snapshot(host: hosted, size: viewport.size, scale: viewport.displayScale),
            viewport
        )
    }

    @MainActor
    private func makeHostedFlow(
        orientation: RecordingGuideFixtureOrientation? = nil
    ) -> RecordingFlow {
        let orientation = orientation ?? RecordingGuideFixtureOrientation()
        return RecordingFlow(
            userIDProvider: { "fixture-user" },
            gateFactory: { _ in RecordingGuideFixtureGate() },
            guideMarker: RecordingGuideFixtureMarker(),
            orientationController: orientation,
            sleeper: RecordingGuideFixtureSleeper()
        )
    }

    @MainActor
    private func waitForRenderedTransition(_ flow: RecordingFlow) async {
        let deadline = ContinuousClock.now + .seconds(1)
        while flow.guideTransition != nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    private func addTransitionFixture(
        flow: RecordingFlow,
        viewport: RecordingGuideViewport,
        name: String
    ) {
        let view = RecordingFlowView(
            flow: flow,
            guideTransitionProgressOverride: 0.5,
            onAction: { _ in }
        )
        .environment(\.displayScale, viewport.displayScale)
        let hosted = host(view, size: viewport.size)
        let image = snapshot(host: hosted, size: viewport.size, scale: viewport.displayScale)

        XCTAssertNotNil(flow.guideTransition)
        XCTAssertEqual(image.size, viewport.size)
        assertGuideBackgroundReachesPhysicalVerticalEdges(image)
        addFixtureAttachment(image: image, name: name)
        hosted.window.isHidden = true
    }

    @MainActor
    private func assertGuideBackgroundReachesPhysicalVerticalEdges(
        _ image: UIImage,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let cgImage = image.cgImage else {
            XCTFail("Transition fixture has no CGImage", file: file, line: line)
            return
        }
        let x = cgImage.width / 2
        for y in [0, cgImage.height - 1] {
            guard let components = rgbaPixel(in: cgImage, x: x, y: y) else {
                XCTFail("Could not sample transition edge pixel", file: file, line: line)
                continue
            }
            XCTAssertEqual(components[0], 12, accuracy: 1, file: file, line: line)
            XCTAssertEqual(components[1], 12, accuracy: 1, file: file, line: line)
            XCTAssertEqual(components[2], 16, accuracy: 1, file: file, line: line)
            XCTAssertEqual(components[3], 255, accuracy: 1, file: file, line: line)
        }
    }

    private func rgbaPixel(in image: CGImage, x: Int, y: Int) -> [UInt8]? {
        guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else {
            return nil
        }
        var components = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &components,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return components
    }

    @MainActor
    private func host<Content: View>(
        _ content: Content,
        size: CGSize,
        additionalSafeAreaInsets: UIEdgeInsets = .zero
    ) -> (controller: UIHostingController<Content>, window: UIWindow) {
        let controller = UIHostingController(rootView: content)
        controller.overrideUserInterfaceStyle = .dark
        controller.additionalSafeAreaInsets = additionalSafeAreaInsets
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.frame = window.bounds
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        return (controller, window)
    }

    @MainActor
    private func snapshot<Content: View>(
        host: (controller: UIHostingController<Content>, window: UIWindow),
        size: CGSize,
        scale: CGFloat
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.controller.view.drawHierarchy(in: host.controller.view.bounds, afterScreenUpdates: true)
        }
    }

    @MainActor
    private func addFixtureAttachment(image: UIImage, name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private struct RecordingGuideFixtureGate: RecordingEntryGating {
    func begin() async -> RecordingEntryDecision? { .showGuide }
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {}
    func resumeAfterSettings() async -> RecordingEntryDecision? { .showGuide }
}

private actor RecordingGuideFixtureMarker: RecordingGuideMarking {
    func markSeen(userID: String) async {}
}

@MainActor
private final class RecordingGuideFixtureOrientation: RecordingOrientationControlling {
    var lockedLandscape: RecordingLandscapeOrientation?

    init(lockedLandscape: RecordingLandscapeOrientation? = .landscapeRight) {
        self.lockedLandscape = lockedLandscape
    }

    func prepareForPortraitEntry() async throws {}
    func enterLandscape() async throws {}
    func leaveForPortrait() async {}
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {}
}

private struct RecordingGuideFixtureSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws {}
}
