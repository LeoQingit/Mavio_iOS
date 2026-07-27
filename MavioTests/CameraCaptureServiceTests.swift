import AVFoundation
import CoreVideo
import VideoToolbox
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

    func testTransientMicrophoneRouteLossDuringPreparationDoesNotCancelReadiness() async throws {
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
        graph.emit(.microphoneRouteLost)
        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)

        try await preparation.value
        XCTAssertTrue(service.isReady)
        XCTAssertEqual(graph.cleanupCount, 0)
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

    func testPreparationTimeoutIncludesActivationAndCancelsHungAttempt() async {
        let graph = FakeCameraCaptureGraph()
        graph.waitForActivationCancellation = true
        let activationProbe = FlagProbe()
        let reservationReleaseProbe = CounterProbe()
        let timingProbe = TimingProbe()
        graph.onActivationStarted = { activationProbe.mark() }
        let service = CameraCaptureService(
            graph: graph,
            timing: .init(sleep: { duration in
                while !activationProbe.isMarked {
                    await Task.yield()
                }
                timingProbe.record(duration)
            }),
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
        let preparation = Task {
            try await service.prepare(
                configuration: makeConfiguration(),
                orientation: .landscapeRight
            )
        }

        for _ in 0..<100 where timingProbe.duration == nil {
            await Task.yield()
        }
        guard timingProbe.duration != nil else {
            XCTFail("Five-second timeout did not start while activation was suspended")
            preparation.cancel()
            _ = await preparation.result
            return
        }

        let result = await preparation.result

        guard case let .failure(error) = result else {
            XCTFail("Expected Camera preparation to time out")
            return
        }
        for _ in 0..<100 where graph.activationCancellationCount == 0 {
            await Task.yield()
        }
        XCTAssertEqual(error as? CameraCaptureError, .cameraUnavailable)
        XCTAssertEqual(timingProbe.duration, .seconds(5))
        XCTAssertEqual(graph.activationCancellationCount, 1)
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertEqual(reservationReleaseProbe.count, 1)
        XCTAssertFalse(service.isReady)
    }

    func testSecondStartIsSuppressedUntilBothTracksHaveStarted() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        let draft = makeDraft()
        let commonStart = time(101.25)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        XCTAssertTrue(try service.startRecording(draft: draft))
        XCTAssertFalse(try service.startRecording(draft: draft))
        graph.emit(.videoTrackStarted)
        XCTAssertFalse(try service.startRecording(draft: draft))

        XCTAssertEqual(graph.startedDrafts, [draft])
        XCTAssertFalse(service.isRecording)

        graph.emit(.audioTrackStarted)
        XCTAssertFalse(service.isRecording)
        graph.emit(.recordingStarted(commonStart))

        XCTAssertTrue(service.isRecording)
        XCTAssertEqual(graph.startedDrafts, [draft])
        XCTAssertEqual(events, [.recordingStarted(commonStart)])
    }

    func testStartIsExplicitlyRejectedUntilCaptureIsReady() throws {
        let graph = FakeCameraCaptureGraph()
        let service = CameraCaptureService(graph: graph)

        XCTAssertFalse(try service.startRecording(draft: makeDraft()))
        XCTAssertTrue(graph.startedDrafts.isEmpty)
    }

    func testCancellationBeforeTrueStartDiscardsDraftAndReturnsToIdlePreview() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        let draft = makeDraft()

        XCTAssertTrue(try service.startRecording(draft: draft))
        graph.emit(.audioTrackStarted)

        service.discard()

        XCTAssertEqual(graph.discardCount, 1)
        XCTAssertTrue(service.isReady)
        XCTAssertFalse(service.isRecording)

        XCTAssertTrue(try service.startRecording(draft: draft))
        XCTAssertEqual(graph.startedDrafts, [draft, draft])
    }

    func testPreparationCancellationCleansUpWhileActivationIsSuspended() async {
        let graph = FakeCameraCaptureGraph()
        graph.suspendActivation = true
        let activationStarted = expectation(description: "activation started")
        graph.onActivationStarted = { activationStarted.fulfill() }
        let reservationReleaseProbe = CounterProbe()
        let service = CameraCaptureService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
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
        XCTAssertEqual(reservationReleaseProbe.count, 1)
        XCTAssertFalse(service.isReady)
    }

    func testActivationFailureCleansUpAndReturnsCameraUnavailable() async {
        let graph = FakeCameraCaptureGraph()
        graph.activationError = TestFailure.activation
        let reservationReleaseProbe = CounterProbe()
        let service = CameraCaptureService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )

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
        XCTAssertEqual(reservationReleaseProbe.count, 1)
        XCTAssertFalse(service.isReady)
    }

    func testSuccessfulPrepareDoesNotReleaseCameraReservation() async throws {
        let graph = FakeCameraCaptureGraph()
        let reservationReleaseProbe = CounterProbe()

        _ = try await makeReadyService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )

        XCTAssertEqual(reservationReleaseProbe.count, 0)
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

    func testCaptureOutputsShareDedicatedSerialSampleQueueAndDropLateVideoFrames() {
        let graph = CameraCaptureGraph(outputURLForDraft: { _ in
            URL(fileURLWithPath: "/tmp/camera-sample-queue.mov")
        })

        let videoQueue = graph.videoOutput.sampleBufferCallbackQueue
        let audioQueue = graph.audioOutput.sampleBufferCallbackQueue

        XCTAssertNotNil(videoQueue)
        XCTAssertTrue(videoQueue === audioQueue)
        XCTAssertFalse(videoQueue === DispatchQueue.main)
        XCTAssertTrue(graph.videoOutput.alwaysDiscardsLateVideoFrames)
    }

    func testSystemHardwareAppliesExactAudioSessionAndRearThenDefaultMicrophonePolicy() throws {
        let rearSource = CameraCaptureAudioDataSourceDescriptor(
            id: "rear-source",
            orientation: .back
        )
        let builtIn = CameraCaptureAudioInputDescriptor(
            id: "built-in",
            portType: .builtInMic,
            dataSources: [rearSource]
        )
        let audio = CameraCaptureAudioSessionEffectsProbe(inputs: [builtIn])
        let hardware = CameraCaptureSystemHardware(
            audioEffects: audio,
            captureEffects: CameraCaptureSessionEffectsProbe()
        )
        let configuration = CameraCaptureAudioConfiguration()

        try hardware.activateAudioSession(configuration: configuration)
        let rear = try XCTUnwrap(
            CameraMicrophoneSelection.select(from: hardware.availableMicrophones())
        )
        try hardware.selectMicrophone(rear, channelCount: configuration.channelCount)
        try hardware.deactivateAudioSession(notifyOthers: true)

        XCTAssertEqual(audio.order, [
            "category", "sample-rate", "active-true", "data-source",
            "preferred-input", "channels", "active-false",
        ])
        XCTAssertEqual(audio.category, .record)
        XCTAssertEqual(audio.mode, .measurement)
        XCTAssertEqual(audio.categoryOptions, [])
        XCTAssertEqual(audio.sampleRate, 48_000)
        XCTAssertEqual(audio.selectedInputID, "built-in")
        XCTAssertEqual(audio.selectedDataSourceID, "rear-source")
        XCTAssertEqual(audio.channelCount, 1)
        XCTAssertEqual(audio.deactivationOptions, .notifyOthersOnDeactivation)

        let fallbackAudio = CameraCaptureAudioSessionEffectsProbe(
            inputs: [
                CameraCaptureAudioInputDescriptor(
                    id: "external",
                    portType: .headsetMic,
                    dataSources: []
                ),
                CameraCaptureAudioInputDescriptor(
                    id: "built-in-default",
                    portType: .builtInMic,
                    dataSources: []
                ),
            ]
        )
        let fallbackHardware = CameraCaptureSystemHardware(
            audioEffects: fallbackAudio,
            captureEffects: CameraCaptureSessionEffectsProbe()
        )
        let fallback = try XCTUnwrap(
            CameraMicrophoneSelection.select(from: fallbackHardware.availableMicrophones())
        )
        try fallbackHardware.selectMicrophone(fallback, channelCount: 1)

        XCTAssertEqual(fallbackAudio.selectedInputID, "built-in-default")
        XCTAssertNil(fallbackAudio.selectedDataSourceID)
    }

    func testSystemHardwareDeactivatesAudioAfterPartialActivationFailure() {
        let audio = CameraCaptureAudioSessionEffectsProbe(
            inputs: [],
            failurePoint: .activation
        )
        let hardware = CameraCaptureSystemHardware(
            audioEffects: audio,
            captureEffects: CameraCaptureSessionEffectsProbe()
        )

        XCTAssertThrowsError(
            try hardware.activateAudioSession(configuration: CameraCaptureAudioConfiguration())
        )

        XCTAssertEqual(audio.order, [
            "category", "sample-rate", "active-true", "active-false",
        ])
        XCTAssertEqual(audio.deactivationOptions, .notifyOthersOnDeactivation)
    }

    func testSystemHardwareAppliesExactCaptureDeviceAndOutputEffects() throws {
        for (orientation, expectedRotation) in [
            (RecordingLandscapeOrientation.landscapeRight, CGFloat(0)),
            (.landscapeLeft, CGFloat(180)),
        ] {
            let videoDevice = CameraCaptureVideoDeviceEffectsProbe(
                formats: [
                    CameraCaptureFormatDescriptor(
                        id: "wrong-rate",
                        width: 1_920,
                        height: 1_080,
                        mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                        frameRateRanges: [24...30],
                        colorSpaces: [.sRGB]
                    ),
                    CameraCaptureFormatDescriptor(
                        id: "exact",
                        width: 1_920,
                        height: 1_080,
                        mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                        frameRateRanges: [30...60],
                        colorSpaces: [.sRGB]
                    ),
                ]
            )
            let capture = CameraCaptureSessionEffectsProbe(videoDevice: videoDevice)
            let hardware = CameraCaptureSystemHardware(
                audioEffects: CameraCaptureAudioSessionEffectsProbe(inputs: []),
                captureEffects: capture
            )
            let configuration = CameraCaptureGraphConfiguration(
                recording: makeConfiguration(mode: .hevc1080p60CBR),
                orientation: orientation,
                zoom: 2
            )

            _ = try hardware.configureCaptureSession(
                AVCaptureSession(),
                configuration: configuration,
                videoOutput: AVCaptureVideoDataOutput(),
                audioOutput: AVCaptureAudioDataOutput()
            )

            XCTAssertEqual(capture.order, [
                "begin", "remove-inputs", "remove-outputs", "preset", "wide-color",
                "rear-wide", "make-video-input", "can-add-video-input", "add-video-input",
                "default-audio", "make-audio-input", "can-add-audio-input",
                "add-audio-input", "video-settings", "can-add-video-output",
                "add-video-output", "can-add-audio-output", "add-audio-output", "video-connection",
                "stabilization", "rotation", "commit",
            ])
            XCTAssertEqual(videoDevice.order, [
                "lock", "format", "auto-fps", "frame-durations", "hdr", "color-space",
                "distortion", "low-light", "focus-point", "face-focus", "focus-range",
                "smooth-focus", "focus-mode", "exposure-point", "face-exposure", "bias",
                "exposure-mode", "white-balance", "subject-area", "zoom", "unlock",
            ])
            XCTAssertEqual(videoDevice.selectedFormatID, "exact")
            XCTAssertEqual(videoDevice.frameDurations?.0, CMTime(value: 1, timescale: 60))
            XCTAssertEqual(videoDevice.frameDurations?.1, CMTime(value: 1, timescale: 60))
            XCTAssertEqual(videoDevice.autoFrameRateEnabled, false)
            XCTAssertEqual(videoDevice.hdrSettings?.0, false)
            XCTAssertEqual(videoDevice.hdrSettings?.1, false)
            XCTAssertEqual(videoDevice.colorSpace, .sRGB)
            XCTAssertEqual(videoDevice.distortionCorrectionEnabled, true)
            XCTAssertEqual(videoDevice.lowLightBoostEnabled, false)
            XCTAssertEqual(videoDevice.focusPoint, CGPoint(x: 0.5, y: 0.5))
            XCTAssertEqual(videoDevice.exposurePoint, CGPoint(x: 0.5, y: 0.5))
            XCTAssertEqual(videoDevice.focusMode, .continuousAutoFocus)
            XCTAssertEqual(videoDevice.exposureMode, .continuousAutoExposure)
            XCTAssertEqual(videoDevice.whiteBalanceMode, .continuousAutoWhiteBalance)
            XCTAssertEqual(videoDevice.exposureBias, 0)
            XCTAssertEqual(videoDevice.autoFocusRangeRestriction, .far)
            XCTAssertEqual(videoDevice.smoothAutoFocusEnabled, true)
            XCTAssertEqual(videoDevice.faceFocusSettings?.0, false)
            XCTAssertEqual(videoDevice.faceFocusSettings?.1, false)
            XCTAssertEqual(videoDevice.faceExposureSettings?.0, false)
            XCTAssertEqual(videoDevice.faceExposureSettings?.1, false)
            XCTAssertEqual(videoDevice.subjectAreaMonitoringEnabled, true)
            XCTAssertEqual(videoDevice.zoom, 2)
            XCTAssertEqual(videoDevice.lockCount, 1)
            XCTAssertEqual(videoDevice.unlockCount, 1)
            XCTAssertEqual(capture.sessionPreset, .inputPriority)
            XCTAssertEqual(capture.wideColorAutomatic, false)
            XCTAssertEqual(capture.videoStabilization, .off)
            XCTAssertEqual(capture.rotationAngle, expectedRotation)
            XCTAssertEqual(
                capture.videoSettings?[kCVPixelBufferPixelFormatTypeKey as String] as? OSType,
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            )
        }
    }

    func testSystemHardwareTreatsContinuousCameraControlsAsBestEffort() throws {
        let videoDevice = CameraCaptureVideoDeviceEffectsProbe(
            formats: [
                CameraCaptureFormatDescriptor(
                    id: "exact",
                    width: 1_920,
                    height: 1_080,
                    mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                    frameRateRanges: [30...60],
                    colorSpaces: [.sRGB]
                ),
            ],
            supportsContinuousFocus: false,
            supportsContinuousExposure: false,
            supportsContinuousWhiteBalance: false
        )
        let hardware = CameraCaptureSystemHardware(
            audioEffects: CameraCaptureAudioSessionEffectsProbe(inputs: []),
            captureEffects: CameraCaptureSessionEffectsProbe(videoDevice: videoDevice)
        )

        XCTAssertNoThrow(
            try hardware.configureCaptureSession(
                AVCaptureSession(),
                configuration: CameraCaptureGraphConfiguration(
                    recording: makeConfiguration(mode: .hevc1080p60CBR),
                    orientation: .landscapeRight,
                    zoom: 1
                ),
                videoOutput: AVCaptureVideoDataOutput(),
                audioOutput: AVCaptureAudioDataOutput()
            )
        )
        XCTAssertNil(videoDevice.focusMode)
        XCTAssertNil(videoDevice.exposureMode)
        XCTAssertNil(videoDevice.whiteBalanceMode)
    }

    func testSystemHardwareRollsBackAppliedCaptureResourcesOnPartialFailure() {
        let videoDevice = CameraCaptureVideoDeviceEffectsProbe(
            formats: [
                CameraCaptureFormatDescriptor(
                    id: "exact",
                    width: 1_920,
                    height: 1_080,
                    mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                    frameRateRanges: [30...60],
                    colorSpaces: [.sRGB]
                ),
            ]
        )
        let capture = CameraCaptureSessionEffectsProbe(
            videoDevice: videoDevice,
            failurePoint: .addAudioOutput
        )
        let hardware = CameraCaptureSystemHardware(
            audioEffects: CameraCaptureAudioSessionEffectsProbe(inputs: []),
            captureEffects: capture
        )

        XCTAssertThrowsError(
            try hardware.configureCaptureSession(
                AVCaptureSession(),
                configuration: CameraCaptureGraphConfiguration(
                    recording: makeConfiguration(),
                    orientation: .landscapeRight,
                    zoom: 1
                ),
                videoOutput: AVCaptureVideoDataOutput(),
                audioOutput: AVCaptureAudioDataOutput()
            )
        )

        XCTAssertEqual(capture.removedOutputs, [.video])
        XCTAssertEqual(capture.removedInputs, ["audio-input", "video-input"])
        XCTAssertEqual(capture.order.suffix(4), [
            "remove-video-output", "remove-audio-input", "remove-video-input", "commit",
        ])
        XCTAssertEqual(videoDevice.unlockCount, 1)
    }

    func testProductionGraphAppliesExactHardwareEffectsAndReinstallsDelegatesOnRebuild() async throws {
        let rear = CameraMicrophoneCandidate(
            id: "rear",
            isBuiltIn: true,
            isDefaultBuiltIn: false,
            orientation: .back
        )
        let fallback = CameraMicrophoneCandidate(
            id: "default",
            isBuiltIn: true,
            isDefaultBuiltIn: true,
            orientation: .front
        )
        let hardware = CameraCaptureHardwareProbe(microphones: [fallback, rear])
        let graph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-hardware.mov") },
            encoderWarmup: successfulEncoderWarmup(),
            hardware: hardware
        )
        let configuration = CameraCaptureGraphConfiguration(
            recording: makeConfiguration(mode: .hevc1080p60CBR),
            orientation: .landscapeLeft,
            zoom: 2
        )

        try await graph.activate(configuration: configuration)
        try await graph.rebuild(configuration: configuration)

        XCTAssertEqual(hardware.audioConfigurations, [configuration.audio, configuration.audio])
        XCTAssertEqual(hardware.selectedMicrophones, [rear, rear])
        XCTAssertEqual(hardware.captureConfigurations.count, 2)
        for request in hardware.captureConfigurations {
            XCTAssertEqual(request.recording.captureFormat.width, 1_920)
            XCTAssertEqual(request.recording.captureFormat.height, 1_080)
            XCTAssertEqual(
                request.recording.captureFormat.mediaSubtype,
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            )
            XCTAssertEqual(request.video.device, .rearBuiltInWideAngle)
            XCTAssertEqual(request.video.minimumFrameDuration, CMTime(value: 1, timescale: 60))
            XCTAssertEqual(request.video.maximumFrameDuration, CMTime(value: 1, timescale: 60))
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
            XCTAssertEqual(request.zoom, 2)
        }
        XCTAssertEqual(hardware.delegateInstallations, [true, true])
        XCTAssertEqual(hardware.deactivationNotifications, [true])

        await graph.cleanup()
        XCTAssertEqual(hardware.deactivationNotifications, [true, true])
        XCTAssertNil(graph.videoOutput.sampleBufferCallbackQueue)
        XCTAssertNil(graph.audioOutput.sampleBufferCallbackQueue)
    }

    func testProductionGraphMicrophoneSelectionFallsBackOnlyToDefaultBuiltIn() async throws {
        let external = CameraMicrophoneCandidate(
            id: "external",
            isBuiltIn: false,
            isDefaultBuiltIn: false,
            orientation: .unspecified
        )
        let fallback = CameraMicrophoneCandidate(
            id: "default",
            isBuiltIn: true,
            isDefaultBuiltIn: true,
            orientation: .front
        )
        let hardware = CameraCaptureHardwareProbe(microphones: [external, fallback])
        let graph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-mic.mov") },
            encoderWarmup: successfulEncoderWarmup(),
            hardware: hardware
        )

        try await graph.activate(
            configuration: CameraCaptureGraphConfiguration(
                recording: makeConfiguration(),
                orientation: .landscapeRight,
                zoom: 1
            )
        )

        XCTAssertEqual(hardware.selectedMicrophones, [fallback])
        await graph.cleanup()
    }

    func testProductionGraphRouteChangeReselectsRearBuiltInBeforeReportingLoss() async throws {
        let rear = CameraMicrophoneCandidate(
            id: "rear",
            isBuiltIn: true,
            isDefaultBuiltIn: false,
            orientation: .back
        )
        let notificationCenter = NotificationCenter()
        let audioSession = AVAudioSession.sharedInstance()
        let hardware = CameraCaptureHardwareProbe(microphones: [rear])
        let graph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-route.mov") },
            audioSession: audioSession,
            notificationCenter: notificationCenter,
            encoderWarmup: successfulEncoderWarmup(),
            hardware: hardware
        )
        var events: [CameraCaptureGraphEvent] = []
        graph.eventHandler = { events.append($0) }
        try await graph.activate(
            configuration: CameraCaptureGraphConfiguration(
                recording: makeConfiguration(),
                orientation: .landscapeRight,
                zoom: 1
            )
        )

        notificationCenter.post(
            name: AVAudioSession.routeChangeNotification,
            object: audioSession
        )

        XCTAssertEqual(hardware.selectedMicrophones, [rear, rear])
        XCTAssertFalse(events.contains(.microphoneRouteLost))
        await graph.cleanup()
    }

    func testProductionGraphRouteChangeReportsLossWhenBuiltInReselectionFails() async throws {
        let rear = CameraMicrophoneCandidate(
            id: "rear",
            isBuiltIn: true,
            isDefaultBuiltIn: false,
            orientation: .back
        )
        let notificationCenter = NotificationCenter()
        let audioSession = AVAudioSession.sharedInstance()
        let hardware = CameraCaptureHardwareProbe(microphones: [rear])
        let graph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-route-failure.mov") },
            audioSession: audioSession,
            notificationCenter: notificationCenter,
            encoderWarmup: successfulEncoderWarmup(),
            hardware: hardware
        )
        var events: [CameraCaptureGraphEvent] = []
        graph.eventHandler = { events.append($0) }
        try await graph.activate(
            configuration: CameraCaptureGraphConfiguration(
                recording: makeConfiguration(),
                orientation: .landscapeRight,
                zoom: 1
            )
        )
        hardware.failNextMicrophoneSelection()

        notificationCenter.post(
            name: AVAudioSession.routeChangeNotification,
            object: audioSession
        )

        XCTAssertEqual(Array(events.suffix(1)), [.microphoneRouteLost])
        await graph.cleanup()
    }

    func testAudioRoutePolicyReportsLossOnlyWhenCurrentRouteHasNoBuiltInMicrophone() {
        XCTAssertFalse(
            CameraAudioRoutePolicy.hasLostBuiltInMicrophone(
                currentInputPortTypes: [.builtInMic]
            )
        )
        XCTAssertTrue(
            CameraAudioRoutePolicy.hasLostBuiltInMicrophone(
                currentInputPortTypes: [.headsetMic]
            )
        )
        XCTAssertTrue(
            CameraAudioRoutePolicy.hasLostBuiltInMicrophone(currentInputPortTypes: [])
        )
    }

    func testProductionGraphCleansEveryPartialHardwareActivationFailure() async {
        for failure in CameraCaptureHardwareProbe.FailurePoint.allCases {
            let hardware = CameraCaptureHardwareProbe(
                microphones: [
                    CameraMicrophoneCandidate(
                        id: "default",
                        isBuiltIn: true,
                        isDefaultBuiltIn: true,
                        orientation: .front
                    ),
                ],
                failurePoint: failure
            )
            let graph = CameraCaptureGraph(
                outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-failure.mov") },
                encoderWarmup: successfulEncoderWarmup(),
                hardware: hardware
            )
            let service = CameraCaptureService(graph: graph)

            do {
                try await service.prepare(
                    configuration: makeConfiguration(),
                    orientation: .landscapeRight
                )
                XCTFail("Expected \(failure) to fail")
            } catch {
                XCTAssertEqual(error as? CameraCaptureError, .cameraUnavailable)
            }

            XCTAssertEqual(hardware.deactivationNotifications, [true])
            XCTAssertNil(graph.videoOutput.sampleBufferCallbackQueue)
            XCTAssertNil(graph.audioOutput.sampleBufferCallbackQueue)
        }
    }

    func testEncoderReadyRequiresPreparedTemporaryHEVCSessionWithExactProperties() throws {
        let configuration = makeConfiguration()
        let successfulSession = CameraEncoderWarmupSessionProbe()
        let successfulFactory = CameraEncoderWarmupFactoryProbe(
            session: successfulSession
        )
        let successfulGraph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-warmup.mov") },
            encoderWarmup: CameraCaptureEncoderWarmup(
                sessionFactory: { request in successfulFactory.makeSession(request) }
            )
        )
        var successfulEvents: [CameraCaptureGraphEvent] = []
        successfulGraph.eventHandler = { successfulEvents.append($0) }

        try successfulGraph.prepareEncoder(configuration: configuration)

        let request = try XCTUnwrap(successfulFactory.request)
        XCTAssertEqual(request.width, configuration.captureFormat.width)
        XCTAssertEqual(request.height, configuration.captureFormat.height)
        XCTAssertEqual(request.codecType, kCMVideoCodecType_HEVC)
        XCTAssertEqual(
            request.imageBufferMediaSubtype,
            configuration.captureFormat.mediaSubtype
        )
        XCTAssertEqual(
            successfulSession.properties.map(\.0),
            configuration.videoEncoderProperties.map(\.0)
        )
        XCTAssertEqual(
            successfulSession.properties.map(\.1),
            configuration.videoEncoderProperties.map(\.1)
        )
        XCTAssertEqual(successfulSession.prepareCount, 1)
        XCTAssertEqual(successfulSession.invalidateCount, 1)
        XCTAssertEqual(successfulEvents, [.encoderReady])

        let failedSession = CameraEncoderWarmupSessionProbe(prepareStatus: -1)
        let failedGraph = CameraCaptureGraph(
            outputURLForDraft: { _ in URL(fileURLWithPath: "/tmp/camera-warmup-failed.mov") },
            encoderWarmup: CameraCaptureEncoderWarmup(
                sessionFactory: { request in
                    CameraEncoderWarmupFactoryProbe(
                        session: failedSession
                    ).makeSession(request)
                }
            )
        )
        var failedEvents: [CameraCaptureGraphEvent] = []
        failedGraph.eventHandler = { failedEvents.append($0) }

        XCTAssertThrowsError(try failedGraph.prepareEncoder(configuration: configuration))
        XCTAssertEqual(failedSession.prepareCount, 1)
        XCTAssertEqual(failedSession.invalidateCount, 1)
        XCTAssertTrue(failedEvents.isEmpty)
    }

    func testSamplePipelineConvertsHostTimeAndEmitsExactCommonStartAfterBothTracksAppend() async throws {
        let converter = CameraHostTimeConverterProbe(offset: time(90))
        let writer = CameraSampleWriterProbe()
        let events = CameraGraphEventProbe()
        let allEventsDelivered = expectation(description: "all graph events delivered")
        allEventsDelivered.expectedFulfillmentCount = 5
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: CameraCaptureHostTimeConverter { sourceTime, _ in
                converter.convert(sourceTime)
            },
            writerFactory: { _, _ in writer.makeWriter() }
        )
        pipeline.setEventHandler { event in
            events.append(event)
            allEventsDelivered.fulfill()
        }
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-retiming.mov"),
            configuration: makeConfiguration(),
            createdAt: Date(timeIntervalSince1970: 100)
        )

        XCTAssertNil(
            pipeline.process(
                try makeCameraSampleBuffer(
                    presentationTime: time(10),
                    decodeTime: time(9.95),
                    duration: time(1.0 / 60.0)
                ),
                track: .video
            )
        )
        let audio = try XCTUnwrap(
            pipeline.process(
                try makeCameraSampleBuffer(
                    presentationTime: time(10.25),
                    decodeTime: .invalid,
                    duration: time(0.01)
                ),
                track: .audio
            )
        )
        let video = try XCTUnwrap(
            pipeline.process(
                try makeCameraSampleBuffer(
                    presentationTime: time(10.25),
                    decodeTime: time(10.2),
                    duration: time(1.0 / 60.0)
                ),
                track: .video
            )
        )
        await fulfillment(of: [allEventsDelivered], timeout: 1)

        XCTAssertEqual(writer.startSessionTime, .zero)
        XCTAssertEqual(writer.videoSamples.count, 1)
        XCTAssertEqual(writer.audioSamples.count, 1)
        XCTAssertEqual(
            CMSampleBufferGetPresentationTimeStamp(try XCTUnwrap(writer.videoSamples.first)),
            CMTime(value: 0, timescale: 600)
        )
        XCTAssertEqual(
            CMSampleBufferGetDecodeTimeStamp(try XCTUnwrap(writer.videoSamples.first)),
            CMTime(value: -30, timescale: 600)
        )
        XCTAssertEqual(
            CMSampleBufferGetPresentationTimeStamp(try XCTUnwrap(writer.audioSamples.first)),
            CMTime(value: 0, timescale: 48_000)
        )
        XCTAssertFalse(CMSampleBufferGetDecodeTimeStamp(try XCTUnwrap(writer.audioSamples.first)).isValid)
        XCTAssertEqual(audio.capturedHostTime, time(100.25))
        XCTAssertEqual(video.capturedHostTime, time(100.25))
        XCTAssertEqual(converter.sourceTimes, [time(10), time(10.25), time(10.25)])
        XCTAssertEqual(
            events.values,
            [
                .previewFrame,
                .microphoneWarm,
                .audioTrackStarted,
                .videoTrackStarted,
                .recordingStarted(time(100.25)),
            ]
        )
    }

    func testSamplePipelineEnforcesThreeSecondStartupWindow() async throws {
        let successWriter = CameraSampleWriterProbe()
        let successPipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in successWriter.makeWriter() }
        )
        try successPipeline.resetForActivation(masterClock: nil)
        try successPipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-startup-exact.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )

        XCTAssertNil(
            successPipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(40)),
                track: .video
            )
        )
        XCTAssertNotNil(
            successPipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(43)),
                track: .audio
            )
        )

        let failureWriter = CameraSampleWriterProbe()
        let events = CameraGraphEventProbe()
        let failurePipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in failureWriter.makeWriter() }
        )
        failurePipeline.setEventHandler { event in events.append(event) }
        try failurePipeline.resetForActivation(masterClock: nil)
        try failurePipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-startup-timeout.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )

        XCTAssertNil(
            failurePipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(50)),
                track: .video
            )
        )
        XCTAssertNil(
            failurePipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(53.001)),
                track: .video
            )
        )
        for _ in 0..<100 where events.values.count < 2 { await Task.yield() }

        XCTAssertEqual(
            events.values,
            [
                .previewFrame,
                .terminal(RecordingTerminalEvent(reason: .startupFailure)),
            ]
        )
        XCTAssertTrue(events.deliveryWasOnMainThread)
        XCTAssertTrue(failureWriter.videoSamples.isEmpty)
        XCTAssertTrue(failureWriter.audioSamples.isEmpty)
    }

    func testSamplePipelineArbitratesCommonStartAndWriterFailureBeforeMainActorDelivery() async throws {
        let writer = CameraSampleWriterProbe()
        let events = CameraGraphEventProbe()
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        pipeline.setEventHandler { events.append($0) }
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-boundary-arbitration.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )

        XCTAssertNil(
            pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(10)),
                track: .video
            )
        )
        XCTAssertNotNil(
            pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(10.25)),
                track: .audio
            )
        )
        XCTAssertNotNil(
            pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(10.25)),
                track: .video
            )
        )
        writer.failNextVideoAppend()
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10.5)),
            track: .video
        )

        let stateBeforeMainActorDelivery = pipeline.recordingBoundaryState
        let userStopWinner = pipeline.acceptTerminalEvent(
            RecordingTerminalEvent(reason: .userStop)
        )

        XCTAssertEqual(stateBeforeMainActorDelivery.commonStartHostTime, time(10.25))
        XCTAssertEqual(
            stateBeforeMainActorDelivery.terminalEvent,
            RecordingTerminalEvent(reason: .writerFailure)
        )
        XCTAssertEqual(userStopWinner.reason, .writerFailure)

        for _ in 0..<100 where !events.values.contains(
            .terminal(RecordingTerminalEvent(reason: .writerFailure))
        ) {
            await Task.yield()
        }
        XCTAssertTrue(events.values.contains(.recordingStarted(time(10.25))))
        XCTAssertTrue(
            events.values.contains(.terminal(RecordingTerminalEvent(reason: .writerFailure)))
        )
        pipeline.discard(boundary: time(11))
    }

    func testSamplePipelineUserStopRejectsPreCommonTapAndPublishesPostCommonBoundary() throws {
        let writer = CameraSampleWriterProbe()
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-user-stop-boundary.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )

        let early = pipeline.requestUserStop(boundary: time(10))
        XCTAssertNil(early.boundaryState.commonStartHostTime)
        XCTAssertNil(early.boundaryState.terminalEvent)
        XCTAssertNil(early.finalizationHandle)
        XCTAssertNil(pipeline.publishedStopBoundary)

        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10.25)),
            track: .audio
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10.25)),
            track: .video
        )
        let boundary = time(11)
        let accepted = pipeline.requestUserStop(boundary: boundary)

        XCTAssertEqual(accepted.boundaryState.commonStartHostTime, time(10.25))
        XCTAssertEqual(
            accepted.boundaryState.terminalEvent,
            RecordingTerminalEvent(reason: .userStop)
        )
        XCTAssertNotNil(accepted.finalizationHandle)
        XCTAssertEqual(pipeline.publishedStopBoundary, boundary)
    }

    func testClearingFailedCloseDiscardPreservesCommonStartAndAllowsUserStop() throws {
        let writer = CameraSampleWriterProbe()
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-discard-rollback.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10.25)),
            track: .audio
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10.25)),
            track: .video
        )
        let closeDiscard = RecordingTerminalEvent(reason: .closeDiscard)
        XCTAssertEqual(pipeline.resolveTerminalEvent(closeDiscard).terminalEvent, closeDiscard)

        pipeline.clearTerminalEvent(closeDiscard)
        let result = pipeline.requestUserStop(boundary: time(11))

        XCTAssertEqual(result.boundaryState.commonStartHostTime, time(10.25))
        XCTAssertEqual(
            result.boundaryState.terminalEvent,
            RecordingTerminalEvent(reason: .userStop)
        )
        XCTAssertNotNil(result.finalizationHandle)
    }

    func testUserStopPublishesTapBoundaryBeforeWaitingForBlockedSampleQueue() async throws {
        let admission = BlockingSampleAdmissionProbe()
        let writer = CameraSampleWriterProbe(finishesImmediately: false)
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() },
            beforeAppendAdmissionCheck: { admission.pauseIfArmed() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-user-stop-queue-race.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .audio
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        admission.arm()
        let sample = CameraTestSampleBuffer(
            value: try makeCameraSampleBuffer(presentationTime: time(3))
        )
        let processing = Task.detached {
            pipeline.process(sample.value, track: .video)
        }
        for _ in 0..<200 where !admission.wasReached { await Task.yield() }
        XCTAssertTrue(admission.wasReached)

        let boundary = time(2)
        let stopping = Task.detached {
            pipeline.requestUserStop(boundary: boundary)
        }
        let userStop = RecordingTerminalEvent(reason: .userStop)
        for _ in 0..<200 where pipeline.recordingBoundaryState.terminalEvent != userStop {
            await Task.yield()
        }

        XCTAssertEqual(pipeline.recordingBoundaryState.terminalEvent, userStop)
        XCTAssertEqual(pipeline.publishedStopBoundary, boundary)
        admission.release()

        let processed = await processing.value
        XCTAssertNil(processed)
        let result = await stopping.value
        let handle = try XCTUnwrap(result.finalizationHandle)
        XCTAssertEqual(writer.videoSamples.count, 1)
        XCTAssertEqual(writer.audioSamples.count, 1)
        for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }
        writer.completeSuccessfully()
        _ = try await handle.value()
    }

    func testSamplePipelineStartupDeadlineExpiresWithoutAnotherSample() async throws {
        let sleeper = CameraCaptureStartupSleeper()
        let writer = CameraSampleWriterProbe()
        let events = CameraGraphEventProbe()
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() },
            startupSleep: { duration in try await sleeper.sleep(duration) }
        )
        pipeline.setEventHandler { events.append($0) }
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-no-sample-timeout.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        await sleeper.waitUntilScheduled()

        let durations = await sleeper.scheduledDurations()
        XCTAssertEqual(durations, [.seconds(3)])
        await sleeper.expire()
        for _ in 0..<100 where events.values.isEmpty { await Task.yield() }

        XCTAssertEqual(
            pipeline.recordingBoundaryState.terminalEvent,
            RecordingTerminalEvent(reason: .startupFailure)
        )
        XCTAssertEqual(
            events.values,
            [.terminal(RecordingTerminalEvent(reason: .startupFailure))]
        )
        XCTAssertTrue(writer.videoSamples.isEmpty)
        XCTAssertTrue(writer.audioSamples.isEmpty)
        pipeline.discard(boundary: time(4))
    }

    func testSamplePipelineCancelsStartupDeadlineOnCommonStartStopDiscardAndReset() async throws {
        let commonStartSleeper = CameraCaptureStartupSleeper()
        let commonStartPipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in CameraSampleWriterProbe().makeWriter() },
            startupSleep: { duration in try await commonStartSleeper.sleep(duration) }
        )
        try commonStartPipeline.resetForActivation(masterClock: nil)
        try commonStartPipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-common-start-cancel.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        await commonStartSleeper.waitUntilScheduled()
        _ = commonStartPipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = commonStartPipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .audio
        )
        _ = commonStartPipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        await commonStartSleeper.waitUntilCancelled()

        let stopSleeper = CameraCaptureStartupSleeper()
        let stopPipeline = CameraCaptureSamplePipeline(
            writerFactory: { _, _ in CameraSampleWriterProbe().makeWriter() },
            startupSleep: { duration in try await stopSleeper.sleep(duration) }
        )
        try stopPipeline.resetForActivation(masterClock: nil)
        try stopPipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-stop-cancel.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        await stopSleeper.waitUntilScheduled()
        XCTAssertNotNil(stopPipeline.requestStop(boundary: time(1)))
        await stopSleeper.waitUntilCancelled()

        let discardSleeper = CameraCaptureStartupSleeper()
        let discardPipeline = CameraCaptureSamplePipeline(
            writerFactory: { _, _ in CameraSampleWriterProbe().makeWriter() },
            startupSleep: { duration in try await discardSleeper.sleep(duration) }
        )
        try discardPipeline.resetForActivation(masterClock: nil)
        try discardPipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-discard-cancel.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        await discardSleeper.waitUntilScheduled()
        discardPipeline.discard(boundary: time(1))
        await discardSleeper.waitUntilCancelled()

        let resetSleeper = CameraCaptureStartupSleeper()
        let resetPipeline = CameraCaptureSamplePipeline(
            writerFactory: { _, _ in CameraSampleWriterProbe().makeWriter() },
            startupSleep: { duration in try await resetSleeper.sleep(duration) }
        )
        try resetPipeline.resetForActivation(masterClock: nil)
        try resetPipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-reset-cancel.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        await resetSleeper.waitUntilScheduled()
        try resetPipeline.resetForActivation(masterClock: nil)
        await resetSleeper.waitUntilCancelled()

        XCTAssertNil(commonStartPipeline.recordingBoundaryState.terminalEvent)
        let commonStartCancellations = await commonStartSleeper.cancellationCount()
        let stopCancellations = await stopSleeper.cancellationCount()
        let discardCancellations = await discardSleeper.cancellationCount()
        let resetCancellations = await resetSleeper.cancellationCount()
        XCTAssertEqual(commonStartCancellations, 1)
        XCTAssertEqual(stopCancellations, 1)
        XCTAssertEqual(discardCancellations, 1)
        XCTAssertEqual(resetCancellations, 1)
        commonStartPipeline.discard(boundary: time(2))
    }

    func testSamplePipelineDropsQueuedReadinessFromPreviousActivationGeneration() async throws {
        let events = CameraGraphEventProbe()
        let pipeline = CameraCaptureSamplePipeline(hostTimeConverter: .identity)
        pipeline.setEventHandler { events.append($0) }
        try pipeline.resetForActivation(masterClock: nil)

        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .audio
        )
        try pipeline.resetForActivation(masterClock: nil)
        for _ in 0..<20 { await Task.yield() }

        XCTAssertTrue(events.values.isEmpty)

        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(2)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(2)),
            track: .audio
        )
        for _ in 0..<100 where events.values.count < 2 { await Task.yield() }

        XCTAssertEqual(events.values, [.previewFrame, .microphoneWarm])
    }

    func testSamplePipelineRejectsOldSourceSamplesAfterRebuildInvalidationUntilNewActivation() async throws {
        let events = CameraGraphEventProbe()
        let pipeline = CameraCaptureSamplePipeline(hostTimeConverter: .identity)
        pipeline.setEventHandler { events.append($0) }
        try pipeline.resetForActivation(masterClock: nil)

        pipeline.invalidateReadinessGeneration()
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .audio
        )
        for _ in 0..<20 { await Task.yield() }

        XCTAssertTrue(events.values.isEmpty)

        try pipeline.resetForActivation(masterClock: nil)
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(2)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(2)),
            track: .audio
        )
        for _ in 0..<100 where events.values.count < 2 { await Task.yield() }

        XCTAssertEqual(events.values, [.previewFrame, .microphoneWarm])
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
        XCTAssertFalse(service.isReady)

        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertTrue(service.isReady)
        XCTAssertEqual(events, [.rebuilding, .recovered])

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(events, [.rebuilding, .recovered, .cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testSecondResetDuringSuspendedRebuildCancelsAndBecomesUnavailableOnce() async throws {
        let graph = FakeCameraCaptureGraph()
        graph.waitForRebuildCancellation = true
        let rebuildStarted = expectation(description: "rebuild started")
        let rebuildCancelled = expectation(description: "rebuild cancelled")
        graph.onRebuildStarted = { rebuildStarted.fulfill() }
        graph.onRebuildCancelled = { rebuildCancelled.fulfill() }
        let reservationReleaseProbe = CounterProbe()
        let service = try await makeReadyService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.mediaServicesReset)
        await fulfillment(of: [rebuildStarted], timeout: 1)
        graph.emit(.mediaServicesReset)
        await fulfillment(of: [rebuildCancelled], timeout: 1)
        for _ in 0..<100 where graph.cleanupCount == 0 || service.isReady {
            await Task.yield()
        }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(graph.rebuildCancellationCount, 1)
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertEqual(reservationReleaseProbe.count, 0)
        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertFalse(service.isReady)
    }

    func testRebuildClearsReadinessReportsRebuildingPreservesZoomAndAwaitsFreshSignals() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        try service.setZoom(2)
        graph.suspendRebuild = true
        let rebuildStarted = expectation(description: "rebuild started")
        graph.onRebuildStarted = { rebuildStarted.fulfill() }
        var events: [CameraCaptureRuntimeEvent] = []
        var readinessWhenRebuildingWasReported: Bool?
        service.runtimeEventHandler = { event in
            events.append(event)
            if event == .rebuilding {
                readinessWhenRebuildingWasReported = service.isReady
            }
        }
        let rebuild = Task {
            try await service.rebuildOnce()
        }

        await fulfillment(of: [rebuildStarted], timeout: 1)

        XCTAssertEqual(events, [.rebuilding])
        XCTAssertEqual(readinessWhenRebuildingWasReported, false)
        XCTAssertFalse(service.isReady)
        XCTAssertEqual(graph.rebuiltConfigurations.last?.zoom, 2)
        XCTAssertEqual(service.currentZoom, 2)

        graph.releaseRebuild()
        await Task.yield()
        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        XCTAssertFalse(service.isReady)

        graph.emit(.encoderReady)
        try await rebuild.value

        XCTAssertTrue(service.isReady)
        XCTAssertEqual(events, [.rebuilding, .recovered])
    }

    func testRebuildInvalidatesOldReadinessBeforeAsyncGraphWorkBegins() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        graph.suspendRebuild = true
        graph.queueGenerationBound(.previewFrame)
        graph.queueGenerationBound(.microphoneWarm)

        graph.emit(.mediaServicesReset)
        await graph.waitUntilRebuildStarted()
        graph.deliverGenerationBoundEvents()
        graph.releaseRebuild()
        graph.emit(.encoderReady)
        for _ in 0..<100 where graph.rebuildReturnCount == 0 { await Task.yield() }
        for _ in 0..<100 where events.contains(.recovered) == false { await Task.yield() }

        XCTAssertFalse(events.contains(.recovered))
        XCTAssertFalse(service.isReady)

        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        for _ in 0..<100 where !events.contains(.recovered) { await Task.yield() }

        XCTAssertTrue(events.contains(.recovered))
        XCTAssertTrue(service.isReady)
    }

    func testRebuildTimeoutCoversHungGraphAndCancelsAttempt() async throws {
        let graph = FakeCameraCaptureGraph()
        graph.waitForRebuildCancellation = true
        let rebuildStartedProbe = FlagProbe()
        graph.onRebuildStarted = { rebuildStartedProbe.mark() }
        let timingProbe = SequencedTimingProbe(
            timeoutCall: 2,
            timeoutGate: rebuildStartedProbe
        )
        let reservationReleaseProbe = CounterProbe()
        let service = try await makeReadyService(
            graph: graph,
            timing: .init(sleep: { duration in
                try await timingProbe.sleep(duration)
            }),
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        let rebuild = Task {
            try await service.rebuildOnce()
        }

        for _ in 0..<100 where timingProbe.callCount < 2 {
            await Task.yield()
        }
        guard timingProbe.callCount == 2 else {
            XCTFail("Five-second timeout did not start while rebuild was suspended")
            rebuild.cancel()
            _ = await rebuild.result
            return
        }

        let result = await rebuild.result

        guard case let .failure(error) = result else {
            XCTFail("Expected Camera rebuild to time out")
            return
        }
        XCTAssertEqual(error as? CameraCaptureError, .cameraUnavailable)
        XCTAssertEqual(timingProbe.durations, [.seconds(5), .seconds(5)])
        XCTAssertEqual(graph.rebuildCancellationCount, 1)
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertEqual(reservationReleaseProbe.count, 0)
        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertFalse(service.isReady)
    }

    func testFailedMediaServicesRebuildCleansUpAndBecomesUnavailable() async throws {
        let graph = FakeCameraCaptureGraph()
        graph.rebuildError = CameraCaptureError.cameraUnavailable
        let reservationReleaseProbe = CounterProbe()
        let service = try await makeReadyService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.mediaServicesReset)
        for _ in 0..<10 { await Task.yield() }

        XCTAssertEqual(graph.rebuiltConfigurations.count, 1)
        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertEqual(reservationReleaseProbe.count, 0)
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
        graph.emit(.recordingStarted(time(10)))

        graph.emit(.microphoneRouteLost)

        XCTAssertEqual(
            events,
            [
                .recordingStarted(time(10)),
                .terminal(RecordingTerminalEvent(reason: .microphoneLoss)),
            ]
        )
        XCTAssertEqual(graph.rebuiltConfigurations.count, 0)
    }

    func testBuiltInMicrophoneRouteLossIsTerminalBeforeTrueStart() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)

        graph.emit(.microphoneRouteLost)

        XCTAssertEqual(
            events,
            [.terminal(RecordingTerminalEvent(reason: .microphoneLoss))]
        )
        XCTAssertFalse(service.isRecording)
    }

    func testBuiltInMicrophoneRouteLossInPreviewBecomesUnavailableAndCleansUp() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.microphoneRouteLost)
        for _ in 0..<100 where graph.cleanupCount == 0 || service.isReady {
            await Task.yield()
        }

        XCTAssertEqual(events, [.cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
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
        recordingGraph.emit(.recordingStarted(time(10)))

        recordingGraph.emit(.captureFailed)

        XCTAssertEqual(
            recordingEvents,
            [
                .recordingStarted(time(10)),
                .terminal(RecordingTerminalEvent(reason: .runtimeError)),
            ]
        )
        XCTAssertEqual(recordingGraph.cleanupCount, 0)
    }

    func testRepeatedPreviewCaptureFailureEmitsUnavailableAndCleansUpOnce() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }

        graph.emit(.captureFailed)
        graph.emit(.captureFailed)
        for _ in 0..<100 where graph.cleanupCount == 0 || service.isReady {
            await Task.yield()
        }

        XCTAssertEqual(events, [.cameraUnavailable])
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertFalse(service.isReady)
    }

    func testCaptureFailureDuringSuspendedRebuildCancelsReadinessAndCleansUpOnce() async throws {
        let graph = FakeCameraCaptureGraph()
        graph.waitForRebuildCancellation = true
        let rebuildStarted = expectation(description: "rebuild started")
        let rebuildCancelled = expectation(description: "rebuild cancelled")
        graph.onRebuildStarted = { rebuildStarted.fulfill() }
        graph.onRebuildCancelled = { rebuildCancelled.fulfill() }
        let reservationReleaseProbe = CounterProbe()
        let service = try await makeReadyService(
            graph: graph,
            releaseCameraReservation: { reservationReleaseProbe.increment() }
        )
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        graph.emit(.mediaServicesReset)
        await fulfillment(of: [rebuildStarted], timeout: 1)

        graph.emit(.captureFailed)
        await fulfillment(of: [rebuildCancelled], timeout: 1)
        for _ in 0..<100 where graph.cleanupCount == 0 || service.isReady {
            await Task.yield()
        }

        XCTAssertEqual(events, [.rebuilding, .cameraUnavailable])
        XCTAssertEqual(graph.rebuildCancellationCount, 1)
        XCTAssertEqual(graph.cleanupCount, 1)
        XCTAssertEqual(reservationReleaseProbe.count, 0)
        XCTAssertFalse(service.isReady)
    }

    func testMediaServicesResetDuringRecordingIsTerminalWithoutRebuild() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        var events: [CameraCaptureRuntimeEvent] = []
        service.runtimeEventHandler = { events.append($0) }
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)
        graph.emit(.audioTrackStarted)
        graph.emit(.recordingStarted(time(10)))

        graph.emit(.mediaServicesReset)

        XCTAssertEqual(
            events,
            [
                .recordingStarted(time(10)),
                .terminal(RecordingTerminalEvent(reason: .mediaServicesReset)),
            ]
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

        graph.emit(.previewFrame)
        graph.emit(.microphoneWarm)
        graph.emit(.encoderReady)
        for _ in 0..<10 { await Task.yield() }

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

    func testStopIsIgnoredUntilBothTracksHaveStarted() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        try service.startRecording(draft: makeDraft())
        graph.emit(.videoTrackStarted)
        let stop: (CMTime) -> RecordingFinalizationHandle? = service.stop(boundary:)
        let boundary = CMTime(value: 90, timescale: 60)

        let handle = stop(boundary)

        XCTAssertNil(handle)
        XCTAssertTrue(graph.stopBoundaries.isEmpty)
        XCTAssertFalse(service.isRecording)
    }

    func testStopUsesCaptureBoundaryCommonStartBeforeRuntimeDelivery() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        try service.startRecording(draft: makeDraft())
        graph.establishCommonStart(at: time(10.25))

        let handle = service.stop(boundary: time(11))

        XCTAssertNotNil(handle)
        XCTAssertEqual(graph.stopBoundaries, [time(11)])
        XCTAssertFalse(service.isRecording)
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
        graph.emit(.recordingStarted(time(10)))

        service.beginZoomGesture()
        try service.updateZoomGesture(scale: 1.5)
        service.endZoomGesture()
        let boundary = CMTime(value: 90, timescale: 60)

        let handle = try XCTUnwrap(service.stop(boundary: boundary))

        XCTAssertEqual(graph.stopBoundaries, [boundary])
        XCTAssertFalse(handle.isCompleted)
        XCTAssertEqual(service.currentZoom, 2)
        XCTAssertEqual(graph.zoomValues, [2])
        XCTAssertFalse(service.isRecording)
    }

    func testSuccessfulStopRequiresNewPrepareBeforeAnotherStart() async throws {
        let graph = FakeCameraCaptureGraph()
        let service = try await makeReadyService(graph: graph)
        let draft = makeDraft()
        try service.startRecording(draft: draft)
        graph.emit(.videoTrackStarted)
        graph.emit(.audioTrackStarted)
        graph.emit(.recordingStarted(time(10)))
        _ = try XCTUnwrap(
            service.stop(boundary: CMTime(value: 90, timescale: 60))
        )

        XCTAssertFalse(service.isReady)
        try service.startRecording(draft: draft)
        XCTAssertEqual(graph.startedDrafts, [draft])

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
        try service.startRecording(draft: draft)

        XCTAssertTrue(service.isReady)
        XCTAssertEqual(graph.startedDrafts, [draft, draft])
    }

    func testSamplePipelineStopTransfersHandleAfterAcceptedVideoFlush() async throws {
        let writer = CameraSampleWriterProbe(finishesImmediately: false)
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-stop-flush.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .audio
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(1)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(2)),
            track: .video
        )
        let boundary = time(2)

        let handle = try XCTUnwrap(pipeline.requestStop(boundary: boundary))
        XCTAssertNil(
            pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(2.001)),
                track: .video
            )
        )
        for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }

        XCTAssertFalse(handle.isCompleted)
        XCTAssertEqual(writer.videoSamples.count, 2)
        XCTAssertEqual(writer.audioSamples.count, 1)
        XCTAssertEqual(writer.events.suffix(3), ["finish-video", "finish-audio", "finish-writing"])

        writer.completeSuccessfully()
        let outcome = try await handle.value()
        XCTAssertEqual(outcome.boundary, boundary)
    }

    func testStopBoundaryRejectsVideoAndAudioAlreadyInFlightBeforeQueueDrain() async throws {
        for blockedTrack in [RecordingMediaTrack.video, .audio] {
            let admission = BlockingSampleAdmissionProbe()
            let writer = CameraSampleWriterProbe(finishesImmediately: false)
            let pipeline = CameraCaptureSamplePipeline(
                hostTimeConverter: .identity,
                writerFactory: { _, _ in writer.makeWriter() },
                beforeAppendAdmissionCheck: { admission.pauseIfArmed() }
            )
            try pipeline.resetForActivation(masterClock: nil)
            try pipeline.startRecording(
                outputURL: URL(fileURLWithPath: "/tmp/camera-stop-race.mov"),
                configuration: makeConfiguration(),
                createdAt: Date()
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .video
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .audio
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .video
            )
            admission.arm()
            let sample = CameraTestSampleBuffer(
                value: try makeCameraSampleBuffer(presentationTime: time(3))
            )
            let processing = Task.detached {
                pipeline.process(sample.value, track: blockedTrack)
            }
            for _ in 0..<100 where !admission.wasReached { await Task.yield() }
            XCTAssertTrue(admission.wasReached)

            let boundary = time(2)
            let stopping = Task.detached {
                pipeline.requestStop(boundary: boundary)
            }
            for _ in 0..<100 where pipeline.publishedStopBoundary != boundary {
                await Task.yield()
            }
            XCTAssertEqual(pipeline.publishedStopBoundary, boundary)
            admission.release()

            let processed = await processing.value
            let stoppedHandle = await stopping.value
            XCTAssertNil(processed)
            let handle = try XCTUnwrap(stoppedHandle)
            XCTAssertEqual(writer.videoSamples.count, 1)
            XCTAssertEqual(writer.audioSamples.count, 1)
            for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }
            writer.completeSuccessfully()
            _ = try await handle.value()
        }
    }

    func testWriterRechecksBoundaryAfterPipelineDecisionBeforeActualAppend() async throws {
        for blockedTrack in [RecordingMediaTrack.video, .audio] {
            let appendPause = BlockingSampleAdmissionProbe()
            let writer = CameraSampleWriterProbe(finishesImmediately: false)
            let pipeline = CameraCaptureSamplePipeline(
                hostTimeConverter: .identity,
                writerFactory: { _, _ in writer.makeWriter() },
                beforeWriterAppend: { appendPause.pauseIfArmed() }
            )
            try pipeline.resetForActivation(masterClock: nil)
            try pipeline.startRecording(
                outputURL: URL(fileURLWithPath: "/tmp/camera-writer-stop-race.mov"),
                configuration: makeConfiguration(),
                createdAt: Date()
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .video
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .audio
            )
            _ = pipeline.process(
                try makeCameraSampleBuffer(presentationTime: time(1)),
                track: .video
            )
            appendPause.arm()
            let sample = CameraTestSampleBuffer(
                value: try makeCameraSampleBuffer(presentationTime: time(3))
            )
            let processing = Task.detached {
                pipeline.process(sample.value, track: blockedTrack)
            }
            for _ in 0..<100 where !appendPause.wasReached { await Task.yield() }
            XCTAssertTrue(appendPause.wasReached)

            let boundary = time(2)
            let stopping = Task.detached {
                pipeline.requestStop(boundary: boundary)
            }
            for _ in 0..<100 where pipeline.publishedStopBoundary != boundary {
                await Task.yield()
            }
            XCTAssertEqual(pipeline.publishedStopBoundary, boundary)
            appendPause.release()

            let processed = await processing.value
            let stoppedHandle = await stopping.value
            XCTAssertEqual(processed?.appendResult, .rejected)
            let handle = try XCTUnwrap(stoppedHandle)
            XCTAssertEqual(writer.videoSamples.count, 1)
            XCTAssertEqual(writer.audioSamples.count, 1)
            for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }
            writer.completeSuccessfully()
            _ = try await handle.value()
        }
    }

    func testSamplePipelineClampsFinalSourceEndpointToTimelineStopDuration() async throws {
        let writer = CameraSampleWriterProbe(finishesImmediately: false)
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: URL(fileURLWithPath: "/tmp/camera-stop-source-limit.mov"),
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10)),
            track: .audio
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(10)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(12)),
            track: .video
        )
        _ = pipeline.process(
            try makeCameraSampleBuffer(presentationTime: time(12)),
            track: .audio
        )

        let handle = try XCTUnwrap(pipeline.requestStop(boundary: time(11)))
        for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }

        XCTAssertEqual(writer.endSessionTime, time(1))
        writer.completeSuccessfully()
        let outcome = try await handle.value()
        XCTAssertEqual(outcome.commonEndTime, time(1))
    }

    func testSamplePipelineProtectsFinalizingOutputAndRequiresActivationBeforeRestart() async throws {
        let writer = CameraSampleWriterProbe(finishesImmediately: false)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-finalizing-\(UUID().uuidString).mov")
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: outputURL,
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        try Data("pending".utf8).write(to: outputURL)
        let handle = try XCTUnwrap(pipeline.requestStop(boundary: time(10)))

        XCTAssertThrowsError(
            try pipeline.startRecording(
                outputURL: outputURL,
                configuration: makeConfiguration(),
                createdAt: Date()
            )
        )
        XCTAssertThrowsError(try pipeline.resetForActivation(masterClock: nil))
        XCTAssertEqual(try Data(contentsOf: outputURL), Data("pending".utf8))

        for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }
        writer.completeSuccessfully()
        _ = try await handle.value()
        XCTAssertThrowsError(
            try pipeline.startRecording(
                outputURL: outputURL,
                configuration: makeConfiguration(),
                createdAt: Date()
            )
        )

        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: outputURL,
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testSamplePipelineDiscardReservesOldURLButAllowsDifferentOutputImmediately() async throws {
        let discardedWriter = CameraSampleWriterProbe(finishesImmediately: false)
        let replacementWriter = CameraSampleWriterProbe(finishesImmediately: false)
        let discardedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-discard-old-\(UUID().uuidString).mov")
        let replacementURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-discard-new-\(UUID().uuidString).mov")
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { outputURL, _ in
                outputURL == discardedURL
                    ? discardedWriter.makeWriter()
                    : replacementWriter.makeWriter()
            }
        )
        try pipeline.resetForActivation(masterClock: nil)
        try pipeline.startRecording(
            outputURL: discardedURL,
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        try Data("discarded".utf8).write(to: discardedURL)

        pipeline.discard(boundary: time(5))

        XCTAssertThrowsError(
            try pipeline.startRecording(
                outputURL: discardedURL,
                configuration: makeConfiguration(),
                createdAt: Date()
            )
        )
        XCTAssertNoThrow(
            try pipeline.startRecording(
                outputURL: replacementURL,
                configuration: makeConfiguration(),
                createdAt: Date()
            )
        )
        try Data("replacement".utf8).write(to: replacementURL)

        for _ in 0..<100 where discardedWriter.finishWritingCallCount == 0 { await Task.yield() }
        discardedWriter.completeSuccessfully()
        for _ in 0..<100 where FileManager.default.fileExists(atPath: discardedURL.path) {
            await Task.yield()
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: discardedURL.path))
        XCTAssertEqual(try Data(contentsOf: replacementURL), Data("replacement".utf8))
        try? FileManager.default.removeItem(at: replacementURL)
    }

    func testServiceImmediatelyStartsDifferentDraftWhileDiscardFinalizationIsSuspended() async throws {
        let discardedWriter = CameraSampleWriterProbe(finishesImmediately: false)
        let replacementWriter = CameraSampleWriterProbe(finishesImmediately: false)
        let discardedDraft = makeDraft()
        let replacementDraft = RecordingDraft(
            sessionID: UUID(),
            ownerUserID: discardedDraft.ownerUserID,
            userSessionGeneration: discardedDraft.userSessionGeneration,
            startedAt: discardedDraft.startedAt.addingTimeInterval(1)
        )
        let discardedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-service-discard-old-\(UUID().uuidString).mov")
        let replacementURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-service-discard-new-\(UUID().uuidString).mov")
        let pipeline = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { outputURL, _ in
                outputURL == discardedURL
                    ? discardedWriter.makeWriter()
                    : replacementWriter.makeWriter()
            }
        )
        let graph = PipelineBackedCameraCaptureGraph(
            pipeline: pipeline,
            outputURLForDraft: { draft in
                draft.sessionID == discardedDraft.sessionID ? discardedURL : replacementURL
            }
        )
        let service = CameraCaptureService(graph: graph)
        try await service.prepare(
            configuration: makeConfiguration(),
            orientation: .landscapeRight
        )

        XCTAssertTrue(try service.startRecording(draft: discardedDraft))
        try Data("discarded".utf8).write(to: discardedURL)
        service.discard()

        XCTAssertTrue(service.isReady)
        XCTAssertTrue(try service.startRecording(draft: replacementDraft))
        XCTAssertEqual(graph.activationCount, 1)
        XCTAssertEqual(graph.rebuildCount, 0)
        try Data("replacement".utf8).write(to: replacementURL)

        for _ in 0..<100 where discardedWriter.finishWritingCallCount == 0 { await Task.yield() }
        discardedWriter.completeSuccessfully()
        for _ in 0..<100 where FileManager.default.fileExists(atPath: discardedURL.path) {
            await Task.yield()
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: discardedURL.path))
        XCTAssertEqual(try Data(contentsOf: replacementURL), Data("replacement".utf8))
        try? FileManager.default.removeItem(at: replacementURL)
    }

    func testDiscardDeletesOutputAfterPipelineDeallocatesDuringFinalization() async throws {
        let writer = CameraSampleWriterProbe(finishesImmediately: false)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("camera-discard-deallocated-\(UUID().uuidString).mov")
        var pipeline: CameraCaptureSamplePipeline? = CameraCaptureSamplePipeline(
            hostTimeConverter: .identity,
            writerFactory: { _, _ in writer.makeWriter() }
        )
        weak let weakPipeline = pipeline
        try pipeline?.resetForActivation(masterClock: nil)
        try pipeline?.startRecording(
            outputURL: outputURL,
            configuration: makeConfiguration(),
            createdAt: Date()
        )
        try Data("discard".utf8).write(to: outputURL)

        pipeline?.discard(boundary: time(5))
        for _ in 0..<100 where writer.finishWritingCallCount == 0 { await Task.yield() }
        pipeline = nil
        XCTAssertNil(weakPipeline)
        writer.completeSuccessfully()
        for _ in 0..<100 where FileManager.default.fileExists(atPath: outputURL.path) {
            await Task.yield()
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testGraphStopBeforeActiveWriterIsIgnored() {
        let graph = CameraCaptureGraph(outputURLForDraft: { _ in
            URL(fileURLWithPath: "/tmp/camera-no-writer.mov")
        })

        XCTAssertNil(graph.requestStop(boundary: time(1)))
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

    func testPreviewRotationFollowsLockedLandscapeOrientation() {
        XCTAssertEqual(
            CameraPreviewView.rotationAngle(
                for: RecordingLandscapeOrientation.landscapeLeft
            ),
            180
        )
        XCTAssertEqual(
            CameraPreviewView.rotationAngle(
                for: RecordingLandscapeOrientation.landscapeRight
            ),
            0
        )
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

    private func successfulEncoderWarmup() -> CameraCaptureEncoderWarmup {
        CameraCaptureEncoderWarmup { _ in
            (noErr, CameraEncoderWarmupSessionProbe())
        }
    }

    private func makeReadyService(
        graph: FakeCameraCaptureGraph,
        configuration: RecordingConfiguration? = nil,
        orientation: RecordingLandscapeOrientation = .landscapeRight,
        timing: CameraCaptureTiming? = nil,
        releaseCameraReservation: @escaping @MainActor @Sendable () -> Void = {}
    ) async throws -> CameraCaptureService {
        let service = CameraCaptureService(
            graph: graph,
            timing: timing ?? .init(sleep: { _ in
                try await Task.sleep(for: .seconds(60))
            }),
            releaseCameraReservation: releaseCameraReservation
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
    var recordingBoundaryState = RecordingCaptureBoundaryState()
    private(set) var cleanupCount = 0
    private(set) var startedDrafts: [RecordingDraft] = []
    private(set) var discardCount = 0
    private(set) var activatedConfigurations: [CameraCaptureGraphConfiguration] = []
    private(set) var rebuiltConfigurations: [CameraCaptureGraphConfiguration] = []
    private(set) var zoomValues: [CGFloat] = []
    private(set) var stopBoundaries: [CMTime] = []
    var rebuildError: (any Error)?
    var suspendActivation = false
    var waitForActivationCancellation = false
    var suspendRebuild = false
    var waitForRebuildCancellation = false
    var activationError: (any Error)?
    var onActivationStarted: (() -> Void)?
    var onRebuildStarted: (() -> Void)?
    var onRebuildCancelled: (() -> Void)?
    private(set) var activationCancellationCount = 0
    private(set) var rebuildCancellationCount = 0
    private(set) var rebuildReturnCount = 0
    private var readinessDeliveryGeneration = 0
    private var queuedGenerationEvents: [(Int, CameraCaptureGraphEvent)] = []
    private var rebuildStarted = false
    private var rebuildStartedWaiters: [CheckedContinuation<Void, Never>] = []
    private var activationContinuation: CheckedContinuation<Void, Never>?
    private var rebuildContinuation: CheckedContinuation<Void, Never>?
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
        if waitForActivationCancellation {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                if error is CancellationError {
                    activationCancellationCount += 1
                }
                throw error
            }
        }
        guard suspendActivation else { return }
        await withCheckedContinuation { continuation in
            activationContinuation = continuation
        }
    }
    func startRecording(draft: RecordingDraft) throws {
        startedDrafts.append(draft)
    }
    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle? {
        stopBoundaries.append(boundary)
        return stopWriter.requestStop(boundary: boundary)
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        if let accepted = recordingBoundaryState.terminalEvent { return accepted }
        recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: recordingBoundaryState.commonStartHostTime,
            terminalEvent: candidate
        )
        return candidate
    }

    func establishCommonStart(at hostTime: CMTime) {
        recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: hostTime,
            terminalEvent: recordingBoundaryState.terminalEvent
        )
    }
    func discard() {
        discardCount += 1
    }
    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws {
        defer { rebuildReturnCount += 1 }
        rebuiltConfigurations.append(configuration)
        rebuildStarted = true
        let waiters = rebuildStartedWaiters
        rebuildStartedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        onRebuildStarted?()
        if let rebuildError { throw rebuildError }
        if waitForRebuildCancellation {
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                if error is CancellationError {
                    rebuildCancellationCount += 1
                    onRebuildCancelled?()
                }
                throw error
            }
        }
        guard suspendRebuild else { return }
        await withCheckedContinuation { continuation in
            rebuildContinuation = continuation
        }
    }
    func invalidateReadinessGeneration() {
        readinessDeliveryGeneration += 1
    }
    func queueGenerationBound(_ event: CameraCaptureGraphEvent) {
        queuedGenerationEvents.append((readinessDeliveryGeneration, event))
    }
    func deliverGenerationBoundEvents() {
        let queued = queuedGenerationEvents
        queuedGenerationEvents.removeAll()
        for (generation, event) in queued where generation == readinessDeliveryGeneration {
            eventHandler?(event)
        }
    }
    func waitUntilRebuildStarted() async {
        if rebuildStarted { return }
        await withCheckedContinuation { rebuildStartedWaiters.append($0) }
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

    func releaseRebuild() {
        rebuildContinuation?.resume()
        rebuildContinuation = nil
    }
}

@MainActor
private final class PipelineBackedCameraCaptureGraph: CameraCaptureGraphing {
    var eventHandler: ((CameraCaptureGraphEvent) -> Void)?
    private(set) var activationCount = 0
    private(set) var rebuildCount = 0

    private let pipeline: CameraCaptureSamplePipeline
    private let outputURLForDraft: (RecordingDraft) -> URL
    private var configuration: CameraCaptureGraphConfiguration?

    init(
        pipeline: CameraCaptureSamplePipeline,
        outputURLForDraft: @escaping (RecordingDraft) -> URL
    ) {
        self.pipeline = pipeline
        self.outputURLForDraft = outputURLForDraft
    }

    func activate(configuration: CameraCaptureGraphConfiguration) async throws {
        activationCount += 1
        self.configuration = configuration
        try pipeline.resetForActivation(masterClock: nil)
        eventHandler?(.previewFrame)
        eventHandler?(.microphoneWarm)
        eventHandler?(.encoderReady)
    }

    func startRecording(draft: RecordingDraft) throws {
        let configuration = try XCTUnwrap(configuration)
        try pipeline.startRecording(
            outputURL: outputURLForDraft(draft),
            configuration: configuration.recording,
            createdAt: draft.startedAt
        )
    }

    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle? {
        pipeline.requestStop(boundary: boundary)
    }

    func discard() {
        pipeline.discard(boundary: .zero)
    }

    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws {
        rebuildCount += 1
        self.configuration = configuration
        try pipeline.resetForActivation(masterClock: nil)
        eventHandler?(.previewFrame)
        eventHandler?(.microphoneWarm)
        eventHandler?(.encoderReady)
    }

    func setZoom(_ zoom: CGFloat) throws {}

    func cleanup() async {
        pipeline.discard(boundary: .zero)
    }
}

private struct CameraTestSampleBuffer: @unchecked Sendable {
    let value: CMSampleBuffer
}

private final class BlockingSampleAdmissionProbe: @unchecked Sendable {
    private let condition = NSCondition()
    private var armed = false
    private var reached = false
    private var released = false

    var wasReached: Bool {
        condition.withLock { reached }
    }

    func arm() {
        condition.withLock {
            armed = true
            reached = false
            released = false
        }
    }

    func pauseIfArmed() {
        condition.lock()
        defer { condition.unlock() }
        guard armed else { return }
        reached = true
        condition.broadcast()
        while !released {
            condition.wait()
        }
        armed = false
    }

    func release() {
        condition.withLock {
            released = true
            condition.broadcast()
        }
    }
}

private final class CameraHostTimeConverterProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let offset: CMTime
    private var storedSourceTimes: [CMTime] = []

    init(offset: CMTime) {
        self.offset = offset
    }

    var sourceTimes: [CMTime] {
        lock.withLock { storedSourceTimes }
    }

    func convert(_ sourceTime: CMTime) -> CMTime {
        lock.withLock { storedSourceTimes.append(sourceTime) }
        return CMTimeAdd(sourceTime, offset)
    }
}

