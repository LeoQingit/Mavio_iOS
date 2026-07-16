import AVFoundation
import CoreVideo
@testable import Mavio
import XCTest

@MainActor
final class CameraCaptureServiceTests: XCTestCase {
    func testReadinessRequiresAllThreeIndependentSignals() async throws {
        for mask in 0..<7 {
            let graph = FakeCameraCaptureGraph()
            let service = CameraCaptureService(
                graph: graph,
                timing: .init(sleep: { _ in
                    try await Task.sleep(for: .seconds(60))
                })
            )
            let preparation = Task {
                try await service.prepare(
                    configuration: makeConfiguration(),
                    orientation: .landscapeRight
                )
            }

            await Task.yield()
            if mask & 1 != 0 { graph.emit(.previewFrame) }
            if mask & 2 != 0 { graph.emit(.microphoneWarm) }
            if mask & 4 != 0 { graph.emit(.encoderReady) }

            XCTAssertFalse(service.isReady, "mask \(mask) must not be ready")
            preparation.cancel()
            _ = await preparation.result
        }

        let graph = FakeCameraCaptureGraph()
        let service = CameraCaptureService(
            graph: graph,
            timing: .init(sleep: { _ in
                try await Task.sleep(for: .seconds(60))
            })
        )
        let preparation = Task {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeLeft
            )
        }

