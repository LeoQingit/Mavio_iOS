import AVFoundation
import CoreGraphics
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class CameraLayoutTests: XCTestCase {
    func testRenderModelIsTheViewSourceOfTruthForExactLandscapeFramesContentAndColors() {
        let visualState = CameraVisualState(
            previewOpacity: 1,
            guidanceOpacity: 1,
            showsInitializationSpinner: false,
            showsClose: true,
            recordControl: .idle
        )
        let cases: [(RecordingLandscapeOrientation, CameraViewport, CGRect, CGRect)] = [
            (
                .landscapeRight,
                CameraViewport(
                    size: CGSize(width: 812, height: 375),
                    safeArea: CameraSafeArea(top: 0, leading: 0, bottom: 21, trailing: 44)
                ),
                CGRect(x: 24, y: 56, width: 44, height: 44),
                CGRect(x: 676, y: 153.5, width: 68, height: 68)
            ),
            (
                .landscapeLeft,
                CameraViewport(
                    size: CGSize(width: 812, height: 375),
                    safeArea: CameraSafeArea(top: 0, leading: 44, bottom: 21, trailing: 0)
                ),
                CGRect(x: 68, y: 56, width: 44, height: 44),
                CGRect(x: 720, y: 153.5, width: 68, height: 68)
            ),
        ]

        for (orientation, viewport, closeFrame, recordFrame) in cases {
            let render = CameraLayout.renderModel(in: viewport, visualState: visualState)

            XCTAssertEqual(render.viewportFrame, CGRect(origin: .zero, size: viewport.size), "\(orientation)")
            XCTAssertEqual(render.previewFrame, render.viewportFrame, "\(orientation)")
            XCTAssertEqual(render.alignmentFrame, CGRect(x: 191, y: 179.5, width: 430, height: 16))
            XCTAssertEqual(render.captionFrame, CGRect(x: 0, y: 229.5, width: 812, height: 17))
            XCTAssertEqual(render.closeFrame, closeFrame, "\(orientation)")
            XCTAssertEqual(render.recordFrame, recordFrame, "\(orientation)")
            XCTAssertEqual(render.caption, "Align the near service line to sit just inside the box")
            XCTAssertEqual(render.backgroundHex, 0x0C0C10)
            XCTAssertEqual(render.entryMaskHex, 0x000000)
            XCTAssertEqual(render.entryMaskOpacity, 0.8)
            XCTAssertEqual(render.alignmentHex, 0x93E003)
            XCTAssertEqual(render.alignmentStrokeWidth, 1)
            XCTAssertEqual(render.alignmentFillOpacity, 0.1)
            XCTAssertEqual(render.alignmentCornerRadius, 8)
            XCTAssertEqual(render.captionFontSize, 14)
            XCTAssertEqual(render.captionLineHeight, 17)
            XCTAssertEqual(render.closeControlSize, 44)
            XCTAssertEqual(render.closeIconSize, 18)
            XCTAssertEqual(render.closeBackgroundHex, 0xD9D9D9)
            XCTAssertEqual(render.closeBackgroundOpacity, 0.1)
            XCTAssertEqual(render.recordControlSize, 68)
            XCTAssertEqual(render.recordOuterStrokeWidth, 2)
            XCTAssertEqual(render.recordIdleDiameter, 40)
            XCTAssertEqual(render.recordActiveSize, 24)
            XCTAssertEqual(render.recordActiveCornerRadius, 4)
            XCTAssertEqual(render.recordActiveHex, 0xFF3B30)
            XCTAssertEqual(render.spinnerSize, 32)
            XCTAssertEqual(render.transitionDuration, 0.2)
            XCTAssertEqual(render.visualState, visualState)
        }
    }

    func testActualCameraVisualStatesDriveInitPreviewStartRecordingAndExitVisibility() async {
        let fixture = CameraLayoutFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true
        fixture.model.enter()
        await fixture.capture.waitUntilPreparationStarted()

        XCTAssertEqual(fixture.model.visualState.recordControl, .hidden)
        XCTAssertTrue(fixture.model.visualState.showsInitializationSpinner)
        XCTAssertTrue(fixture.model.visualState.showsClose)
        XCTAssertEqual(fixture.model.visualState.previewOpacity, 0)

        fixture.capture.finishPreparation()
        fixture.analysis.finishReservation()
        await fixture.waitForState(.preview)
        XCTAssertEqual(fixture.model.visualState.recordControl, .idle)
        XCTAssertEqual(fixture.model.visualState.guidanceOpacity, 1)
        XCTAssertEqual(fixture.model.visualState.previewOpacity, 1)

        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        XCTAssertEqual(fixture.model.visualState.recordControl, .active)
        XCTAssertEqual(fixture.model.visualState.guidanceOpacity, 0)

        fixture.capture.emit(.recordingStarted(time(10.25)))
        await fixture.waitForState(.recording)
        XCTAssertEqual(fixture.model.visualState.recordControl, .active)

        fixture.clock.hostTime = time(12)
        fixture.model.recordButtonTapped()
        XCTAssertEqual(fixture.model.visualState.recordControl, .stoppingSpinner)
        XCTAssertEqual(fixture.model.visualState.previewOpacity, 0)
        XCTAssertFalse(fixture.model.visualState.showsClose)
    }

    func testHostedCameraUsesAspectFillAndTargetedPixelsInBothNotchDirections() async throws {
        for orientation in [
            RecordingLandscapeOrientation.landscapeLeft,
            .landscapeRight,
        ] {
            let fixture = CameraLayoutFixture(orientation: orientation)
            await fixture.enterPreview()
            let previewHosted = hostCamera(fixture, orientation: orientation)
            await settle(previewHosted)

            let viewport = viewport(for: orientation)
            let previewRender = CameraLayout.renderModel(
                in: viewport,
                visualState: fixture.model.visualState
            )
            let previewView = try XCTUnwrap(
                previewHosted.host.view.recursiveSubviews.compactMap { $0 as? CameraPreviewView }.first
            )
            let previewLayer = try XCTUnwrap(previewView.layer as? AVCaptureVideoPreviewLayer)
            XCTAssertEqual(previewLayer.videoGravity, .resizeAspectFill)
            XCTAssertEqual(
                previewView.convert(previewView.bounds, to: previewHosted.host.view),
                previewRender.previewFrame
            )

            let previewImage = render(previewHosted.window)
            assertPatchContains(
                image: previewImage,
                around: CGPoint(x: previewRender.alignmentFrame.midX, y: previewRender.alignmentFrame.minY),
                color: RGB(147, 224, 3),
                tolerance: 55
            )
            assertPatchContains(
                image: previewImage,
                around: CGPoint(x: previewRender.recordFrame.midX, y: previewRender.recordFrame.midY),
                color: RGB(255, 255, 255),
                tolerance: 20
            )
            assertPatchContains(
                image: previewImage,
                around: CGPoint(x: previewRender.closeFrame.midX, y: previewRender.closeFrame.midY),
                color: RGB(255, 255, 255),
                tolerance: 40
            )
            XCTAssertEqual(previewRender.caption, CameraLayout.caption)

            fixture.model.recordButtonTapped()
            await fixture.waitForCaptureStart()
            XCTAssertEqual(fixture.model.state, .starting)
            let startingHosted = hostCamera(fixture, orientation: orientation)
            await settle(startingHosted)
            let startingRender = CameraLayout.renderModel(
                in: viewport,
                visualState: fixture.model.visualState
            )
            let startingImage = render(startingHosted.window)
            assertPatchContains(
                image: startingImage,
                around: CGPoint(x: startingRender.recordFrame.midX, y: startingRender.recordFrame.midY),
                color: RGB(255, 59, 48),
                tolerance: 20
            )

            fixture.model.close()
            let exitHosted = hostCamera(fixture, orientation: orientation)
            await settle(exitHosted)
            let exitRender = CameraLayout.renderModel(
                in: viewport,
                visualState: fixture.model.visualState
            )
            XCTAssertEqual(exitRender.visualState.recordControl, .hidden)
            XCTAssertEqual(exitRender.visualState.previewOpacity, 0)
            XCTAssertFalse(exitRender.visualState.showsClose)
            assertPixel(
                image: render(exitHosted.window),
                at: CGPoint(x: viewport.size.width / 2, y: viewport.size.height / 2),
                equals: RGB(12, 12, 16),
                tolerance: 3
            )
            previewHosted.window.isHidden = true
            startingHosted.window.isHidden = true
            exitHosted.window.isHidden = true
        }
    }

    func testHostedInitializationRecordingAndUploadExitVisibilityEndpoints() async {
        let initializing = CameraLayoutFixture()
        initializing.capture.suspendPreparation = true
        initializing.analysis.suspendReservation = true
        let initHosted = hostCamera(initializing, orientation: .landscapeRight)
        await initializing.capture.waitUntilPreparationStarted()
        await settle(initHosted)
        let viewport = viewport(for: .landscapeRight)
        let initRender = CameraLayout.renderModel(
            in: viewport,
            visualState: initializing.model.visualState
        )
        XCTAssertTrue(initRender.visualState.showsInitializationSpinner)
        XCTAssertTrue(initRender.visualState.showsClose)
        XCTAssertEqual(initRender.visualState.recordControl, .hidden)
        assertPixel(
            image: render(initHosted.window),
            at: CGPoint(x: initRender.recordFrame.midX, y: initRender.recordFrame.midY),
            equals: RGB(12, 12, 16),
            tolerance: 3
        )
        initializing.model.close()
        initializing.capture.finishPreparation()
        initializing.analysis.finishReservation()
        initHosted.window.isHidden = true

        let recording = CameraLayoutFixture()
        await recording.enterPreview()
        recording.model.recordButtonTapped()
        await recording.waitForCaptureStart()
        recording.capture.emit(.recordingStarted(time(10.25)))
        await recording.waitForState(.recording)
        let recordingHosted = hostCamera(recording, orientation: .landscapeRight)
        await settle(recordingHosted)
        let recordingRender = CameraLayout.renderModel(
            in: viewport,
            visualState: recording.model.visualState
        )
        XCTAssertEqual(recordingRender.visualState.recordControl, .active)
        assertPatchContains(
            image: render(recordingHosted.window),
            around: CGPoint(x: recordingRender.recordFrame.midX, y: recordingRender.recordFrame.midY),
            color: RGB(255, 59, 48),
            tolerance: 20
        )

        recording.clock.hostTime = time(12)
        recording.model.recordButtonTapped()
        let exitHosted = hostCamera(recording, orientation: .landscapeRight)
        await settle(exitHosted)
        let exitRender = CameraLayout.renderModel(
            in: viewport,
            visualState: recording.model.visualState
        )
        XCTAssertEqual(exitRender.visualState.recordControl, .stoppingSpinner)
        XCTAssertEqual(exitRender.visualState.previewOpacity, 0)
        XCTAssertFalse(exitRender.visualState.showsClose)
        assertPatchContains(
            image: render(exitHosted.window),
            around: CGPoint(x: exitRender.recordFrame.midX, y: exitRender.recordFrame.minY),
            color: RGB(255, 255, 255),
            tolerance: 30
        )
        recordingHosted.window.isHidden = true
        exitHosted.window.isHidden = true
    }

    func testCameraViewDisappearCleansInitPreviewStartAndRecordingExactlyOnce() async {
        for phase in CameraLayoutHostedPhase.allCases {
            let fixture = CameraLayoutFixture()
            await fixture.enter(phase)
            let hosted = hostCamera(fixture, orientation: .landscapeRight)
            await settle(hosted)

            hosted.host.rootView = AnyView(Color.clear)
            await settle(hosted)
            fixture.model.hostDidDisappear()

            XCTAssertEqual(fixture.capture.cleanupCount, 1, "\(phase)")
            XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1, "\(phase)")
            if phase == .initializing {
                fixture.capture.finishPreparation()
                fixture.analysis.finishReservation()
            }
            hosted.window.isHidden = true
        }
    }

    func testRecordingFlowHostedCameraDisappearCleansInitialization() async {
        let flow = makeCameraFlow()
        await flow.start(source: .home)
        XCTAssertEqual(flow.route, .camera(.initializing))
        let fixture = CameraLayoutFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true
        let host = UIHostingController(
            rootView: AnyView(
                RecordingFlowView(
                    flow: flow,
                    cameraViewModel: fixture.model,
                    onAction: { _ in }
                )
            )
        )
        let window = UIWindow(frame: CGRect(origin: .zero, size: viewportSize))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        await settle((window, host))
        await fixture.capture.waitUntilPreparationStarted()

        host.rootView = AnyView(Color.clear)
        await settle((window, host))

        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
        fixture.capture.finishPreparation()
        fixture.analysis.finishReservation()
        window.isHidden = true
    }

    func testTerminalRemountDeliversOutputExactlyOnceAcrossCameraViews() async {
        let fixture = CameraLayoutFixture(immediateExit: true)
        await fixture.enterPreview()
        fixture.model.close()
        await fixture.waitForState(.terminal)
        var outputs: [CameraNavigationOutput] = []

        var hosted = hostCamera(fixture, orientation: .landscapeRight) { outputs.append($0) }
        await settle(hosted)
        XCTAssertEqual(outputs.count, 1)
        hosted.window.isHidden = true
        await Task.yield()

        hosted = hostCamera(fixture, orientation: .landscapeRight) { outputs.append($0) }
        await settle(hosted)
        XCTAssertEqual(outputs.count, 1)
        hosted.window.isHidden = true
    }

    private let viewportSize = CGSize(width: 812, height: 375)

    private func viewport(for orientation: RecordingLandscapeOrientation) -> CameraViewport {
        switch orientation {
        case .landscapeLeft:
            CameraViewport(
                size: viewportSize,
                safeArea: CameraSafeArea(top: 0, leading: 44, bottom: 21, trailing: 0)
            )
        case .landscapeRight:
            CameraViewport(
                size: viewportSize,
                safeArea: CameraSafeArea(top: 0, leading: 0, bottom: 21, trailing: 44)
            )
        }
    }

    private func hostCamera(
        _ fixture: CameraLayoutFixture,
        orientation: RecordingLandscapeOrientation,
        onOutput: @escaping (CameraNavigationOutput) -> Void = { _ in }
    ) -> (window: UIWindow, host: UIHostingController<AnyView>) {
        let viewport = viewport(for: orientation)
        let root = AnyView(
            CameraView(model: fixture.model, onOutput: onOutput)
                .transaction { transaction in
                    transaction.disablesAnimations = true
                }
                .environment(
                    \.recordingGuideViewportOverride,
                    RecordingGuideViewport(
                        size: viewport.size,
                        safeArea: RecordingGuideSafeArea(
                            top: viewport.safeArea.top,
                            leading: viewport.safeArea.leading,
                            bottom: viewport.safeArea.bottom,
                            trailing: viewport.safeArea.trailing
                        ),
                        displayScale: 1,
                        landscapeOrientation: orientation
                    )
                )
        )
        let host = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(origin: .zero, size: viewportSize))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        return (window, host)
    }

    private func settle(_ hosted: (window: UIWindow, host: UIHostingController<AnyView>)) async {
        hosted.window.layoutIfNeeded()
        hosted.host.view.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(250))
        hosted.window.layoutIfNeeded()
        hosted.host.view.layoutIfNeeded()
    }

    private func render(_ window: UIWindow) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { context in
            window.layer.render(in: context.cgContext)
        }
    }

    private func assertPatchContains(
        image: UIImage,
        around point: CGPoint,
        color: RGB,
        tolerance: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let colors = (-3...3).flatMap { y in
            (-3...3).compactMap { x in
                image.rgb(at: CGPoint(x: Int(point.x) + x, y: Int(point.y) + y))
            }
        }
        XCTAssertTrue(
            colors.contains { $0.distance(to: color) <= tolerance },
            "Missing \(color) near \(point); sampled \(colors)",
            file: file,
            line: line
        )
    }

    private func assertPixel(
        image: UIImage,
        at point: CGPoint,
        equals expected: RGB,
        tolerance: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let actual = image.rgb(at: point) else {
            XCTFail("Missing pixel at \(point)", file: file, line: line)
            return
        }
        XCTAssertLessThanOrEqual(actual.distance(to: expected), tolerance, file: file, line: line)
    }

    private func makeCameraFlow() -> RecordingFlow {
        RecordingFlow(
            userIDProvider: { "render-user" },
            gateFactory: { _ in CameraLayoutEntryGate() },
            guideMarker: CameraLayoutGuideMarker(),
            orientationController: CameraLayoutOrientationController(),
            sleeper: CameraLayoutFlowSleeper()
        )
    }
}