private final class CameraSampleWriterProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let finishesImmediately: Bool
    private var storedVideoSamples: [CMSampleBuffer] = []
    private var storedAudioSamples: [CMSampleBuffer] = []
    private var storedStartSessionTime: CMTime?
    private var storedEndSessionTime: CMTime?
    private var storedEvents: [String] = []
    private var storedFinishWritingCallCount = 0
    private var shouldFailNextVideoAppend = false
    private var finishCompletion: (@Sendable (
        Result<Void, RecordingWriterFinalizationError>
    ) -> Void)?

    init(finishesImmediately: Bool = true) {
        self.finishesImmediately = finishesImmediately
    }

    var videoSamples: [CMSampleBuffer] {
        lock.withLock { storedVideoSamples }
    }

    var audioSamples: [CMSampleBuffer] {
        lock.withLock { storedAudioSamples }
    }

    var startSessionTime: CMTime? {
        lock.withLock { storedStartSessionTime }
    }

    var endSessionTime: CMTime? {
        lock.withLock { storedEndSessionTime }
    }

    var events: [String] {
        lock.withLock { storedEvents }
    }

    var finishWritingCallCount: Int {
        lock.withLock { storedFinishWritingCallCount }
    }

    func completeSuccessfully() {
        let completion = lock.withLock { finishCompletion }
        completion?(.success(()))
    }

    func failNextVideoAppend() {
        lock.withLock { shouldFailNextVideoAppend = true }
    }

    func makeWriter() -> RecordingWriter<CMSampleBuffer> {
        RecordingWriter(
            videoInput: RecordingWriterInput(
                isReadyForMoreMediaData: { true },
                append: { [self] sample in
                    lock.withLock {
                        storedVideoSamples.append(sample)
                        storedEvents.append("append-video")
                        if shouldFailNextVideoAppend {
                            shouldFailNextVideoAppend = false
                            return false
                        }
                        return true
                    }
                },
                markAsFinished: { [self] in
                    lock.withLock { storedEvents.append("finish-video") }
                }
            ),
            audioInput: RecordingWriterInput(
                isReadyForMoreMediaData: { true },
                append: { [self] sample in
                    lock.withLock {
                        storedAudioSamples.append(sample)
                        storedEvents.append("append-audio")
                    }
                    return true
                },
                markAsFinished: { [self] in
                    lock.withLock { storedEvents.append("finish-audio") }
                }
            ),
            assetWriter: RecordingAssetWriterAdapter(
                startSession: { [self] time in
                    lock.withLock { storedStartSessionTime = time }
                },
                endSession: { [self] time in
                    lock.withLock { storedEndSessionTime = time }
                },
                finishWriting: { [self] completion in
                    lock.withLock {
                        storedFinishWritingCallCount += 1
                        storedEvents.append("finish-writing")
                        finishCompletion = completion
                    }
                    if finishesImmediately {
                        completion(.success(()))
                    }
                }
            )
        )
    }
}

