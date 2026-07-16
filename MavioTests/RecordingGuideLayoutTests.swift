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
        XCTAssertEqual(RecordingGuideLayout.navigationCenterSafeEdge, 32)
        XCTAssertEqual(RecordingGuideLayout.finalActionDiameter, 80)
        XCTAssertEqual(RecordingGuideLayout.finalActionIconSize, 40)
        XCTAssertTrue(RecordingGuideLayout.controlsEnabled(isTransitioning: false))
        XCTAssertFalse(RecordingGuideLayout.controlsEnabled(isTransitioning: true))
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

        XCTAssertEqual(RecordingGuidePage.tripod.controls.primaryAssetName, MavioUI.Assets.recordingTripodNext)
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
        XCTAssertEqual(caption, CGRect(x: 256, y: 308.5, width: 300, height: 15))
        XCTAssertEqual(caption.minY - image.maxY, 24)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionFontSize, 12)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionLineHeight, 15)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionFontWeight, .regular)
        XCTAssertEqual(RecordingGuideLayout.tripodCaptionOpacity, 0.8)
    }

    func testRegularGuidelineGeometryOrderTypographyAndColors() {
        let viewport = regularViewport()
        let frames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
        let labels = RecordingGuideLayout.guidelineLabelFrames(in: viewport)

        XCTAssertEqual(frames.count, 4)
        XCTAssertEqual(frames[0], CGRect(x: 111.5, y: 132.5, width: 142, height: 110))
        XCTAssertEqual(frames[1].minX - frames[0].maxX, 7)
        XCTAssertEqual(frames[2].minX - frames[1].maxX, 7)
        XCTAssertEqual(frames[3].minX - frames[2].maxX, 7)
        XCTAssertEqual(frames[3].maxX, 700.5)
        XCTAssertEqual(labels.map(\.midX), frames.map(\.midX))
        XCTAssertTrue(zip(labels, frames).allSatisfy { label, image in
            label.minY - image.minY == 12 && label.height == 16
        })
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelFontSize, 12)
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelLineHeight, 16)
        XCTAssertEqual(RecordingGuideLayout.guidelineLabelFontWeight, .medium)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionFontSize, 12)
        XCTAssertEqual(RecordingGuideLayout.guidelineDescriptionLineHeight, 15)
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
        XCTAssertEqual(heightDescription, CGRect(x: 217.5, y: 265.5, width: 377, height: 30))
        XCTAssertEqual(heightDescription.minY - frames[0].maxY, 23)
        let zoomDescription = RecordingGuideLayout.guidelineDescriptionFrame(for: .zoom, in: viewport)
        XCTAssertEqual(zoomDescription, CGRect(x: 217, y: 265.5, width: 378, height: 30))
    }

    func testCompactGuidelineEquationPreservesEdgesGapsAspectAndLabelAxes() {
        let viewport = compactViewport()
        let frames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
        let labels = RecordingGuideLayout.guidelineLabelFrames(in: viewport)
        let leftNavigation = RecordingGuideLayout.backControlFrame(in: viewport)
        let rightNavigation = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)

        XCTAssertEqual(RecordingGuideLayout.compactOuterImageGap, 23)
        XCTAssertEqual(frames.map(\.width), [120, 120, 120, 120])
        XCTAssertEqual(frames[0].minX - leftNavigation.maxX, 23)
        XCTAssertEqual(rightNavigation.minX - frames[3].maxX, 23)
        XCTAssertEqual(frames[1].minX - frames[0].maxX, 7)
        XCTAssertEqual(frames[2].minX - frames[1].maxX, 7)
        XCTAssertEqual(frames[3].minX - frames[2].maxX, 7)
        XCTAssertEqual(frames[0].height / frames[0].width, 110.0 / 142.0, accuracy: 0.000_001)
        XCTAssertLessThanOrEqual(frames[0].width, 142)
        XCTAssertLessThanOrEqual(frames[0].height, 110)
        XCTAssertEqual(labels.map(\.midX), frames.map(\.midX))
        XCTAssertTrue(zip(labels, frames).allSatisfy { label, image in
            label.minY - image.minY == 12 && label.height == 16
        })

        for frame in frames {
            assertPixelAligned(frame.minX, scale: viewport.displayScale)
            assertPixelAligned(frame.midX, scale: viewport.displayScale)
            assertPixelAligned(frame.maxX, scale: viewport.displayScale)
        }

        XCTAssertEqual(
            RecordingGuideLayout.guidelineImageSize(contentWidth: 900, displayScale: 3),
            CGSize(width: 142, height: 110)
        )
    }

    func testControlFramesUseSafeAreaAndScreenCenterAnchors() {
        let viewport = regularViewport()

        XCTAssertEqual(
            RecordingGuideLayout.closeControlFrame(in: viewport),
            CGRect(x: 68, y: 56, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.titleFrame(in: viewport),
            CGRect(x: 0, y: 38, width: 812, height: 19)
        )
        XCTAssertEqual(
            RecordingGuideLayout.skipHitFrame(in: viewport),
            CGRect(x: 692, y: 56.5, width: 44, height: 44)
        )
        XCTAssertEqual(
            RecordingGuideLayout.backControlFrame(in: viewport),
            CGRect(x: 48, y: 159.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport),
            CGRect(x: 708, y: 159.5, width: 56, height: 56)
        )
        XCTAssertEqual(
            RecordingGuideLayout.primaryControlFrame(for: .reminders, in: viewport),
            CGRect(x: 696, y: 147.5, width: 80, height: 80)
        )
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
        XCTAssertTrue(texts.allSatisfy { $0.width == 248 && $0.height == 30 })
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
            (RecordingGuideCopy.heightDescription, 377, .center),
            (RecordingGuideCopy.zoomDescription, 378, .center)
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
            XCTAssertEqual(label.renderedLines.count, 2)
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

                XCTAssertEqual(font.pointSize, 12)
                XCTAssertEqual(paragraph.minimumLineHeight, 15)
                XCTAssertEqual(paragraph.maximumLineHeight, 15)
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
        let forward = try XCTUnwrap(flow.guideTransition)
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.height))
        XCTAssertFalse(flow.isTransitioning)
        XCTAssertNil(flow.guideTransition)
        addTransitionFixture(
            transition: forward,
            viewport: viewport,
            name: "transition-forward-midpoint-812x375"
        )

        await flow.advanceGuide()
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.zoom))
        await flow.backGuide()
        XCTAssertEqual(flow.guideTransition?.direction, .backward)
        let backward = try XCTUnwrap(flow.guideTransition)
        await waitForRenderedTransition(flow)
        XCTAssertEqual(flow.route, .guide(.height))
        XCTAssertFalse(flow.isTransitioning)
        XCTAssertNil(flow.guideTransition)
        addTransitionFixture(
            transition: backward,
            viewport: viewport,
            name: "transition-backward-midpoint-812x375"
        )
    }

    @MainActor
    func testStructuralFixturesForEveryPageSizeAndLandscapeDirection() {
        for fixture in RecordingGuideFixture.all {
            let view = RecordingGuideView(
                page: fixture.page,
                isTransitioning: false,
                onAction: { _ in }
            )
            .environment(\.recordingGuideViewportOverride, fixture.viewport)
            .environment(\.displayScale, fixture.viewport.displayScale)
            let hosted = host(view, size: fixture.viewport.size)
            let image = snapshot(
                host: hosted,
                size: fixture.viewport.size,
                scale: fixture.viewport.displayScale
            )

            XCTAssertEqual(image.size, fixture.viewport.size)
            XCTAssertEqual(
                image.cgImage?.width,
                Int(fixture.viewport.size.width * fixture.viewport.displayScale)
            )
            XCTAssertEqual(
                image.cgImage?.height,
                Int(fixture.viewport.size.height * fixture.viewport.displayScale)
            )
            assertControlVisible(
                RecordingGuideLayout.closeControlFrame(in: fixture.viewport),
                in: image,
                name: "close"
            )
            if fixture.page.controls.showsSkip {
                assertControlVisible(
                    RecordingGuideLayout.skipHitFrame(in: fixture.viewport),
                    in: image,
                    name: "skip"
                )
            }
            if fixture.page.controls.showsBack {
                assertControlVisible(
                    RecordingGuideLayout.backControlFrame(in: fixture.viewport),
                    in: image,
                    name: "back"
                )
            }
            assertControlVisible(
                RecordingGuideLayout.primaryControlFrame(for: fixture.page, in: fixture.viewport),
                in: image,
                name: "primary"
            )
            addFixtureAttachment(image: image, name: fixture.name)
            hosted.window.isHidden = true
        }
    }

    @MainActor
    func testHostedFlowUsesNativeLandscapeSafeAreaForControls() async {
        let flow = makeHostedFlow()
        await flow.start(source: .profile)
        let hosted = host(
            RecordingFlowView(flow: flow, onAction: { _ in }),
            size: RecordingGuideLayout.referenceCanvas,
            additionalSafeAreaInsets: UIEdgeInsets(top: 0, left: 44, bottom: 21, right: 44)
        )
        defer { hosted.window.isHidden = true }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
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
        let expectedCoverage = brightPixelCoverage(
            in: RecordingGuideLayout.closeControlFrame(in: viewport),
            image: image
        )
        let zeroSafeAreaCoverage = brightPixelCoverage(
            in: RecordingGuideLayout.closeControlFrame(
                in: RecordingGuideViewport(
                    size: viewport.size,
                    safeArea: .zero,
                    displayScale: viewport.displayScale
                )
            ),
            image: image
        )
        XCTAssertGreaterThan(
            expectedCoverage,
            0.2,
            "root=\(hosted.controller.view.safeAreaInsets), expected=\(expectedCoverage), zero=\(zeroSafeAreaCoverage)"
        )
        XCTAssertLessThan(
            zeroSafeAreaCoverage,
            0.1
        )
    }

    private func regularViewport() -> RecordingGuideViewport {
        RecordingGuideViewport(
            size: RecordingGuideLayout.referenceCanvas,
            safeArea: RecordingGuideSafeArea(top: 0, leading: 44, bottom: 21, trailing: 44),
            displayScale: 3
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
        let coverage = brightPixelCoverage(in: frame, image: image)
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
    private func brightPixelCoverage(in frame: CGRect, image: UIImage) -> CGFloat {
        let pointSize = image.size
        guard
            let cgImage = image.cgImage,
            let cropped = cgImage.cropping(to: CGRect(
                x: frame.minX * CGFloat(cgImage.width) / pointSize.width,
                y: frame.minY * CGFloat(cgImage.height) / pointSize.height,
                width: frame.width * CGFloat(cgImage.width) / pointSize.width,
                height: frame.height * CGFloat(cgImage.height) / pointSize.height
            ))
        else {
            return 0
        }

        let width = cropped.width
        let height = cropped.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return 0
        }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))

        let brightPixelCount = stride(from: 0, to: pixels.count, by: 4).reduce(0) { count, index in
            let maximum = max(pixels[index], pixels[index + 1], pixels[index + 2])
            return count + (maximum > 24 ? 1 : 0)
        }
        return CGFloat(brightPixelCount) / CGFloat(width * height)
    }

    @MainActor
    private func makeHostedFlow() -> RecordingFlow {
        RecordingFlow(
            userIDProvider: { "fixture-user" },
            gateFactory: { _ in RecordingGuideFixtureGate() },
            guideMarker: RecordingGuideFixtureMarker(),
            orientationController: RecordingGuideFixtureOrientation(),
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
        transition: RecordingGuideTransition,
        viewport: RecordingGuideViewport,
        name: String
    ) {
        var completionCalled = false
        let view = RecordingDirectionalGuideTransition(
            transition: transition,
            progressOverride: 0.5,
            onCompletion: { completionCalled = true }
        ) { page in
            RecordingGuideView(page: page, isTransitioning: true, onAction: { _ in })
        }
        .environment(\.recordingGuideViewportOverride, viewport)
        .environment(\.displayScale, viewport.displayScale)
        let hosted = host(view, size: viewport.size)
        let image = snapshot(host: hosted, size: viewport.size, scale: viewport.displayScale)

        XCTAssertFalse(completionCalled)
        addFixtureAttachment(image: image, name: name)
        hosted.window.isHidden = true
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

private struct RecordingGuideFixture {
    let page: RecordingGuidePage
    let orientationName: String
    let viewport: RecordingGuideViewport

    var name: String {
        "guide-\(page)-\(orientationName)-\(Int(viewport.size.width))x\(Int(viewport.size.height))"
    }

    static let all: [RecordingGuideFixture] = {
        let regular = RecordingGuideViewport(
            size: RecordingGuideLayout.referenceCanvas,
            safeArea: RecordingGuideSafeArea(top: 0, leading: 44, bottom: 21, trailing: 44),
            displayScale: 3
        )
        let compact = RecordingGuideViewport(
            size: RecordingGuideLayout.compactCanvas,
            safeArea: .zero,
            displayScale: 2
        )
        return [regular, compact].flatMap { viewport in
            ["landscape-left", "landscape-right"].flatMap { orientation in
                RecordingGuidePage.allCases.map { page in
                    RecordingGuideFixture(page: page, orientationName: orientation, viewport: viewport)
                }
            }
        }
    }()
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
    func prepareForPortraitEntry() async throws {}
    func enterLandscape() async throws {}
    func leaveForPortrait() async {}
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {}
}

private struct RecordingGuideFixtureSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws {}
}