private enum CameraLayoutHostedPhase: CaseIterable {
    case initializing
    case preview
    case starting
    case recording
}

@MainActor
private final class CameraLayoutFixture {
    let capture = CameraLayoutCaptureFake()
    let analysis = CameraLayoutAnalysisFake()
    let clock = CameraLayoutClockFake()
    let resources = CameraLayoutResourceFake()
    let model: CameraViewModel

    init(
        orientation: RecordingLandscapeOrientation = .landscapeRight,
        immediateExit: Bool = false
    ) {
        model = CameraViewModel(
            capture: capture,
            configuration: makeCameraLayoutConfiguration(),
            orientation: orientation,
            identity: analysis.identity,
            storage: CameraLayoutStorageFake(),
            analysis: analysis.operations,
            timing: immediateExit ? CameraTiming { _ in } : CameraTiming { duration in
                try await Task.sleep(for: duration == .milliseconds(200) ? .seconds(60) : duration)
            },
            clock: clock.dependencies,
            haptics: CameraHaptics(light: {}),
            releaseIdleTimer: { [resources] in resources.releaseIdleTimer() }
        )
    }

    func enterPreview() async {
        model.enter()
        await waitForState(.preview)
    }

    func enter(_ phase: CameraLayoutHostedPhase) async {
        switch phase {
        case .initializing:
            capture.suspendPreparation = true
            analysis.suspendReservation = true
            model.enter()
            await capture.waitUntilPreparationStarted()
        case .preview:
            await enterPreview()
        case .starting:
            await enterPreview()
            model.recordButtonTapped()
            await waitForCaptureStart()
        case .recording:
            await enterPreview()
            model.recordButtonTapped()
            await waitForCaptureStart()
            capture.emit(.recordingStarted(time(10.25)))
            await waitForState(.recording)
        }
    }