private actor CameraCaptureStartupSleeper {
    private var durations: [Duration] = []
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<Void, any Error>?
    private var cancellations = 0

    func sleep(_ duration: Duration) async throws {
        durations.append(duration)
        let pendingWaiters = waiters
        waiters.removeAll()
        pendingWaiters.forEach { $0.resume() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            Task { await self.cancel() }
        }
    }

    func waitUntilScheduled() async {
        if continuation != nil { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func scheduledDurations() -> [Duration] { durations }
    func cancellationCount() -> Int { cancellations }

    func waitUntilCancelled() async {
        while cancellations == 0 { await Task.yield() }
    }

    func expire() {
        continuation?.resume()
        continuation = nil
    }

    private func cancel() {
        cancellations += 1
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }
}

private final class CameraGraphEventProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedValues: [CameraCaptureGraphEvent] = []
    private var allDeliveriesWereOnMainThread = true

    var values: [CameraCaptureGraphEvent] {
        lock.withLock { storedValues }
    }

    var deliveryWasOnMainThread: Bool {
        lock.withLock { allDeliveriesWereOnMainThread }
    }

    func append(_ event: CameraCaptureGraphEvent) {
        lock.withLock {
            storedValues.append(event)
            allDeliveriesWereOnMainThread =
                allDeliveriesWereOnMainThread && Thread.isMainThread
        }
    }
}

@MainActor
private final class CameraCaptureAudioSessionEffectsProbe: CameraCaptureAudioSessionEffecting {
    enum FailurePoint {
        case activation
    }

    private let inputs: [CameraCaptureAudioInputDescriptor]
    private let failurePoint: FailurePoint?
    private(set) var order: [String] = []
    private(set) var category: AVAudioSession.Category?
    private(set) var mode: AVAudioSession.Mode?
    private(set) var categoryOptions: AVAudioSession.CategoryOptions?
    private(set) var sampleRate: Double?
    private(set) var selectedInputID: String?
    private(set) var selectedDataSourceID: String?
    private(set) var channelCount: Int?
    private(set) var deactivationOptions: AVAudioSession.SetActiveOptions?

    init(
        inputs: [CameraCaptureAudioInputDescriptor],
        failurePoint: FailurePoint? = nil
    ) {
        self.inputs = inputs
        self.failurePoint = failurePoint
    }

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws {
        order.append("category")
        self.category = category
        self.mode = mode
        categoryOptions = options
    }

    func setPreferredSampleRate(_ sampleRate: Double) throws {
        order.append("sample-rate")
        self.sampleRate = sampleRate
    }

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {
        order.append(active ? "active-true" : "active-false")
        if !active { deactivationOptions = options }
        if active, failurePoint == .activation { throw TestFailure.activation }
    }

    func availableInputs() -> [CameraCaptureAudioInputDescriptor] {
        inputs
    }

    func setPreferredDataSource(inputID: String, dataSourceID: String?) throws {
        order.append("data-source")
        selectedDataSourceID = dataSourceID
    }

    func setPreferredInput(_ inputID: String?) throws {
        order.append("preferred-input")
        selectedInputID = inputID
    }

    func setPreferredInputNumberOfChannels(_ channelCount: Int) throws {
        order.append("channels")
        self.channelCount = channelCount
    }
}

@MainActor
private final class CameraCaptureVideoDeviceEffectsProbe: CameraCaptureVideoDeviceEffecting {
    let reference = CameraCaptureDeviceReference(id: "video")
    let formats: [CameraCaptureFormatDescriptor]
    let maxAvailableVideoZoomFactor: CGFloat = 3
    let isGeometricDistortionCorrectionSupported = true
    let isLowLightBoostSupported = true
    let isFocusPointOfInterestSupported = true
    let isExposurePointOfInterestSupported = true
    let isAutoFocusRangeRestrictionSupported = true
    let isSmoothAutoFocusSupported = true
    private let supportsContinuousFocus: Bool
    private let supportsContinuousExposure: Bool
    private let supportsContinuousWhiteBalance: Bool
    private(set) var selectedFormatID: String?
    private(set) var frameDurations: (CMTime, CMTime)?
    private(set) var autoFrameRateEnabled: Bool?
    private(set) var hdrSettings: (Bool, Bool)?
    private(set) var colorSpace: AVCaptureColorSpace?
    private(set) var distortionCorrectionEnabled: Bool?
    private(set) var lowLightBoostEnabled: Bool?
    private(set) var focusPoint: CGPoint?
    private(set) var exposurePoint: CGPoint?
    private(set) var focusMode: AVCaptureDevice.FocusMode?
    private(set) var exposureMode: AVCaptureDevice.ExposureMode?
    private(set) var whiteBalanceMode: AVCaptureDevice.WhiteBalanceMode?
    private(set) var exposureBias: Float?
    private(set) var autoFocusRangeRestriction: AVCaptureDevice.AutoFocusRangeRestriction?
    private(set) var smoothAutoFocusEnabled: Bool?
    private(set) var faceFocusSettings: (Bool, Bool)?
    private(set) var faceExposureSettings: (Bool, Bool)?
    private(set) var subjectAreaMonitoringEnabled: Bool?
    private(set) var zoom: CGFloat?
    private(set) var lockCount = 0
    private(set) var unlockCount = 0
    private(set) var order: [String] = []

    init(
        formats: [CameraCaptureFormatDescriptor],
        supportsContinuousFocus: Bool = true,
        supportsContinuousExposure: Bool = true,
        supportsContinuousWhiteBalance: Bool = true
    ) {
        self.formats = formats
        self.supportsContinuousFocus = supportsContinuousFocus
        self.supportsContinuousExposure = supportsContinuousExposure
        self.supportsContinuousWhiteBalance = supportsContinuousWhiteBalance
    }

    func lockForConfiguration() throws { lockCount += 1; order.append("lock") }
    func unlockForConfiguration() { unlockCount += 1; order.append("unlock") }
    func setActiveFormat(_ format: CameraCaptureFormatDescriptor) {
        order.append("format"); selectedFormatID = format.id
    }
    func setAutoVideoFrameRateEnabled(_ enabled: Bool) {
        order.append("auto-fps"); autoFrameRateEnabled = enabled
    }
    func setFrameDurations(minimum: CMTime, maximum: CMTime) {
        order.append("frame-durations")
        frameDurations = (minimum, maximum)
    }
    func setVideoHDR(automaticallyAdjusts: Bool, enabled: Bool) {
        order.append("hdr")
        hdrSettings = (automaticallyAdjusts, enabled)
    }
    func setActiveColorSpace(_ colorSpace: AVCaptureColorSpace) {
        order.append("color-space"); self.colorSpace = colorSpace
    }
    func setGeometricDistortionCorrectionEnabled(_ enabled: Bool) {
        order.append("distortion")
        distortionCorrectionEnabled = enabled
    }
    func setLowLightBoostAutomaticallyEnabled(_ enabled: Bool) {
        order.append("low-light")
        lowLightBoostEnabled = enabled
    }
    func supportsFocusMode(_ mode: AVCaptureDevice.FocusMode) -> Bool {
        supportsContinuousFocus
    }
    func supportsExposureMode(_ mode: AVCaptureDevice.ExposureMode) -> Bool {
        supportsContinuousExposure
    }
    func supportsWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode) -> Bool {
        supportsContinuousWhiteBalance
    }
    func setFocusPoint(_ point: CGPoint) { order.append("focus-point"); focusPoint = point }
    func setFaceDrivenAutoFocus(automaticallyAdjusts: Bool, enabled: Bool) {
        order.append("face-focus")
        faceFocusSettings = (automaticallyAdjusts, enabled)
    }
    func setAutoFocusRangeRestriction(_ restriction: AVCaptureDevice.AutoFocusRangeRestriction) {
        order.append("focus-range")
        autoFocusRangeRestriction = restriction
    }
    func setSmoothAutoFocusEnabled(_ enabled: Bool) {
        order.append("smooth-focus"); smoothAutoFocusEnabled = enabled
    }
    func setFocusMode(_ mode: AVCaptureDevice.FocusMode) {
        order.append("focus-mode"); focusMode = mode
    }
    func setExposurePoint(_ point: CGPoint) {
        order.append("exposure-point"); exposurePoint = point
    }
    func setFaceDrivenAutoExposure(automaticallyAdjusts: Bool, enabled: Bool) {
        order.append("face-exposure")
        faceExposureSettings = (automaticallyAdjusts, enabled)
    }
    func setExposureTargetBias(_ bias: Float) { order.append("bias"); exposureBias = bias }
    func setExposureMode(_ mode: AVCaptureDevice.ExposureMode) {
        order.append("exposure-mode"); exposureMode = mode
    }
    func setWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode) {
        order.append("white-balance")
        whiteBalanceMode = mode
    }
    func setSubjectAreaChangeMonitoringEnabled(_ enabled: Bool) {
        order.append("subject-area")
        subjectAreaMonitoringEnabled = enabled
    }
    func setZoom(_ zoom: CGFloat) { order.append("zoom"); self.zoom = zoom }
}