        await Task.yield()
        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)

        try await preparation.value
        XCTAssertTrue(service.isReady)
    }

    func testPreparationTimesOutAsCameraUnavailableAfterExactlyFiveSeconds() async {
        let graph = FakeCameraCaptureGraph()
        let timingProbe = TimingProbe()
        let service = CameraCaptureService(
            graph: graph,
            timing: .init(sleep: { duration in
                timingProbe.record(duration)
            })
        )

        do {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeRight
            )
            XCTFail("Expected Camera preparation to time out")
        } catch {
            XCTAssertEqual(error as? CameraCaptureError, .cameraUnavailable)
        }

        XCTAssertEqual(timingProbe.duration, .seconds(5))
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testSecondStartIsSuppressedUntilBothTracksHaveStarted() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        let draft = makeDraft()

        try service.startRecording(draft: draft)
        try service.startRecording(draft: draft)
        graph.emit(.videoTrackStarted)
        try service.startRecording(draft: draft)

        XCTAssertEqual(graph.startedDrafts, [draft])
        XCTAssertFalse(service.isRecording)

        graph.emit(.audioTrackStarted)

        XCTAssertTrue(service.isRecording)
        XCTAssertEqual(graph.startedDrafts, [draft])
    }

    func testCancellationBeforeTrueStartDiscardsDraftAndReturnsToIdlePreview() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        let draft = makeDraft()

        try service.startRecording(draft: draft)
        graph.emit(.audioTrackStarted)

        service.discard()

        XCTAssertEqual(graph.discardCount, 1)
        XCTAssertTrue(service.isReady)
        XCTAssertFalse(service.isRecording)

        try service.startRecording(draft: draft)
        XCTAssertEqual(graph.startedDrafts, [draft, draft])
    }

    func testPreparationCancellationCleansUpWhileActivationIsSuspended() async {
        let graph = FakeCameraCaptureGraph()
        graph.suspendActivation = true
        let activationStarted = expectation(description: "activation started")
        graph.onActivationStarted = { activationStarted.fulfill() }
        let service = CameraCaptureService(graph: graph)
        let preparation = Task {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeRight
            )
        }
        await fulfillment(of: [activationStarted], timeout: 1)

        preparation.cancel()
        for _ in 0..<10 { await Task.yield() }
        let cleanupCountBeforeActivationReturned = graph.cleanupCount
        graph.releaseActivation()
        _ = await preparation.result

        XCTAssertEqual(cleanupCountBeforeActivationReturned, 1)
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testActivationFailureCleansUpAndReturnsCameraUnavailable() async {
        let graph = FakeCameraCaptureGraph()
        graph.activationError = TestFailure.activation
        let service = CameraCaptureService(graph: graph)

        do {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeRight
            )
            XCTFail("Expected activation to fail")
        } catch {
            XCTAssertEqual(error as? CameraCaptureError, .cameraUnavailable)
        }

        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testActivationRequestsExactRearWideVideoConfigurationForThirtyAndSixtyFPS() async throws {
        for mode in [RecordingVideoMode.hevc1080p60CBR, .hevc1080p30VBR] {
            let graph = FakeCameraCaptureGraph()
            _ = try await makeReadyService(
                graph: graph,
                configuration: makeConfiguration(mode: mode),
                orientation: .landscapeLeft
            )

            let request = try XCTUnwrap(graph.activatedConfigurations.first)
            XCTAssertEqual(request.recording.videoMode, mode)
            XCTAssertEqual(request.recording.captureFormat.width, 1_920)
            XCTAssertEqual(request.recording.captureFormat.height, 1_080)
            XCTAssertEqual(
                request.recording.captureFormat.mediaSubtype,
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            )
            XCTAssertEqual(request.video.device, .rearBuiltInWideAngle)
            XCTAssertEqual(request.video.minimumFrameDuration, request.recording.frameDuration)
            XCTAssertEqual(request.video.maximumFrameDuration, request.recording.frameDuration)
            XCTAssertFalse(request.video.allowsAutomaticFrameRateSwitching)
            XCTAssertEqual(request.video.stabilization, .off)
            XCTAssertEqual(request.video.color, .rec709SDR8Bit)
            XCTAssertTrue(request.video.deliversPhysicallyUprightLandscapeFrames)
            XCTAssertEqual(request.video.orientation, .landscapeLeft)
            XCTAssertTrue(request.video.enablesDistortionCorrectionWhenSupported)
            XCTAssertFalse(request.video.enablesLowLightBoost)
            XCTAssertEqual(request.video.focusMode, .continuous)
            XCTAssertEqual(request.video.exposureMode, .continuous)
            XCTAssertEqual(request.video.whiteBalanceMode, .continuous)
            XCTAssertEqual(request.video.pointOfInterest, CGPoint(x: 0.5, y: 0.5))
            XCTAssertEqual(request.video.exposureBias, 0)
            XCTAssertTrue(request.video.monitorsSubjectAreaChanges)
            XCTAssertTrue(request.video.prefersFarFocusRangeWhenSupported)
            XCTAssertTrue(request.video.enablesSmoothAutofocusWhenSupported)
            XCTAssertFalse(request.video.enablesFaceDrivenAutofocus)
            XCTAssertFalse(request.video.enablesFaceDrivenAutoexposure)
        }
    }

    func testActivationRequestsExactBuiltInMicrophoneAndAudioSessionConfiguration() async throws {
        let graph = FakeCameraCaptureGraph()
        _ = try await makeReadyService(graph: graph)

        let request = try XCTUnwrap(graph.activatedConfigurations.first)
        XCTAssertEqual(request.audio.category, .record)
        XCTAssertEqual(request.audio.mode, .measurement)
        XCTAssertFalse(request.audio.allowsMixing)
        XCTAssertFalse(request.audio.allowsBluetooth)
        XCTAssertFalse(request.audio.allowsBluetoothHFP)
        XCTAssertEqual(
            request.audio.inputPreference,
            .rearBuiltInThenDefaultBuiltIn
        )
        XCTAssertFalse(request.audio.enablesVoiceProcessing)
        XCTAssertEqual(request.audio.sampleRate, 48_000)
        XCTAssertEqual(request.audio.channelCount, 1)
        XCTAssertEqual(request.audio.bitRate, 128_000)
        XCTAssertEqual(request.audio.bitRateControl, .constant)
        XCTAssertTrue(request.audio.resamplesWhenRequired)
        XCTAssertTrue(request.audio.notifiesOthersOnDeactivation)

        XCTAssertEqual(request.recording.audioOutputSettings[AVFormatIDKey] as? UInt32, kAudioFormatMPEG4AAC)
        XCTAssertEqual(request.recording.audioOutputSettings[AVSampleRateKey] as? Double, 48_000)
        XCTAssertEqual(request.recording.audioOutputSettings[AVNumberOfChannelsKey] as? Int, 1)
        XCTAssertEqual(request.recording.audioOutputSettings[AVEncoderBitRateKey] as? Int, 128_000)
        XCTAssertEqual(
            request.recording.audioOutputSettings[AVEncoderBitRateStrategyKey] as? String,
            AVAudioBitRateStrategy_Constant
        )
    }

    func testMicrophoneSelectionPrefersRearBuiltInAndFallsBackOnlyToDefaultBuiltIn() {
        let external = CameraMicrophoneCandidate(
            id: "external",
            isBuiltIn: false,
            isDefaultBuiltIn: false,
            orientation: .unspecified
        )
        let defaultBuiltIn = CameraMicrophoneCandidate(
            id: "default",
            isBuiltIn: true,
            isDefaultBuiltIn: true,
            orientation: .front
        )
        let rearBuiltIn = CameraMicrophoneCandidate(
            id: "rear",
            isBuiltIn: true,
            isDefaultBuiltIn: false,
            orientation: .back
        )

        XCTAssertEqual(
            CameraMicrophoneSelection.select(from: [external, defaultBuiltIn, rearBuiltIn]),
            rearBuiltIn
        )
        XCTAssertEqual(
            CameraMicrophoneSelection.select(from: [external, defaultBuiltIn]),
            defaultBuiltIn
        )
        XCTAssertNil(CameraMicrophoneSelection.select(from: [external]))
    }

    func testMediaServicesResetRebuildsPreviewExactlyOnceThenBecomesUnavailable() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(events, [.rebuilding])
        XCTAssertTrue(service.isReady)

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testFailedMediaServicesRebuildCleansUpAndBecomesUnavailable() async throws {
        let graph = FakeCameraCaptureGraph()
        graph.rebuildError = CameraCaptureError.cameraUnavailable
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testPreviewInterruptionRecoversWithoutRebuildOrCleanup() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.interruptionBegan)
        graph.emit(.interruptionEnded)

        XCTAssertEqual(events, [.interrupted, .recovered])
        XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
        XCTAssertEqual(graph.cleanupCount, 0)
        XCTAssertTrue(service.isReady)
    }

    func testPressureContinuesAtSeriousWithoutDegradeAndTerminatesAtCriticalOrShutdown() async throws {
        for terminalLevel in [CameraSystemPressureLevel.critical, .shutdown] {
            let graph = FakeCameraCaptureGraph()
            let service = try await makeReadyService(graph: graph)
            var events: [CameraCaptureRuntimeEvent] = []
            service.runtimeEventHandler = { events.append($0) }

            graph.emit(.systemPressure(.serious))

            XCTAssertEqual(events, [.systemPressure(.serious)])
            XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
            XCTAssertEqual(graph.cleanupCount, 0)
            XCTAssertTrue(service.isReady)

            graph.emit(.systemPressure(terminalLevel))

            XCTAssertEqual(
                events,
                [
                    .systemPressure(.serious),
                    .systemPressure(terminalLevel),
                    .terminal(RecordingTerminalEvent(reason: .runtimeError)),
                ]
            )
        }
    }

    func testThermalContinuesAtSeriousAndTerminatesAtCriticalOrShutdown() async throws {
        for terminalLevel in [CameraThermalLevel.critical, .shutdown] {
            let graph = FakeCameraCaptureGraph()
            let service = try await makeReadyService(graph: graph)
            var events: [CameraCaptureRuntimeEvent] = []
            service.runtimeEventHandler = { events.append($0) }

            graph.emit(.thermal(.serious))
            graph.emit(.thermal(terminalLevel))

            XCTAssertEqual(
                events,
                [
                    .thermal(.serious),
                    .thermal(terminalLevel),
                    .terminal(RecordingTerminalEvent(reason: .criticalThermal)),
                ]
            )
            XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
            XCTAssertEqual(graph.cleanupCount, 0)
        }
    }

    func testBuiltInMicrophoneRouteLossIsTerminalDuringRecording() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)
        graph.emit(.audioTrackStarted)

        graph.emit(.microphoneRouteLost)

        XCTAssertEqual(
            events,
            [.terminal(RecordingTerminalEvent(reason: .microphoneLoss))]
        )
        XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
    }

    func testCaptureFailureIsUnavailableInPreviewAndTerminalDuringRecording() async throws {
        let previewGraph = FakeCameraCaptureGraph()
        let previewService = try await makeReadyService(graph: previewGraph)
        var previewEvents: [CameraCaptureRuntimeEvent] = []
        previewService.runtimeEventHandler = { previewEvents.append($0) }

        previewGraph.emit(.captureFailed)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(previewEvents, [.cameraUnavailable])
        XCTAssertEqual(previewGraph.cleanupCount, 1)
        XCTAssertFalse(previewService.isReady)

        let recordingGraph = FakeCameraCaptureGraph()
        let recordingService = try await makeReadyService(graph: recordingGraph)
        var recordingEvents: [CameraCaptureRuntimeEvent] = []
        recordingService.runtimeEventHandler = { recordingEvents.append($0) }
        try recordingService.startRecording(draft: makeDraft())
        recordingGraph.emit(.videoTrackStarted)
        recordingGraph.emit(.audioTrackStarted)

        recordingGraph.emit(.captureFailed)

        XCTAssertEqual(
            recordingEvents,
            [.terminal(RecordingTerminalEvent(reason: .runtimeError))]
        )
        XCTAssertEqual(recordingGraph.cleanupCount, 0)
    }

    func testMediaServicesResetDuringRecordingIsTerminalWithoutRebuild() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)
        graph.emit(.audioTrackStarted)

        graph.emit(.mediaServicesReset)

        XCTAssertEqual(
            events,
            [.terminal(RecordingTerminalEvent(reason: .mediaServicesReset))]
        )
        XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
        XCTAssertEqual(graph.cleanupCount, 0)
    }

    func testIdlePinchZoomUsesGestureStartScaleClampsAndRetains() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        XCTAssertEqual(service.currentZoom, 1)

        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 2.5)
        try service.updateZoomGesture(scale: 4)
        service.endZoomGesture()

        XCTAssertEqual(graph.zoomValues, [2.5, 3])
        XCTAssertEqual(service.currentZoom, 3)

        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 0.2)
        service.endZoomGesture()

        XCTAssertEqual(graph.zoomValues, [2.5, 3, 1])
        XCTAssertEqual(service.currentZoom, 1)
    }

    func testSetZoomClampsAbsoluteIdlePreviewZoomToOneThroughThree() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)

        try service.setZoom(0.25)
        try service.setZoom(2.25)
        try service.setZoom(8)

        XCTAssertEqual(graph.zoomValues, [1, 2.25, 3])
        XCTAssertEqual(service.currentZoom, 3)
    }

    func testZoomIsPreservedAcrossRebuildAndResetForNewEntry() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 2)
        service.endZoomGesture()

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.last?.zoom, 2)
        XCTAssertEqual(service.currentZoom, 2)

        let preparation = Task {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeLeft
            )
        }
        await Task.yield()
        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)
        try await preparation.value

        XCTAssertEqual(service.currentZoom, 1)
        XCTAssertEqual(graph.activatedConfigurations.last?.zoom, 1)
    }

    func testStopReturnsFinalizationHandleImmediatelyAndZoomIsLockedWhileRecording() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 2)
        service.endZoomGesture()
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)
        graph.emit(.audioTrackStarted)

        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 1.5)
        service.endZoomGesture()
        let boundary = CMTime(value: 90, timescale: 60)

        let handle = service.stop(boundary: boundary)

        XCTAssertEqual(graph.stopBoundaries, [boundary])
        XCTAssertFalse(handle.isCompleted)
        XCTAssertEqual(service.currentZoom, 2)
        XCTAssertEqual(graph.zoomValues, [2])
        XCTAssertFalse(service.isRecording)
    }

    func testAcceptedVideoFlushCompletesOnlyAfterEverySampleAtOrBeforeBoundaryWasOffered() throws {
        let flush = CameraAcceptedVideoFlush()
        let before = try XCTUnwrap(
            flush.accept(capturedHostTime: CMTime(value: 80, timescale: 60))
        )
        let atBoundary = try XCTUnwrap(
            flush.accept(capturedHostTime: CMTime(value: 90, timescale: 60))
        )
        let after = try XCTUnwrap(
            flush.accept(capturedHostTime: CMTime(value: 100, timescale: 60))
        )
        var completionCount = 0

        flush.requestStop(boundary: CMTime(value: 90, timescale: 60)) {
            completionCount += 1
        }

        XCTAssertTrue(flush.shouldOffer(before))
        XCTAssertTrue(flush.shouldOffer(atBoundary))
        XCTAssertFalse(flush.shouldOffer(after))
        XCTAssertEqual(completionCount, 0)

        flush.finishOffering(after)
        flush.finishOffering(before)
        XCTAssertEqual(completionCount, 0)

        flush.finishOffering(atBoundary)
        XCTAssertEqual(completionCount, 1)
        XCTAssertNil(flush.accept(capturedHostTime: .zero))
    }

    func testPreviewViewHostsOnlyAnAspectFillCaptureLayer() throws {
        let session = AVCaptureSession()

        let view = CameraPreviewView(session: session)
        let previewLayer = try XCTUnwrap(view.layer as? AVCaptureVideoPreviewLayer)

        XCTAssertTrue(type(of: view.layer) == AVCaptureVideoPreviewLayer.self)
        XCTAssertTrue(previewLayer.session === session)
        XCTAssertEqual(previewLayer.videoGravity, .resizeAspectFill)
        XCTAssertTrue(view.subviews.isEmpty)
    }

    private func makeConfiguration(
        mode: RecordingVideoMode = .hevc1080p60CBR
    ) -> RecordingConfiguration {
        RecordingConfiguration(
            videoMode: mode,
            captureFormat: RecordingCaptureFormatCriteria(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                automaticallyAdjustsVideoHDREnabled: false,
                videoHDREnabled: false,
                automaticallyConfiguresCaptureDeviceForWideColor: false,
                activeColorSpace: .sRGB,
                frameRate: mode.frameRate
            )
        )
    }

    private func makeReadyService(
        graph: FakeCameraCaptureGraph,
        configuration: RecordingConfiguration? = nil,
        orientation: RecordingLandscapeOrientation = .landscapeRight
    ) async throws -> CameraCaptureService {
        let service = CameraCaptureService(
            graph: graph,
            timing: .init(sleep: { _ in
                try await Task.sleep(for: .seconds(60))
            })
        )
        let preparation = Task {
            try await service.prepare(
                configuration: configuration ?? makeConfiguration(),
                orientation: orientation
            )
        }
        await Task.yield()
        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)
        try await preparation.value
        return service
    }

    private func makeDraft() -> RecordingDraft {
        RecordingDraft(
            sessionID: UUID(uuidString: "76C28B64-B886-49A6-B57C-2697A74C0F63")!,
            ownerUserID: "owner",
            userSessionGeneration: 3,
            startedAt: Date(timeIntervalSince1970: 100)
        )
    }
}