    func waitForState(_ state: CameraState) async {
        for _ in 0..<500 where model.state != state { await Task.yield() }
        XCTAssertEqual(model.state, state)
    }

    func waitForCaptureStart() async {
        for _ in 0..<500 where capture.startedDrafts.isEmpty { await Task.yield() }
        XCTAssertEqual(capture.startedDrafts.count, 1)
    }
}

@MainActor
private final class CameraLayoutCaptureFake: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?
    let previewSession: AVCaptureSession? = AVCaptureSession()
    var isReady = false
    var isRecording = false
    var currentZoom: CGFloat = 1
    var suspendPreparation = false
    private(set) var startedDrafts: [RecordingDraft] = []
    private(set) var cleanupCount = 0
    private(set) var discardCount = 0
    private var preparationStarted = false
    private var preparationContinuation: CheckedContinuation<Void, Never>?
    private var finalizer: CameraLayoutFinalizationFake?

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        preparationStarted = true
        if suspendPreparation {
            await withCheckedContinuation { preparationContinuation = $0 }
        }
        try Task.checkCancellation()
        isReady = true
    }

    func startRecording(draft: RecordingDraft) throws -> Bool {
        guard isReady else { return false }
        startedDrafts.append(draft)
        return true
    }

    func stop(boundary: CMTime) -> RecordingFinalizationHandle? {
        let finalizer = CameraLayoutFinalizationFake(boundary: boundary)
        self.finalizer = finalizer
        return finalizer.handle
    }

    func discard() { discardCount += 1 }
    func beginZoomGesture() {}
    func updateZoomGesture(scale: CGFloat) throws {}
    func endZoomGesture() {}
    func cleanup() async { cleanupCount += 1 }
    func emit(_ event: CameraCaptureRuntimeEvent) { runtimeEventHandler?(event) }

    func waitUntilPreparationStarted() async {
        for _ in 0..<500 where !preparationStarted { await Task.yield() }
        XCTAssertTrue(preparationStarted)
    }

    func finishPreparation() {
        suspendPreparation = false
        preparationContinuation?.resume()
        preparationContinuation = nil
    }
}