@MainActor
private final class CameraCaptureSessionEffectsProbe: CameraCaptureSessionEffecting,
                                                      CameraCaptureVideoConnectionEffecting {
    enum FailurePoint {
        case addAudioOutput
    }

    private let videoDevice: (any CameraCaptureVideoDeviceEffecting)?
    private let failurePoint: FailurePoint?
    private(set) var order: [String] = []
    private(set) var sessionPreset: AVCaptureSession.Preset?
    private(set) var wideColorAutomatic: Bool?
    private(set) var videoSettings: [String: Any]?
    private(set) var videoStabilization: AVCaptureVideoStabilizationMode?
    private(set) var rotationAngle: CGFloat?
    private(set) var removedInputs: [String] = []
    private(set) var removedOutputs: [CameraCaptureOutputKind] = []

    init(
        videoDevice: (any CameraCaptureVideoDeviceEffecting)? = nil,
        failurePoint: FailurePoint? = nil
    ) {
        self.videoDevice = videoDevice
        self.failurePoint = failurePoint
    }

    func beginConfiguration(
        _ session: AVCaptureSession,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) {
        order.append("begin")
    }
    func commitConfiguration() { order.append("commit") }
    func removeAllInputs() { order.append("remove-inputs") }
    func removeAllOutputs() { order.append("remove-outputs") }
    func setSessionPreset(_ preset: AVCaptureSession.Preset) {
        order.append("preset")
        sessionPreset = preset
    }
    func setAutomaticallyConfiguresCaptureDeviceForWideColor(_ enabled: Bool) {
        order.append("wide-color")
        wideColorAutomatic = enabled
    }
    func rearWideVideoDevice() -> (any CameraCaptureVideoDeviceEffecting)? {
        order.append("rear-wide")
        return videoDevice
    }
    func defaultAudioDevice() -> CameraCaptureDeviceReference? {
        order.append("default-audio")
        return CameraCaptureDeviceReference(id: "audio")
    }
    func makeInput(for device: CameraCaptureDeviceReference) throws -> CameraCaptureInputReference {
        order.append(device.id == "video" ? "make-video-input" : "make-audio-input")
        return CameraCaptureInputReference(id: "\(device.id)-input")
    }
    func canAddInput(_ input: CameraCaptureInputReference) -> Bool {
        order.append(input.id == "video-input" ? "can-add-video-input" : "can-add-audio-input")
        return true
    }
    func addInput(_ input: CameraCaptureInputReference) {
        order.append(input.id == "video-input" ? "add-video-input" : "add-audio-input")
    }
    func removeInput(_ input: CameraCaptureInputReference) {
        order.append("remove-\(input.id)")
        removedInputs.append(input.id)
    }
    func setVideoSettings(_ settings: [String: Any], on output: AVCaptureVideoDataOutput) {
        order.append("video-settings")
        videoSettings = settings
    }
    func canAddOutput(_ kind: CameraCaptureOutputKind) -> Bool {
        order.append(kind == .video ? "can-add-video-output" : "can-add-audio-output")
        return !(kind == .audio && failurePoint == .addAudioOutput)
    }
    func addOutput(_ kind: CameraCaptureOutputKind) {
        order.append(kind == .video ? "add-video-output" : "add-audio-output")
    }
    func removeOutput(_ kind: CameraCaptureOutputKind) {
        order.append(kind == .video ? "remove-video-output" : "remove-audio-output")
        removedOutputs.append(kind)
    }
    func videoConnection(for output: AVCaptureVideoDataOutput) ->
        (any CameraCaptureVideoConnectionEffecting)? {
        order.append("video-connection")
        return self
    }
    func setPreferredVideoStabilizationMode(_ mode: AVCaptureVideoStabilizationMode) {
        order.append("stabilization")
        videoStabilization = mode
    }
    func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool { true }
    func setVideoRotationAngle(_ angle: CGFloat) {
        order.append("rotation")
        rotationAngle = angle
    }
}