@MainActor
private final class FakeCameraCaptureGraph: CameraCaptureGraphing {
    var eventHandler: ((CameraCaptureGraphEvent) -> Void)?
    private(set) var cleanupCount = 0
    private(set) var startedDrafts: [RecordingDraft] = []
    private(set) var discardCount = 0
    private(set) var activatedConfigurations: [CameraCaptureGraphConfiguration] = []
    private(set) var rebuiltConfigurations: [CameraCaptureGraphConfiguration] = []
    private(set) var zoomValues: [CGFloat] = []
    private(set) var stopBoundaries: [CMTime] = []
    var rebuildError: (any Error)?
    var suspendActivation = false
    var activationError: (any Error)?
    var onActivationStarted: (() -> Void)?
    private var activationContinuation: CheckedContinuation<Void, Never>?
    private let stopWriter = RecordingWriter<Int>(
        videoInput: RecordingWriterInput(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        ),
        audioInput: RecordingWriterInput(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        )
    )

    func activate(configuration: CameraCaptureGraphConfiguration) async throws {
        activatedConfigurations.append(configuration)
        onActivationStarted?()
        if let activationError { throw activationError }
        guard suspendActivation else { return }
        await withCheckedContinuation { continuation in
            activationContinuation = continuation
        }
    }
    func startRecording(draft: RecordingDraft) throws {
        startedDrafts.append(draft)
    }
    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle {
        stopBoundaries.append(boundary)
        return stopWriter.requestStop(boundary: boundary)
    }
    func discard() {
        discardCount += 1
    }
    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws {
        rebuiltConfigurations.append(configuration)
        if let rebuildError { throw rebuildError }
    }
    func setZoom(_ zoom: CGFloat) throws {
        zoomValues.append(zoom)
    }
    func cleanup() async {
        cleanupCount += 1
        releaseActivation()
    }

    func emit(_ event: CameraCaptureGraphEvent) {
        eventHandler?(event)
    }

    func releaseActivation() {
        activationContinuation?.resume()
        activationContinuation = nil
    }
}

private enum TestFailure: Error {
    case activation
}

private final class TimingProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedDuration: Duration?

    var duration: Duration? {
        lock.withLock { recordedDuration }
    }

    func record(_ duration: Duration) {
        lock.withLock { recordedDuration = duration }
    }
}