@MainActor
private final class CameraLayoutAnalysisFake {
    let identity = UserSessionIdentity(userID: "render-user", generation: 1)
    let reservation: AnalysisCameraReservation
    var suspendReservation = false
    private var reservationContinuation: CheckedContinuation<Void, Never>?

    init() {
        reservation = AnalysisCameraReservation(token: UUID(), identity: identity)
    }

    var operations: CameraAnalysisOperations {
        CameraAnalysisOperations(
            beginReservation: { [self] in
                if suspendReservation {
                    await withCheckedContinuation { reservationContinuation = $0 }
                }
                return reservation
            },
            cancelReservation: { _ in },
            createDraft: { startedAt, identity in
                let draft = RecordingDraft(
                    sessionID: UUID(),
                    ownerUserID: identity.userID,
                    userSessionGeneration: identity.generation,
                    startedAt: startedAt
                )
                let directory = URL(fileURLWithPath: "/tmp/\(draft.sessionID.uuidString)")
                return RecordingDraftPaths(
                    draft: draft,
                    directory: directory,
                    manifest: directory.appendingPathComponent(".recording-draft.json"),
                    output: directory.appendingPathComponent(draft.outputFileName)
                )
            },
            removeDraft: { _, _ in }
        )
    }

    func finishReservation() {
        suspendReservation = false
        reservationContinuation?.resume()
        reservationContinuation = nil
    }
}