@MainActor
private final class CameraCaptureHardwareProbe: CameraCaptureHardwareConfiguring {
    enum FailurePoint: CaseIterable {
        case audioActivation
        case microphoneSelection
        case captureConfiguration
    }

    private var microphones: [CameraMicrophoneCandidate]
    private let failurePoint: FailurePoint?
    private var shouldFailNextMicrophoneSelection = false
    private(set) var audioConfigurations: [CameraCaptureAudioConfiguration] = []
    private(set) var selectedMicrophones: [CameraMicrophoneCandidate] = []
    private(set) var captureConfigurations: [CameraCaptureGraphConfiguration] = []
    private(set) var delegateInstallations: [Bool] = []
    private(set) var deactivationNotifications: [Bool] = []

    init(
        microphones: [CameraMicrophoneCandidate],
        failurePoint: FailurePoint? = nil
    ) {
        self.microphones = microphones
        self.failurePoint = failurePoint
    }

    func activateAudioSession(configuration: CameraCaptureAudioConfiguration) throws {
        audioConfigurations.append(configuration)
        if failurePoint == .audioActivation { throw TestFailure.activation }
    }

    func availableMicrophones() -> [CameraMicrophoneCandidate] {
        microphones
    }

    func failNextMicrophoneSelection() {
        shouldFailNextMicrophoneSelection = true
    }

