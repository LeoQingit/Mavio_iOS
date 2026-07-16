import AVFoundation
import CoreGraphics
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class CameraLayoutTests: XCTestCase {
    func testPreviewAndGuidanceContractUsesExactMetricsColorsAndCopy() {
        XCTAssertEqual(CameraLayout.previewContentMode, .aspectFill)
        XCTAssertEqual(CameraLayout.backgroundHex, 0x0C0C10)
        XCTAssertEqual(CameraLayout.entryMaskHex, 0x000000)
        XCTAssertEqual(CameraLayout.entryMaskOpacity, 0.8)
        XCTAssertEqual(CameraLayout.alignmentSize, CGSize(width: 430, height: 16))
        XCTAssertEqual(CameraLayout.alignmentHex, 0x93E003)
        XCTAssertEqual(CameraLayout.alignmentStrokeWidth, 1)
        XCTAssertEqual(CameraLayout.alignmentFillOpacity, 0.1)
        XCTAssertEqual(CameraLayout.alignmentCornerRadius, 8)
        XCTAssertEqual(CameraLayout.captionTopSpacing, 34)
        XCTAssertEqual(
            CameraLayout.caption,
            "Align the near service line to sit just inside the box"
        )
        XCTAssertEqual(CameraLayout.captionFontSize, 14)
        XCTAssertEqual(CameraLayout.captionLineHeight, 17)
        XCTAssertEqual(CameraLayout.captionFontWeight, .semibold)
        XCTAssertEqual(CameraLayout.captionMaximumLines, 1)
        XCTAssertTrue(CameraLayout.usesFixedTypography)
    }

    func testControlsUseExactSizesInsetsAndColors() {
        XCTAssertEqual(CameraLayout.closeControlSize, 44)
        XCTAssertEqual(CameraLayout.closeIconSize, 18)
        XCTAssertEqual(CameraLayout.closeSafeLeading, 24)
        XCTAssertEqual(CameraLayout.closeSafeTop, 56)
        XCTAssertEqual(CameraLayout.closeBackgroundHex, 0xD9D9D9)
        XCTAssertEqual(CameraLayout.closeBackgroundOpacity, 0.1)
        XCTAssertEqual(CameraLayout.recordControlSize, 68)
        XCTAssertEqual(CameraLayout.recordSafeTrailing, 24)
        XCTAssertEqual(CameraLayout.recordOuterStrokeWidth, 2)
        XCTAssertEqual(CameraLayout.recordOuterHex, 0xFFFFFF)
        XCTAssertEqual(CameraLayout.recordIdleDiameter, 40)
        XCTAssertEqual(CameraLayout.recordActiveSize, 24)
        XCTAssertEqual(CameraLayout.recordActiveCornerRadius, 4)
        XCTAssertEqual(CameraLayout.recordActiveHex, 0xFF3B30)
        XCTAssertEqual(CameraLayout.spinnerSize, 32)
    }

    func testCenteredGuidanceAndSafeEdgeControlsInLandscapeRight() {
        let viewport = CameraViewport(
            size: CGSize(width: 812, height: 375),
            safeArea: CameraSafeArea(top: 0, leading: 0, bottom: 21, trailing: 44)
        )

        XCTAssertEqual(
            CameraLayout.alignmentFrame(in: viewport),
            CGRect(x: 191, y: 179.5, width: 430, height: 16)
        )
        XCTAssertEqual(
            CameraLayout.captionFrame(in: viewport),
            CGRect(x: 0, y: 229.5, width: 812, height: 17)
        )
        XCTAssertEqual(
            CameraLayout.closeControlFrame(in: viewport),
            CGRect(x: 24, y: 56, width: 44, height: 44)
        )
        XCTAssertEqual(
            CameraLayout.recordControlFrame(in: viewport),
            CGRect(x: 676, y: 153.5, width: 68, height: 68)
        )
    }

    func testSafeEdgeControlsMirrorAcrossLandscapeOrientationsWithoutMovingGuidance() {
        let right = CameraViewport(
            size: CGSize(width: 812, height: 375),
            safeArea: CameraSafeArea(top: 0, leading: 0, bottom: 21, trailing: 44)
        )
        let left = CameraViewport(
            size: CGSize(width: 812, height: 375),
            safeArea: CameraSafeArea(top: 0, leading: 44, bottom: 21, trailing: 0)
        )

        XCTAssertEqual(CameraLayout.alignmentFrame(in: left), CameraLayout.alignmentFrame(in: right))
        XCTAssertEqual(CameraLayout.captionFrame(in: left), CameraLayout.captionFrame(in: right))
        XCTAssertEqual(CameraLayout.closeControlFrame(in: left).minX, 68)
        XCTAssertEqual(CameraLayout.recordControlFrame(in: left).minX, 720)
        XCTAssertEqual(CameraLayout.closeControlFrame(in: right).minX, 24)
        XCTAssertEqual(CameraLayout.recordControlFrame(in: right).minX, 676)
    }

    func testMotionAndUnsupportedCameraHUDContractIsExact() {
        XCTAssertEqual(CameraLayout.contentTransitionDuration, 0.2)
        XCTAssertEqual(CameraLayout.guidanceFadeDuration, 0.2)
        XCTAssertEqual(CameraLayout.recordMorphDuration, 0.2)
        XCTAssertEqual(CameraLayout.exitDuration, 0.2)
        XCTAssertEqual(CameraLayout.motionCurve, .easeInOut)
        XCTAssertTrue(CameraLayout.recordMorphUsesCrossfade)
        XCTAssertTrue(CameraLayout.recordMorphUsesScale)
        XCTAssertEqual(CameraLayout.guidanceMovement, .zero)
        XCTAssertFalse(CameraLayout.showsCountdown)
        XCTAssertFalse(CameraLayout.playsStartSound)
        XCTAssertFalse(CameraLayout.usesFlash)
        XCTAssertFalse(CameraLayout.showsDuration)
        XCTAssertFalse(CameraLayout.showsFrameRate)
        XCTAssertFalse(CameraLayout.showsZoomHUD)
        XCTAssertFalse(CameraLayout.allowsTapFocus)
        XCTAssertFalse(CameraLayout.allowsVolumeButtonRecording)
    }

    @MainActor
    func testHostedPreviewRendersNonblankInBothLockedLandscapeOrientations() async throws {
        for orientation in [
            RecordingLandscapeOrientation.landscapeLeft,
            .landscapeRight,
        ] {
            let capture = CameraLayoutCaptureFake()
            let identity = UserSessionIdentity(userID: "render-user", generation: 1)
            let reservation = AnalysisCameraReservation(token: UUID(), identity: identity)
            let model = CameraViewModel(
                capture: capture,
                configuration: makeCameraLayoutConfiguration(),
                orientation: orientation,
                identity: identity,
                storage: CameraLayoutStorageFake(),
                analysis: CameraAnalysisOperations(
                    beginReservation: { reservation },
                    cancelReservation: { _ in },
                    createDraft: { _, _ in throw CameraLayoutRenderError.unused },
                    removeDraft: { _, _ in }
                ),
                releaseIdleTimer: {}
            )
            let host = UIHostingController(rootView: CameraView(model: model))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 812, height: 375))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds

            for _ in 0..<500 where model.state != .preview {
                window.layoutIfNeeded()
                host.view.layoutIfNeeded()
                await Task.yield()
            }
            XCTAssertEqual(model.state, .preview, "\(orientation)")
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()

            let renderer = UIGraphicsImageRenderer(size: window.bounds.size)
            let image = renderer.image { context in
                window.layer.render(in: context.cgContext)
            }
            XCTAssertEqual(image.size, CGSize(width: 812, height: 375))
            XCTAssertGreaterThan(try uniqueRGBCount(in: image), 4, "\(orientation)")
            window.isHidden = true
        }
    }

    private func uniqueRGBCount(in image: UIImage) throws -> Int {
        let width = Int(image.size.width)
        let height = Int(image.size.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = image.cgImage else {
            throw CameraLayoutRenderError.missingContext
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var colors: Set<UInt32> = []
        for index in stride(from: 0, to: pixels.count, by: 4 * 16) {
            colors.insert(
                (UInt32(pixels[index]) << 16)
                    | (UInt32(pixels[index + 1]) << 8)
                    | UInt32(pixels[index + 2])
            )
        }
        return colors.count
    }
}

private enum CameraLayoutRenderError: Error {
    case missingContext
    case unused
}

@MainActor
private final class CameraLayoutCaptureFake: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?
    var recordingStartedHandler: (() -> Void)?
    let previewSession: AVCaptureSession? = nil
    private(set) var isReady = false
    let isRecording = false
    let currentZoom: CGFloat = 1

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        isReady = true
    }

    func startRecording(draft: RecordingDraft) throws {}
    func stop(boundary: CMTime) -> RecordingFinalizationHandle? { nil }
    func discard() {}
    func beginZoomGesture() {}
    func updateZoomGesture(scale: CGFloat) throws {}
    func endZoomGesture() {}
    func cleanup() async {}
}

private struct CameraLayoutStorageFake: RecordingCapacityReading {
    func availableCapacityForImportantUsage() async throws -> Int64? { Int64.max }
}

private func makeCameraLayoutConfiguration() -> RecordingConfiguration {
    RecordingConfiguration(
        videoMode: .hevc1080p30VBR,
        captureFormat: RecordingCaptureFormatCriteria(
            width: 1_920,
            height: 1_080,
            mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            automaticallyAdjustsVideoHDREnabled: false,
            videoHDREnabled: false,
            automaticallyConfiguresCaptureDeviceForWideColor: false,
            activeColorSpace: .sRGB,
            frameRate: 30
        )
    )
}