private struct CameraLayoutStorageFake: RecordingCapacityReading {
    func availableCapacityForImportantUsage() async throws -> Int64? { Int64.max }
}

@MainActor
private final class CameraLayoutClockFake {
    var hostTime = time(10)
    let date = Date(timeIntervalSince1970: 1_700_000_000)

    var dependencies: CameraClock {
        CameraClock(hostTime: { [self] in hostTime }, date: { [self] in date })
    }
}

@MainActor
private final class CameraLayoutResourceFake {
    private(set) var idleTimerReleaseCount = 0
    func releaseIdleTimer() { idleTimerReleaseCount += 1 }
}

private final class CameraLayoutFinalizationFake: @unchecked Sendable {
    let handle: RecordingFinalizationHandle
    private let writer: RecordingWriter<Int>

    init(boundary: CMTime) {
        writer = RecordingWriter(
            videoInput: RecordingWriterInput(
                isReadyForMoreMediaData: { true }, append: { _ in true }, markAsFinished: {}
            ),
            audioInput: RecordingWriterInput(
                isReadyForMoreMediaData: { true }, append: { _ in true }, markAsFinished: {}
            )
        )
        handle = writer.requestStop(boundary: boundary)
        writer.completeAcceptedVideoFlush()
    }
}

private actor CameraLayoutEntryGate: RecordingEntryGating {
    func begin() async -> RecordingEntryDecision? { .enterCamera }
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {}
    func resumeAfterSettings() async -> RecordingEntryDecision? { .enterCamera }
}