    func selectMicrophone(
        _ microphone: CameraMicrophoneCandidate,
        channelCount: Int
    ) throws {
        selectedMicrophones.append(microphone)
        if shouldFailNextMicrophoneSelection {
            shouldFailNextMicrophoneSelection = false
            throw TestFailure.activation
        }
        if failurePoint == .microphoneSelection { throw TestFailure.activation }
    }

    func configureCaptureSession(
        _ captureSession: AVCaptureSession,
        configuration: CameraCaptureGraphConfiguration,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) throws -> AVCaptureDevice? {
        captureConfigurations.append(configuration)
        delegateInstallations.append(
            videoOutput.sampleBufferCallbackQueue != nil
                && videoOutput.sampleBufferCallbackQueue === audioOutput.sampleBufferCallbackQueue
        )
        if failurePoint == .captureConfiguration { throw TestFailure.activation }
        return nil
    }

    func deactivateAudioSession(notifyOthers: Bool) throws {
        deactivationNotifications.append(notifyOthers)
    }
}

private final class CameraEncoderWarmupFactoryProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let session: any VTCompressionSessionControlling
    private var storedRequest: CameraCaptureEncoderWarmupRequest?

    init(session: any VTCompressionSessionControlling) {
        self.session = session
    }

    var request: CameraCaptureEncoderWarmupRequest? {
        lock.withLock { storedRequest }
    }

    func makeSession(
        _ request: CameraCaptureEncoderWarmupRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?) {
        lock.withLock { storedRequest = request }
        return (noErr, session)
    }
}

private final class CameraEncoderWarmupSessionProbe: VTCompressionSessionControlling,
                                                       @unchecked Sendable {
    private let lock = NSLock()
    private let prepareStatus: OSStatus
    private var storedProperties: [(VTCompressionProperty, VTCompressionPropertyValue)] = []
    private var storedPrepareCount = 0
    private var storedInvalidateCount = 0

    init(prepareStatus: OSStatus = noErr) {
        self.prepareStatus = prepareStatus
    }

    var properties: [(VTCompressionProperty, VTCompressionPropertyValue)] {
        lock.withLock { storedProperties }
    }

    var prepareCount: Int {
        lock.withLock { storedPrepareCount }
    }

    var invalidateCount: Int {
        lock.withLock { storedInvalidateCount }
    }

    func setProperty(
        _ property: VTCompressionProperty,
        value: VTCompressionPropertyValue
    ) -> OSStatus {
        lock.withLock { storedProperties.append((property, value)) }
        return noErr
    }

    func copyProperty(
        _ property: VTCompressionProperty,
        expectedValue: VTCompressionPropertyValue
    ) -> (status: OSStatus, value: VTCompressionPropertyValue?) {
        (noErr, expectedValue)
    }

    func prepareToEncodeFrames() -> OSStatus {
        lock.withLock { storedPrepareCount += 1 }
        return prepareStatus
    }

    func invalidate() {
        lock.withLock { storedInvalidateCount += 1 }
    }
}