private struct CameraLayoutGuideMarker: RecordingGuideMarking {
    func markSeen(userID: String) async {}
}

@MainActor
private final class CameraLayoutOrientationController: RecordingOrientationControlling {
    private(set) var lockedLandscape: RecordingLandscapeOrientation? = .landscapeRight
    func prepareForPortraitEntry() async throws {}
    func enterLandscape() async throws {}
    func leaveForPortrait() async {}
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        lockedLandscape = orientation
    }
}

private struct CameraLayoutFlowSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws {}
}

private struct RGB: Equatable, CustomStringConvertible {
    let red: Int
    let green: Int
    let blue: Int

    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var description: String { "(\(red),\(green),\(blue))" }

    func distance(to other: RGB) -> Int {
        max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue))
    }
}

private extension UIImage {
    func rgb(at point: CGPoint) -> RGB? {
        guard let cgImage,
              Int(point.x) >= 0,
              Int(point.y) >= 0,
              Int(point.x) < cgImage.width,
              Int(point.y) < cgImage.height else {
            return nil
        }
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        let x = Int(point.x)
        let y = Int(point.y)
        let index = ((y * width) + x) * 4
        return RGB(Int(pixels[index]), Int(pixels[index + 1]), Int(pixels[index + 2]))
    }
}

private extension UIView {
    var recursiveSubviews: [UIView] {
        subviews + subviews.flatMap(\.recursiveSubviews)
    }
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

private func time(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 600)
}