private func makeCameraSampleBuffer(
    presentationTime: CMTime,
    decodeTime: CMTime = .invalid,
    duration: CMTime = CMTime(value: 1, timescale: 60)
) throws -> CMSampleBuffer {
    var pixelBuffer: CVPixelBuffer?
    XCTAssertEqual(
        CVPixelBufferCreate(
            kCFAllocatorDefault,
            16,
            16,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            nil,
            &pixelBuffer
        ),
        kCVReturnSuccess
    )
    let imageBuffer = try XCTUnwrap(pixelBuffer)
    var formatDescription: CMVideoFormatDescription?
    XCTAssertEqual(
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: imageBuffer,
            formatDescriptionOut: &formatDescription
        ),
        noErr
    )
    var timing = CMSampleTimingInfo(
        duration: duration,
        presentationTimeStamp: presentationTime,
        decodeTimeStamp: decodeTime
    )
    var sampleBuffer: CMSampleBuffer?
    XCTAssertEqual(
        CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: imageBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: try XCTUnwrap(formatDescription),
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        ),
        noErr
    )
    return try XCTUnwrap(sampleBuffer)
}

private func time(_ seconds: Double, timescale: CMTimeScale = 1_000) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: timescale)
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

private final class FlagProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    var isMarked: Bool {
        lock.withLock { marked }
    }

    func mark() {
        lock.withLock { marked = true }
    }
}

private final class CounterProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    var count: Int {
        lock.withLock { value }
    }

    func increment() {
        lock.withLock { value += 1 }
    }
}

private final class SequencedTimingProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let timeoutCall: Int
    private let timeoutGate: FlagProbe
    private var recordedDurations: [Duration] = []

    init(timeoutCall: Int, timeoutGate: FlagProbe) {
        self.timeoutCall = timeoutCall
        self.timeoutGate = timeoutGate
    }

    var callCount: Int {
        lock.withLock { recordedDurations.count }
    }

    var durations: [Duration] {
        lock.withLock { recordedDurations }
    }

    func sleep(_ duration: Duration) async throws {
        let call = lock.withLock {
            recordedDurations.append(duration)
            return recordedDurations.count
        }
        guard call == timeoutCall else {
            try await Task.sleep(for: .seconds(60))
            return
        }
        while !timeoutGate.isMarked {
            await Task.yield()
        }
    }
}
