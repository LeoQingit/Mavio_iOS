import AVFoundation
import CoreMedia
import XCTest
@testable import Mavio

@MainActor
final class CameraViewModelTests: XCTestCase {
    func testEntryStartsReservationAndCaptureInitializationInParallel() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true

        fixture.model.enter()
        await fixture.capture.waitUntilPreparationStarted()
        await fixture.analysis.waitUntilReservationStarted()

        XCTAssertEqual(fixture.model.state, .initializing)
        XCTAssertFalse(fixture.model.showsPreview)
        fixture.capture.finishPreparation()
        await Task.yield()
        XCTAssertEqual(fixture.model.state, .initializing)

        fixture.analysis.finishReservation()
        await fixture.waitForState(.preview)

        XCTAssertEqual(fixture.analysis.beginReservationCount, 1)
        XCTAssertEqual(fixture.capture.prepareCount, 1)
    }

    func testOverallInitializationDeadlineIncludesReservationAndFencesLateCompletions() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true
        fixture.model.enter()
        await fixture.capture.waitUntilPreparationStarted()
        await fixture.analysis.waitUntilReservationStarted()
        await fixture.timing.waitUntilPending(.seconds(5))

        fixture.timing.resume(duration: .seconds(5))
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.model.state, .exiting)
        fixture.capture.finishPreparation()
        fixture.analysis.finishReservation()
        for _ in 0..<100 where fixture.analysis.cancelledReservations.isEmpty {
            await Task.yield()
        }
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        assertHome(fixture.model.output, toast: .cameraUnavailable)
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        XCTAssertEqual(fixture.analysis.beginReservationCount, 1)
    }

    func testTimedOutStalledReservationDoesNotRetainModelOrCaptureAndCancelsLateToken() async throws {
        let analysis = CameraAnalysisFake()
        analysis.suspendReservation = true
        let timing = CameraTimingFake()
        let resources = CameraResourceFake()
        var capture: CameraCaptureFake? = CameraCaptureFake()
        var model: CameraViewModel? = CameraViewModel(
            capture: try XCTUnwrap(capture),
            configuration: makeCameraConfiguration(),
            orientation: .landscapeRight,
            identity: analysis.identity,
            storage: CameraStorageFake(),
            analysis: analysis.operations,
            timing: timing.dependencies,
            releaseIdleTimer: { [resources] in resources.releaseIdleTimer() }
        )
        let weakModel = CameraWeakBox(try XCTUnwrap(model))
        let weakCapture = CameraWeakBox(try XCTUnwrap(capture))

        model?.enter()
        await analysis.waitUntilReservationStarted()
        await timing.waitUntilPending(.seconds(5))
        timing.resume(duration: .seconds(5))
        await timing.waitUntilPending(.milliseconds(200))
        timing.resume(duration: .milliseconds(200))
        for _ in 0..<500 where model?.state != .terminal { await Task.yield() }

        XCTAssertEqual(model?.state, .terminal)
        for _ in 0..<500 where capture?.cleanupCount != 1 { await Task.yield() }
        model = nil
        capture = nil
        for _ in 0..<500 where weakModel.value != nil || weakCapture.value != nil {
            await Task.yield()
        }

        XCTAssertNil(weakModel.value)
        XCTAssertNil(weakCapture.value)

        analysis.finishReservation()
        for _ in 0..<500 where analysis.cancelledReservations.isEmpty { await Task.yield() }
        XCTAssertEqual(analysis.cancelledReservations, [analysis.reservation])
    }

    func testCloseDuringInitializationWinsAndReleasesLateReservationExactlyOnce() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true
        fixture.model.enter()
        await fixture.capture.waitUntilPreparationStarted()
        await fixture.analysis.waitUntilReservationStarted()

        fixture.model.close()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.model.state, .exiting)
        XCTAssertFalse(fixture.model.showsPreview)
        XCTAssertFalse(fixture.model.controlsEnabled)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertNil(fixture.model.output)

        fixture.analysis.finishReservation()
        fixture.capture.finishPreparation()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        assertHome(fixture.model.output, toast: nil)
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
    }

    func testInitializationFailureReturnsHomeAndResumesPriorAnalysis() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.preparationError = CameraCaptureError.cameraUnavailable

        fixture.model.enter()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.model.state, .exiting)
        XCTAssertNil(fixture.model.output)
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        assertHome(fixture.model.output, toast: .cameraUnavailable)
        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
    }

    func testBackgroundBeforeTrueStartCancelsDraftAndReturnsToIdlePreview() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.capture.currentZoom = 2.25

        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()

        XCTAssertEqual(fixture.model.state, .starting)
        XCTAssertEqual(fixture.haptics.lightCount, 1)
        fixture.model.sceneDidEnterBackground()
        await fixture.waitForDraftRemovalCount(1)
        fixture.model.sceneDidBecomeActive()

        XCTAssertEqual(fixture.model.state, .preview)
        XCTAssertNil(fixture.model.output)
        XCTAssertEqual(fixture.capture.discardCount, 1)
        XCTAssertEqual(fixture.capture.currentZoom, 2.25)
        XCTAssertEqual(fixture.analysis.removedDrafts.map(\.draft), [fixture.analysis.createdDrafts[0].draft])
        XCTAssertEqual(fixture.analysis.cancelledReservations, [])
        XCTAssertEqual(fixture.haptics.lightCount, 1)
    }

    func testStartFailureDiscardsDraftAndReturnsHomeWithRecordingFailed() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.startError = CameraCaptureError.cameraUnavailable
        await fixture.enterPreview()

        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.model.state, .exiting)
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        assertHome(fixture.model.output, toast: .recordingFailed)
        XCTAssertEqual(fixture.analysis.removedDrafts.count, 1)
        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
    }

    func testCloseFromPreviewAndStartingReturnsHomeWithoutToast() async {
        let preview = CameraViewModelFixture()
        await preview.enterPreview()
        preview.model.close()
        await preview.waitForExitSleep()
        preview.timing.resume(duration: .milliseconds(200))
        await preview.waitForState(.terminal)

        assertHome(preview.model.output, toast: nil)
        XCTAssertEqual(preview.analysis.cancelledReservations, [preview.analysis.reservation])
        XCTAssertEqual(preview.analysis.removedDrafts.count, 0)

        let starting = CameraViewModelFixture()
        await starting.enterPreview()
        starting.model.recordButtonTapped()
        await starting.waitForCaptureStart()
        starting.model.close()
        await starting.waitForExitSleep()
        starting.timing.resume(duration: .milliseconds(200))
        await starting.waitForState(.terminal)

        assertHome(starting.model.output, toast: nil)
        XCTAssertEqual(starting.capture.discardCount, 1)
        XCTAssertEqual(starting.analysis.removedDrafts.count, 0)
        XCTAssertEqual(starting.analysis.discardedDrafts.count, 1)
        XCTAssertEqual(starting.analysis.cancelledReservations, [starting.analysis.reservation])
    }

    func testSecondRecordTapIsIgnoredUntilTrueStart() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()

        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        fixture.model.recordButtonTapped()

        XCTAssertEqual(fixture.model.state, .starting)
        XCTAssertEqual(fixture.capture.startedDrafts.count, 1)
        XCTAssertTrue(fixture.capture.stopBoundaries.isEmpty)
        XCTAssertEqual(fixture.haptics.lightCount, 1)
    }

    func testSecondRecordTapAfterCaptureCommonStartStopsBeforeStartedDeliveryExactlyOnce() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.clock.hostTime = CMTime(seconds: 10, preferredTimescale: 600)
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        fixture.capture.establishCommonStart(at: fixture.clock.hostTime)
        fixture.clock.hostTime = CMTime(seconds: 13, preferredTimescale: 600)

        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()
        fixture.capture.markRecordingStarted(at: CMTime(seconds: 10, preferredTimescale: 600))

        XCTAssertEqual(fixture.capture.stopBoundaries, [fixture.clock.hostTime])
        XCTAssertEqual(fixture.model.state, .exiting)
        XCTAssertEqual(fixture.haptics.lightCount, 2)
    }

    func testUserStopSamplesBoundaryBeforeTerminalArbitrationAndHaptic() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterRecording()
        let tapBoundary = CMTime(seconds: 13, preferredTimescale: 600)
        let afterHaptic = CMTime(seconds: 14, preferredTimescale: 600)
        fixture.clock.hostTime = tapBoundary
        fixture.haptics.onLight = { fixture.clock.hostTime = afterHaptic }

        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.capture.stopBoundaries, [tapBoundary])
        let preparation = try? await assertUploadAfterExit(fixture)
        XCTAssertEqual(preparation?.stopBoundary, tapBoundary)
    }

    func testEarlierCaptureTerminalWinsOverPostCommonUserTap() async throws {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.clock.hostTime = CMTime(seconds: 10, preferredTimescale: 600)
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        let earlier = RecordingTerminalEvent(reason: .writerFailure)
        fixture.capture.recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: fixture.clock.hostTime,
            terminalEvent: earlier
        )

        fixture.model.recordButtonTapped()

        XCTAssertTrue(fixture.capture.stopBoundaries.isEmpty)
        XCTAssertEqual(fixture.haptics.lightCount, 1)

        fixture.capture.emit(.terminal(earlier))
        await fixture.waitForExitSleep()
        XCTAssertEqual(fixture.capture.stopBoundaries, [fixture.clock.hostTime])
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        let preparation = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(preparation.terminalEvent, earlier)
    }

    func testUserStopTransfersIncompleteFinalizationHandleWithoutAwaitingWriter() async throws {
        let fixture = CameraViewModelFixture()
        await fixture.enterRecording()
        fixture.clock.hostTime = CMTime(seconds: 13, preferredTimescale: 600)

        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.model.state, .exiting)
        XCTAssertTrue(fixture.model.showsStoppingSpinner)
        XCTAssertFalse(fixture.model.controlsEnabled)
        XCTAssertEqual(fixture.capture.stopBoundaries, [fixture.clock.hostTime])
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
        XCTAssertEqual(fixture.haptics.lightCount, 2)
        XCTAssertFalse(fixture.capture.finalizationHandle.isCompleted)
        XCTAssertNil(fixture.model.output)

        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        let preparation = try assertUpload(fixture.model.output, toast: nil)

        XCTAssertEqual(preparation.stopBoundary, fixture.clock.hostTime)
        XCTAssertEqual(preparation.provisionalDuration, CMTime(seconds: 3, preferredTimescale: 600))
        XCTAssertEqual(preparation.terminalEvent, RecordingTerminalEvent(reason: .userStop))
        XCTAssertEqual(preparation.draftPaths.draft, fixture.analysis.createdDrafts[0].draft)
        XCTAssertEqual(preparation.reservation, fixture.analysis.reservation)
        XCTAssertFalse(preparation.finalizationHandle.isCompleted)
        XCTAssertEqual(fixture.analysis.removedDrafts.count, 0)
        XCTAssertEqual(fixture.analysis.cancelledReservations.count, 0)
    }

    func testStoragePollsEverySecondOnlyWhileRecordingAndRetriesReadFailure() async throws {
        let fixture = CameraViewModelFixture()
        fixture.storage.results = [
            .failure(CameraViewModelTestError.capacityRead),
            .success(RecordingEntryGate.minimumAvailableCapacityBytes),
        ]
        await fixture.enterRecording()

        await fixture.waitForStorageSleepCount(1)
        XCTAssertEqual(fixture.timing.storageDurations, [.seconds(1)])
        XCTAssertEqual(fixture.storage.readCount, 0)
        fixture.timing.resume(duration: .seconds(1))
        await fixture.waitForStorageReadCount(1)
        await fixture.waitForStorageSleepCount(2)

        XCTAssertEqual(fixture.model.state, .recording)
        fixture.timing.resume(duration: .seconds(1))
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.storage.readCount, 2)
        XCTAssertEqual(fixture.timing.storageDurations, [.seconds(1), .seconds(1)])
        XCTAssertEqual(fixture.haptics.lightCount, 1)
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        _ = try assertUpload(fixture.model.output, toast: .recordingStoppedLowStorage)

        let storageSleepCount = fixture.timing.storageDurations.count
        await Task.yield()
        XCTAssertEqual(fixture.timing.storageDurations.count, storageSleepCount)
    }

    func testAutomaticStopPoliciesUseNoHapticAndAttachToastOnlyAfterExitTransition() async throws {
        let cases: [(CameraCaptureRuntimeEvent, RecordingTerminalReason, CameraToast?)] = [
            (.thermal(.critical), .criticalThermal, .recordingStoppedDeviceTooHot),
            (.terminal(RecordingTerminalEvent(reason: .microphoneLoss)), .microphoneLoss, .recordingStopped),
            (.terminal(RecordingTerminalEvent(reason: .runtimeError)), .runtimeError, nil),
        ]

        for (event, reason, toast) in cases {
            let fixture = CameraViewModelFixture()
            await fixture.enterRecording()

            fixture.capture.emit(event)
            await fixture.waitForExitSleep()

            XCTAssertEqual(fixture.model.state, .exiting, "\(event)")
            XCTAssertNil(fixture.model.output, "\(event)")
            XCTAssertEqual(fixture.haptics.lightCount, 1, "\(event)")
            fixture.timing.resume(duration: .milliseconds(200))
            await fixture.waitForState(.terminal)
            let preparation = try assertUpload(fixture.model.output, toast: toast)
            XCTAssertEqual(preparation.terminalEvent.reason, reason)
        }
    }

    func testBackgroundAndLockPreserveValidPartialWithoutToastOrAutomaticHaptic() async throws {
        for event in [RecordingTerminalReason.background, .lock] {
            let fixture = CameraViewModelFixture()
            await fixture.enterRecording()

            if event == .background {
                fixture.model.sceneDidEnterBackground()
            } else {
                fixture.model.deviceDidLock()
            }
            await fixture.waitForExitSleep()
            fixture.timing.resume(duration: .milliseconds(200))
            await fixture.waitForState(.terminal)

            let preparation = try assertUpload(fixture.model.output, toast: nil)
            XCTAssertEqual(preparation.terminalEvent.reason, event)
            XCTAssertEqual(fixture.haptics.lightCount, 1)
            XCTAssertEqual(fixture.analysis.cancelledReservations.count, 0)
        }
    }

    func testBackgroundStopAcquiresFinalizationLeaseBeforeExitDelay() async throws {
        let fixture = CameraViewModelFixture()
        await fixture.enterRecording()

        fixture.model.sceneDidEnterBackground()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.backgroundTasks.beginCount, 1)
        XCTAssertEqual(fixture.backgroundTasks.endCount, 0)
        XCTAssertNil(fixture.model.output)
        fixture.backgroundTasks.expire()
        XCTAssertEqual(fixture.backgroundTasks.endCount, 1)
    }

    func testRuntimeInvalidPartialReturnsHomeAndValidPartialTransfersToUpload() async throws {
        let invalid = CameraViewModelFixture()
        invalid.capture.stopReturnsHandle = false
        await invalid.enterRecording()

        invalid.capture.emit(.terminal(RecordingTerminalEvent(reason: .runtimeError)))
        await invalid.waitForExitSleep()
        invalid.timing.resume(duration: .milliseconds(200))
        await invalid.waitForState(.terminal)

        assertHome(invalid.model.output, toast: .recordingFailed)
        XCTAssertEqual(invalid.analysis.removedDrafts.count, 1)
        XCTAssertEqual(invalid.analysis.cancelledReservations, [invalid.analysis.reservation])

        let valid = CameraViewModelFixture()
        await valid.enterRecording()
        valid.capture.emit(.terminal(RecordingTerminalEvent(reason: .runtimeError)))
        await valid.waitForExitSleep()
        valid.timing.resume(duration: .milliseconds(200))
        await valid.waitForState(.terminal)

        let preparation = try assertUpload(valid.model.output, toast: nil)
        XCTAssertEqual(
            preparation.terminalEvent.toast,
            .recordingStoppedIfValidOtherwiseRecordingFailed
        )
        XCTAssertEqual(valid.analysis.removedDrafts.count, 0)
        XCTAssertEqual(valid.analysis.cancelledReservations.count, 0)
    }

    func testFirstTerminalEventWinsAndCleanupRunsExactlyOnce() async throws {
        let fixture = CameraViewModelFixture()
        await fixture.enterRecording()

        fixture.capture.emit(.terminal(RecordingTerminalEvent(reason: .runtimeError)))
        fixture.capture.emit(.thermal(.critical))
        fixture.model.close()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        let preparation = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(preparation.terminalEvent.reason, .runtimeError)
        XCTAssertEqual(fixture.capture.stopBoundaries.count, 1)
        XCTAssertEqual(fixture.capture.discardCount, 0)
        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
    }

    func testCloseWhileRecordingDiscardsWithoutConfirmationToastOrHandleTransfer() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterRecording()

        fixture.model.close()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        assertHome(fixture.model.output, toast: nil)
        XCTAssertEqual(fixture.capture.discardCount, 1)
        XCTAssertTrue(fixture.capture.stopBoundaries.isEmpty)
        XCTAssertEqual(fixture.analysis.removedDrafts.count, 0)
        XCTAssertEqual(fixture.analysis.discardedDrafts.count, 1)
        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        XCTAssertEqual(fixture.haptics.lightCount, 1)
    }

    func testFailedDurableDiscardRestoresRecordingStopAndStoragePolling() async throws {
        let fixture = CameraViewModelFixture()
        fixture.analysis.discardResult = false
        await fixture.enterRecording()
        await fixture.waitForStorageSleepCount(1)

        fixture.model.close()
        await fixture.waitForState(.recording)
        await fixture.waitForStorageSleepCount(2)

        XCTAssertNil(fixture.capture.recordingBoundaryState.terminalEvent)
        XCTAssertEqual(fixture.analysis.discardedDrafts.count, 1)
        XCTAssertEqual(fixture.capture.discardCount, 0)

        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        _ = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(fixture.capture.stopBoundaries.count, 1)
    }

    func testCriticalThermalInPreviewReturnsHomeWithDeviceTooHot() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()

        fixture.capture.emit(.thermal(.shutdown))
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        assertHome(fixture.model.output, toast: .deviceTooHot)
        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
    }

    func testPreviewRebuildUsesSpinnerThenRecoversWithoutToastAndInterruptionIsSilent() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.capture.currentZoom = 2.5

        fixture.capture.emit(.interrupted)
        fixture.capture.emit(.recovered)
        XCTAssertEqual(fixture.model.state, .preview)

        fixture.capture.emit(.rebuilding)
        XCTAssertEqual(fixture.model.state, .initializing)
        XCTAssertFalse(fixture.model.showsPreview)
        fixture.capture.emit(.recovered)

        XCTAssertEqual(fixture.model.state, .preview)
        XCTAssertEqual(fixture.capture.currentZoom, 2.5)
        XCTAssertNil(fixture.model.output)
        XCTAssertEqual(fixture.analysis.cancelledReservations.count, 0)
    }

    func testLateReservationIsCancelledAfterExternalModelOwnerReleasesIt() async {
        let fixture = CameraViewModelFixture()
        fixture.capture.suspendPreparation = true
        fixture.analysis.suspendReservation = true
        fixture.model.enter()
        await fixture.analysis.waitUntilReservationStarted()

        let weakModel = CameraWeakBox(fixture.model)
        fixture.model.close()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        fixture.releaseModel()

        for _ in 0..<500 where weakModel.value != nil { await Task.yield() }
        XCTAssertNil(weakModel.value)

        fixture.analysis.finishReservation()
        fixture.capture.finishPreparation()
        for _ in 0..<500 where fixture.analysis.cancelledReservations.isEmpty {
            await Task.yield()
        }

        XCTAssertEqual(fixture.analysis.cancelledReservations, [fixture.analysis.reservation])
        XCTAssertNil(weakModel.value)
    }

    func testLateDraftIsRemovedAfterExternalModelOwnerReleasesIt() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.analysis.suspendDraft = true
        fixture.model.recordButtonTapped()
        await fixture.analysis.waitUntilDraftStarted()

        let weakModel = CameraWeakBox(fixture.model)
        fixture.model.close()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        fixture.releaseModel()

        XCTAssertNotNil(weakModel.value)
        fixture.analysis.finishDraft()
        await fixture.waitForDraftRemovalCount(1)
        for _ in 0..<500 where weakModel.value != nil { await Task.yield() }

        XCTAssertEqual(fixture.analysis.removedDrafts.count, 1)
        XCTAssertNil(weakModel.value)
    }

    func testRebuildDuringPendingStartCleansLateDraftAndRecoversIdlePreview() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.analysis.suspendDraft = true
        fixture.model.recordButtonTapped()
        await fixture.analysis.waitUntilDraftStarted()

        fixture.capture.isReady = false
        fixture.capture.emit(.rebuilding)

        XCTAssertEqual(fixture.model.state, .initializing)
        XCTAssertTrue(fixture.capture.startedDrafts.isEmpty)
        fixture.analysis.finishDraft()
        await fixture.waitForDraftRemovalCount(1)
        fixture.capture.isReady = true
        fixture.capture.emit(.recovered)
        await fixture.waitForState(.preview)

        XCTAssertEqual(fixture.capture.discardCount, 1)
        XCTAssertEqual(fixture.analysis.removedDrafts.count, 1)
        XCTAssertNil(fixture.model.output)
    }

    func testCommonAVStartHostTimeDefinesProvisionalDurationDespiteCallbackDelay() async throws {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.clock.hostTime = CMTime(seconds: 10, preferredTimescale: 600)
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()

        fixture.clock.hostTime = CMTime(seconds: 11, preferredTimescale: 600)
        fixture.capture.markRecordingStarted(
            at: CMTime(seconds: 10.25, preferredTimescale: 600)
        )
        await fixture.waitForState(.recording)
        fixture.clock.hostTime = CMTime(seconds: 13, preferredTimescale: 600)
        fixture.model.recordButtonTapped()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        let preparation = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(
            preparation.provisionalDuration,
            CMTime(seconds: 2.75, preferredTimescale: 600)
        )
    }

    func testCaptureBoundaryCommonStartAndWriterFailureBeatBackgroundBeforeDelivery() async throws {
        let fixture = CameraViewModelFixture()
        let startTap = CMTime(seconds: 10, preferredTimescale: 600)
        let commonStart = CMTime(seconds: 10.25, preferredTimescale: 600)
        let stop = CMTime(seconds: 11, preferredTimescale: 600)
        await fixture.enterPreview()
        fixture.clock.hostTime = startTap
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        fixture.capture.establishCommonStart(at: commonStart)
        _ = fixture.capture.acceptTerminalEvent(
            RecordingTerminalEvent(reason: .writerFailure)
        )

        fixture.clock.hostTime = stop
        fixture.model.sceneDidEnterBackground()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        let preparation = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(preparation.terminalEvent.reason, .writerFailure)
        XCTAssertEqual(
            preparation.provisionalDuration,
            CMTime(seconds: 0.75, preferredTimescale: 600)
        )
        XCTAssertEqual(fixture.capture.discardCount, 0)
        XCTAssertEqual(fixture.capture.stopBoundaries, [stop])
    }

    func testCaptureBoundaryResolutionIsAtomicWithConcurrentStartAndWriterFailure() async throws {
        let fixture = CameraViewModelFixture()
        let commonStart = CMTime(seconds: 10.25, preferredTimescale: 600)
        await fixture.enterPreview()
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        fixture.capture.onResolveTerminal = { capture in
            capture.establishCommonStart(at: commonStart)
            _ = capture.acceptTerminalEvent(
                RecordingTerminalEvent(reason: .writerFailure)
            )
        }

        fixture.clock.hostTime = CMTime(seconds: 11, preferredTimescale: 600)
        fixture.model.sceneDidEnterBackground()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        let preparation = try assertUpload(fixture.model.output, toast: nil)
        XCTAssertEqual(preparation.terminalEvent.reason, .writerFailure)
        XCTAssertEqual(fixture.capture.discardCount, 0)
    }

    func testCloseAndHostDisappearPreserveEarlierBoundaryWriterFailure() async throws {
        let closeFixture = CameraViewModelFixture()
        await closeFixture.enterRecording()
        closeFixture.capture.establishCommonStart(at: closeFixture.clock.hostTime)
        _ = closeFixture.capture.acceptTerminalEvent(
            RecordingTerminalEvent(reason: .writerFailure)
        )

        closeFixture.model.close()
        await closeFixture.waitForExitSleep()
        closeFixture.timing.resume(duration: .milliseconds(200))
        await closeFixture.waitForState(.terminal)

        let closePreparation = try assertUpload(
            closeFixture.model.output,
            toast: nil
        )
        XCTAssertEqual(closePreparation.terminalEvent.reason, .writerFailure)
        XCTAssertEqual(closeFixture.capture.discardCount, 0)

        let disappearFixture = CameraViewModelFixture()
        await disappearFixture.enterRecording()
        disappearFixture.capture.establishCommonStart(at: disappearFixture.clock.hostTime)
        _ = disappearFixture.capture.acceptTerminalEvent(
            RecordingTerminalEvent(reason: .writerFailure)
        )

        disappearFixture.model.hostDidDisappear()
        await disappearFixture.waitForExitSleep()
        disappearFixture.timing.resume(duration: .milliseconds(200))
        await disappearFixture.waitForState(.terminal)

        let disappearPreparation = try assertUpload(
            disappearFixture.model.output,
            toast: nil
        )
        XCTAssertEqual(disappearPreparation.terminalEvent.reason, .writerFailure)
        XCTAssertEqual(disappearFixture.capture.discardCount, 0)
    }

    func testBackgroundAndLockSuspendAndRestoreEveryPreStartPhase() async {
        for event in CameraPreStartSuspensionEvent.allCases {
            for phase in CameraPreStartPhase.allCases {
                let fixture = CameraViewModelFixture()
                await fixture.enter(phase)
                fixture.capture.currentZoom = 2.4

                event.send(to: fixture.model)

                XCTAssertEqual(fixture.model.state, .initializing, "\(event) \(phase)")
                XCTAssertNil(fixture.model.output, "\(event) \(phase)")
                XCTAssertEqual(fixture.capture.cleanupCount, 0, "\(event) \(phase)")
                XCTAssertTrue(fixture.analysis.cancelledReservations.isEmpty, "\(event) \(phase)")
                if phase == .initializing {
                    fixture.capture.finishPreparation()
                    fixture.analysis.finishReservation()
                    await Task.yield()
                }
                fixture.model.sceneDidBecomeActive()
                await fixture.waitForState(.preview)

                XCTAssertEqual(fixture.capture.currentZoom, 2.4, "\(event) \(phase)")
                XCTAssertNil(fixture.model.output, "\(event) \(phase)")
                if phase == .starting {
                    XCTAssertEqual(fixture.capture.discardCount, 1, "\(event) \(phase)")
                    await fixture.waitForDraftRemovalCount(1)
                }
            }
        }
    }

    func testInterruptionSuspendsAndRecoveryRestoresEveryPreStartPhase() async {
        for phase in CameraPreStartPhase.allCases {
            let fixture = CameraViewModelFixture()
            await fixture.enter(phase)

            fixture.capture.emit(.interrupted)
            XCTAssertEqual(fixture.model.state, .initializing, "\(phase)")
            XCTAssertNil(fixture.model.output, "\(phase)")
            if phase == .initializing {
                fixture.capture.finishPreparation()
                fixture.analysis.finishReservation()
                await Task.yield()
            }
            fixture.capture.emit(.recovered)
            await fixture.waitForState(.preview)

            XCTAssertNil(fixture.model.output, "\(phase)")
            XCTAssertTrue(fixture.analysis.cancelledReservations.isEmpty, "\(phase)")
        }
    }

    func testExitVisualDispositionHidesPreviewAndControlsExceptUploadSpinner() async {
        let initializing = CameraViewModelFixture()
        initializing.capture.suspendPreparation = true
        initializing.analysis.suspendReservation = true
        initializing.model.enter()
        initializing.model.close()
        XCTAssertEqual(initializing.model.visualState.previewOpacity, 0)
        XCTAssertFalse(initializing.model.visualState.showsInitializationSpinner)
        XCTAssertFalse(initializing.model.visualState.showsClose)
        XCTAssertEqual(initializing.model.visualState.recordControl, .hidden)
        initializing.analysis.finishReservation()
        initializing.capture.finishPreparation()

        let preview = CameraViewModelFixture()
        await preview.enterPreview()
        preview.model.close()
        XCTAssertEqual(preview.model.visualState.previewOpacity, 0)
        XCTAssertFalse(preview.model.visualState.showsClose)
        XCTAssertEqual(preview.model.visualState.recordControl, .hidden)

        let starting = CameraViewModelFixture()
        await starting.enterPreview()
        starting.model.recordButtonTapped()
        await starting.waitForCaptureStart()
        starting.model.close()
        XCTAssertEqual(starting.model.visualState.previewOpacity, 0)
        XCTAssertFalse(starting.model.visualState.showsClose)
        XCTAssertEqual(starting.model.visualState.recordControl, .hidden)

        let recording = CameraViewModelFixture()
        await recording.enterRecording()
        recording.model.recordButtonTapped()
        XCTAssertEqual(recording.model.visualState.previewOpacity, 0)
        XCTAssertFalse(recording.model.visualState.showsClose)
        XCTAssertEqual(recording.model.visualState.recordControl, .stoppingSpinner)
    }

    func testHostDisappearanceCleansEveryPhaseExactlyOnce() async {
        for phase in CameraHostedPhase.allCases {
            let fixture = CameraViewModelFixture()
            await fixture.enter(phase)

            fixture.model.hostDidDisappear()
            fixture.model.hostDidDisappear()
            await fixture.waitForExitSleep()

            XCTAssertEqual(fixture.capture.cleanupCount, 1, "\(phase)")
            XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1, "\(phase)")
            XCTAssertFalse(fixture.model.controlsEnabled, "\(phase)")
            if phase == .recording || phase == .starting {
                XCTAssertEqual(fixture.capture.discardCount, 1, "\(phase)")
            }
            if phase == .initializing {
                fixture.analysis.finishReservation()
                fixture.capture.finishPreparation()
            }
        }
    }

    func testDuplicateCloseAndHostDisappearWaitForDurableDiscardExactlyOnce() async {
        let fixture = CameraViewModelFixture()
        fixture.analysis.suspendDiscard = true
        await fixture.enterRecording()

        fixture.model.close()
        fixture.model.hostDidDisappear()
        await fixture.analysis.waitUntilDiscardStarted()

        XCTAssertEqual(fixture.model.state, .exiting)
        XCTAssertEqual(fixture.analysis.discardedDrafts.count, 1)
        XCTAssertEqual(fixture.capture.discardCount, 0)
        XCTAssertFalse(fixture.timing.exitSleepIsPending)

        fixture.analysis.finishDiscard()
        await fixture.waitForExitSleep()

        XCTAssertEqual(fixture.analysis.discardedDrafts.count, 1)
        XCTAssertEqual(fixture.capture.discardCount, 1)
    }

    func testOutputCanBeConsumedOnlyOnceAndTransferredTerminalDisappearIsNoOp() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()
        fixture.model.close()
        await fixture.waitForExitSleep()
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)

        XCTAssertNotNil(fixture.model.consumeOutputOnce())
        XCTAssertNil(fixture.model.consumeOutputOnce())
        fixture.model.hostDidDisappear()

        XCTAssertEqual(fixture.capture.cleanupCount, 1)
        XCTAssertEqual(fixture.resources.idleTimerReleaseCount, 1)
    }

    func testPinchIsAcceptedOnlyInIdlePreviewAndControlsKeepTheirOwnActions() async {
        let fixture = CameraViewModelFixture()
        await fixture.enterPreview()

        fixture.model.beginPinch()
        fixture.model.beginPinch()
        fixture.model.updatePinch(scale: 2.5)
        fixture.model.updatePinch(scale: 3)
        fixture.model.endPinch()

        XCTAssertEqual(fixture.capture.beginZoomCount, 1)
        XCTAssertEqual(fixture.capture.zoomScales, [2.5, 3])
        XCTAssertEqual(fixture.capture.endZoomCount, 1)
        fixture.model.recordButtonTapped()
        await fixture.waitForCaptureStart()
        fixture.model.beginPinch()
        fixture.model.updatePinch(scale: 3)
        fixture.model.endPinch()

        XCTAssertEqual(fixture.capture.beginZoomCount, 1)
        XCTAssertEqual(fixture.capture.zoomScales, [2.5, 3])
        XCTAssertEqual(fixture.capture.endZoomCount, 1)
        XCTAssertEqual(fixture.model.state, .starting)
    }

    private func assertHome(
        _ output: CameraNavigationOutput?,
        toast expectedToast: CameraToast?,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case let .home(toast) = output else {
            XCTFail("Expected Home output", file: file, line: line)
            return
        }
        XCTAssertEqual(toast, expectedToast, file: file, line: line)
    }

    @discardableResult
    private func assertUpload(
        _ output: CameraNavigationOutput?,
        toast expectedToast: CameraToast?,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> CameraUploadPreparation {
        guard case let .upload(preparation, toast) = output else {
            XCTFail("Expected Upload output", file: file, line: line)
            throw CameraViewModelTestError.missingUpload
        }
        XCTAssertEqual(toast, expectedToast, file: file, line: line)
        return preparation
    }

    private func assertUploadAfterExit(
        _ fixture: CameraViewModelFixture,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> CameraUploadPreparation {
        fixture.timing.resume(duration: .milliseconds(200))
        await fixture.waitForState(.terminal)
        guard case let .upload(preparation, toast) = fixture.model.output else {
            XCTFail("Expected Upload output", file: file, line: line)
            throw CameraViewModelTestError.missingUpload
        }
        XCTAssertNil(toast, file: file, line: line)
        return preparation
    }
}

private enum CameraViewModelTestError: Error {
    case capacityRead
    case missingUpload
    case start
}

private final class CameraWeakBox<Value: AnyObject> {
    weak var value: Value?

    init(_ value: Value) {
        self.value = value
    }
}

private enum CameraPreStartSuspensionEvent: CaseIterable {
    case background
    case lock

    @MainActor
    func send(to model: CameraViewModel) {
        switch self {
        case .background: model.sceneDidEnterBackground()
        case .lock: model.deviceDidLock()
        }
    }
}

private enum CameraPreStartPhase: CaseIterable {
    case initializing
    case preview
    case starting
}

private enum CameraHostedPhase: CaseIterable {
    case initializing
    case preview
    case starting
    case recording
}

@MainActor
private final class CameraViewModelFixture {
    let capture = CameraCaptureFake()
    let analysis = CameraAnalysisFake()
    let storage = CameraStorageFake()
    let timing = CameraTimingFake()
    let clock = CameraClockFake()
    let haptics = CameraHapticsFake()
    let resources = CameraResourceFake()
    let backgroundTasks = CameraFinalizationBackgroundTaskFake()
    private(set) var model: CameraViewModel!

    init() {
        model = CameraViewModel(
            capture: capture,
            configuration: makeCameraConfiguration(),
            orientation: .landscapeRight,
            identity: analysis.identity,
            storage: storage,
            analysis: analysis.operations,
            timing: timing.dependencies,
            clock: clock.dependencies,
            haptics: haptics.dependencies,
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            releaseIdleTimer: { [resources] in resources.releaseIdleTimer() }
        )
    }

    func enterPreview() async {
        model.enter()
        await waitForState(.preview)
    }

    func enterRecording() async {
        await enterPreview()
        clock.hostTime = CMTime(seconds: 10, preferredTimescale: 600)
        model.recordButtonTapped()
        await waitForCaptureStart()
        capture.markRecordingStarted(at: clock.hostTime)
        await waitForState(.recording)
    }

    func enter(_ phase: CameraPreStartPhase) async {
        switch phase {
        case .initializing:
            capture.suspendPreparation = true
            analysis.suspendReservation = true
            model.enter()
            await capture.waitUntilPreparationStarted()
            await analysis.waitUntilReservationStarted()
        case .preview:
            await enterPreview()
        case .starting:
            await enterPreview()
            model.recordButtonTapped()
            await waitForCaptureStart()
        }
    }

    func enter(_ phase: CameraHostedPhase) async {
        switch phase {
        case .initializing:
            capture.suspendPreparation = true
            analysis.suspendReservation = true
            model.enter()
            await capture.waitUntilPreparationStarted()
            await analysis.waitUntilReservationStarted()
        case .preview:
            await enterPreview()
        case .starting:
            await enterPreview()
            model.recordButtonTapped()
            await waitForCaptureStart()
        case .recording:
            await enterRecording()
        }
    }

    func releaseModel() {
        model = nil
    }

    func waitForState(_ expected: CameraState) async {
        for _ in 0..<500 where model.state != expected { await Task.yield() }
        XCTAssertEqual(model.state, expected)
    }

    func waitForCaptureStart() async {
        for _ in 0..<500 where capture.startedDrafts.isEmpty { await Task.yield() }
        XCTAssertEqual(capture.startedDrafts.count, 1)
    }

    func waitForExitSleep() async {
        for _ in 0..<500 where !timing.exitSleepIsPending { await Task.yield() }
        XCTAssertTrue(timing.exitSleepIsPending)
    }

    func waitForStorageSleepCount(_ count: Int) async {
        for _ in 0..<500 where timing.storageDurations.count < count { await Task.yield() }
        XCTAssertEqual(timing.storageDurations.count, count)
    }

    func waitForStorageReadCount(_ count: Int) async {
        for _ in 0..<500 where storage.readCount < count { await Task.yield() }
        XCTAssertEqual(storage.readCount, count)
    }

    func waitForDraftRemovalCount(_ count: Int) async {
        for _ in 0..<500 where analysis.removedDrafts.count < count { await Task.yield() }
        XCTAssertEqual(analysis.removedDrafts.count, count)
    }
}

@MainActor
private final class CameraCaptureFake: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?
    var previewSession: AVCaptureSession? = AVCaptureSession()
    var isReady = false
    var isRecording = false
    var currentZoom: CGFloat = 1
    var recordingBoundaryState = RecordingCaptureBoundaryState()
    var suspendPreparation = false
    var preparationError: (any Error)?
    var startError: (any Error)?
    var stopReturnsHandle = true
    var onResolveTerminal: ((CameraCaptureFake) -> Void)?
    private(set) var prepareCount = 0
    private(set) var startedDrafts: [RecordingDraft] = []
    private(set) var stopBoundaries: [CMTime] = []
    private(set) var discardCount = 0
    private(set) var cleanupCount = 0
    private(set) var beginZoomCount = 0
    private(set) var endZoomCount = 0
    private(set) var zoomScales: [CGFloat] = []
    private var preparationStarted = false
    private var preparationContinuation: CheckedContinuation<Void, Never>?
    private var finalizer: CameraFinalizationFake!

    var finalizationHandle: RecordingFinalizationHandle { finalizer.handle }

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        prepareCount += 1
        preparationStarted = true
        if let preparationError { throw preparationError }
        if suspendPreparation {
            await withCheckedContinuation { preparationContinuation = $0 }
        }
        try Task.checkCancellation()
        isReady = true
    }

    func startRecording(draft: RecordingDraft) throws -> Bool {
        if let startError { throw startError }
        startedDrafts.append(draft)
        return true
    }

    func stop(boundary: CMTime) -> RecordingFinalizationHandle? {
        stopBoundaries.append(boundary)
        isRecording = false
        guard stopReturnsHandle else { return nil }
        finalizer = CameraFinalizationFake(boundary: boundary)
        return finalizer.handle
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        if let accepted = recordingBoundaryState.terminalEvent { return accepted }
        recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: recordingBoundaryState.commonStartHostTime,
            terminalEvent: candidate
        )
        return candidate
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        let action = onResolveTerminal
        onResolveTerminal = nil
        action?(self)
        _ = acceptTerminalEvent(candidate)
        return recordingBoundaryState
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {
        guard recordingBoundaryState.terminalEvent == expected else { return }
        recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: recordingBoundaryState.commonStartHostTime
        )
    }

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        let candidate = RecordingTerminalEvent(reason: .userStop)
        guard recordingBoundaryState.commonStartHostTime != nil else {
            return RecordingCaptureUserStopResult(
                boundaryState: recordingBoundaryState,
                finalizationHandle: nil
            )
        }
        _ = acceptTerminalEvent(candidate)
        guard recordingBoundaryState.terminalEvent == candidate else {
            return RecordingCaptureUserStopResult(
                boundaryState: recordingBoundaryState,
                finalizationHandle: nil
            )
        }
        return RecordingCaptureUserStopResult(
            boundaryState: recordingBoundaryState,
            finalizationHandle: stop(boundary: boundary)
        )
    }

    func establishCommonStart(at hostTime: CMTime) {
        recordingBoundaryState = RecordingCaptureBoundaryState(
            commonStartHostTime: hostTime,
            terminalEvent: recordingBoundaryState.terminalEvent
        )
    }

    func discard() {
        discardCount += 1
        isRecording = false
    }

    func beginZoomGesture() {
        beginZoomCount += 1
    }

    func updateZoomGesture(scale: CGFloat) throws {
        zoomScales.append(scale)
        currentZoom = min(max(scale, 1), 3)
    }

    func endZoomGesture() {
        endZoomCount += 1
    }

    func cleanup() async {
        cleanupCount += 1
        isReady = false
    }

    func emit(_ event: CameraCaptureRuntimeEvent) {
        runtimeEventHandler?(event)
    }

    func markRecordingStarted(at hostTime: CMTime) {
        isRecording = true
        establishCommonStart(at: hostTime)
        runtimeEventHandler?(.recordingStarted(hostTime))
    }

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
private final class CameraAnalysisFake {
    let identity = UserSessionIdentity(userID: "camera-user", generation: 7)
    let reservation: AnalysisCameraReservation
    var suspendReservation = false
    var suspendDraft = false
    var suspendDiscard = false
    var discardResult = true
    private(set) var beginReservationCount = 0
    private(set) var cancelledReservations: [AnalysisCameraReservation] = []
    private(set) var createdDrafts: [RecordingDraftPaths] = []
    private(set) var removedDrafts: [RecordingDraftPaths] = []
    private(set) var discardedDrafts: [RecordingDraftPaths] = []
    private var reservationStarted = false
    private var reservationContinuation: CheckedContinuation<Void, Never>?
    private var draftStarted = false
    private var draftContinuation: CheckedContinuation<Void, Never>?
    private var discardStarted = false
    private var discardContinuation: CheckedContinuation<Void, Never>?

    init() {
        reservation = AnalysisCameraReservation(
            token: UUID(uuidString: "40000000-0000-0000-0000-000000000001")!,
            identity: identity
        )
    }

    var operations: CameraAnalysisOperations {
        CameraAnalysisOperations(
            beginReservation: { [self] in
                beginReservationCount += 1
                reservationStarted = true
                if suspendReservation {
                    await withCheckedContinuation { reservationContinuation = $0 }
                }
                return reservation
            },
            cancelReservation: { [self] reservation in
                cancelledReservations.append(reservation)
            },
            createDraft: { [self] startedAt, identity in
                draftStarted = true
                if suspendDraft {
                    await withCheckedContinuation { draftContinuation = $0 }
                }
                let draft = RecordingDraft(
                    sessionID: UUID(),
                    ownerUserID: identity.userID,
                    userSessionGeneration: identity.generation,
                    startedAt: startedAt
                )
                let directory = URL(fileURLWithPath: "/tmp/\(draft.sessionID.uuidString)")
                let paths = RecordingDraftPaths(
                    draft: draft,
                    directory: directory,
                    manifest: directory.appendingPathComponent(".recording-draft.json"),
                    output: directory.appendingPathComponent(draft.outputFileName)
                )
                createdDrafts.append(paths)
                return paths
            },
            removeDraft: { [self] paths, _ in
                removedDrafts.append(paths)
            },
            discardDraft: { [self] paths, _ in
                discardedDrafts.append(paths)
                discardStarted = true
                if suspendDiscard {
                    await withCheckedContinuation { discardContinuation = $0 }
                }
                return discardResult
            }
        )
    }

    func waitUntilReservationStarted() async {
        for _ in 0..<500 where !reservationStarted { await Task.yield() }
        XCTAssertTrue(reservationStarted)
    }

    func finishReservation() {
        suspendReservation = false
        reservationContinuation?.resume()
        reservationContinuation = nil
    }

    func waitUntilDraftStarted() async {
        for _ in 0..<500 where !draftStarted { await Task.yield() }
        XCTAssertTrue(draftStarted)
    }

    func finishDraft() {
        suspendDraft = false
        draftContinuation?.resume()
        draftContinuation = nil
    }


    func waitUntilDiscardStarted() async {
        for _ in 0..<500 where !discardStarted { await Task.yield() }
        XCTAssertTrue(discardStarted)
    }

    func finishDiscard() {
        suspendDiscard = false
        discardContinuation?.resume()
        discardContinuation = nil
    }
}

@MainActor
private final class CameraStorageFake: RecordingCapacityReading {
    var results: [Result<Int64?, any Error>] = [.success(Int64.max)]
    private(set) var readCount = 0

    func availableCapacityForImportantUsage() async throws -> Int64? {
        let index = min(readCount, results.count - 1)
        readCount += 1
        return try results[index].get()
    }
}

private final class CameraTimingFake: @unchecked Sendable {
    private struct PendingSleep {
        let id: UUID
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var continuations: [Duration: [PendingSleep]] = [:]
    private var durations: [Duration] = []

    var dependencies: CameraTiming {
        CameraTiming { [self] duration in
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    lock.withLock {
                        durations.append(duration)
                        continuations[duration, default: []].append(
                            PendingSleep(id: id, continuation: continuation)
                        )
                    }
                }
            } onCancel: {
                cancel(id: id, duration: duration)
            }
        }
    }

    var storageDurations: [Duration] {
        lock.withLock { durations.filter { $0 == .seconds(1) } }
    }

    var exitSleepIsPending: Bool {
        lock.withLock { !(continuations[.milliseconds(200)] ?? []).isEmpty }
    }

    func waitUntilPending(_ duration: Duration) async {
        for _ in 0..<500 {
            if lock.withLock({ !(continuations[duration] ?? []).isEmpty }) { return }
            await Task.yield()
        }
        XCTFail("Expected pending sleep for \(duration)")
    }

    func resume(duration: Duration) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard var pending = continuations[duration], !pending.isEmpty else { return nil }
            let continuation = pending.removeFirst().continuation
            continuations[duration] = pending
            return continuation
        }
        continuation?.resume()
    }

    private func cancel(id: UUID, duration: Duration) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard var pending = continuations[duration],
                  let index = pending.firstIndex(where: { $0.id == id }) else {
                return nil
            }
            let continuation = pending.remove(at: index).continuation
            continuations[duration] = pending
            return continuation
        }
        continuation?.resume(throwing: CancellationError())
    }
}

@MainActor
private final class CameraClockFake {
    var hostTime = CMTime.zero
    var date = Date(timeIntervalSince1970: 1_700_000_000)

    var dependencies: CameraClock {
        CameraClock(hostTime: { [self] in hostTime }, date: { [self] in date })
    }
}

@MainActor
private final class CameraHapticsFake {
    private(set) var lightCount = 0
    var onLight: (() -> Void)?

    var dependencies: CameraHaptics {
        CameraHaptics(light: { [self] in
            lightCount += 1
            onLight?()
        })
    }
}

@MainActor
private final class CameraFinalizationBackgroundTaskFake {
    private(set) var beginCount = 0
    private(set) var endCount = 0
    private var expiration: RecordingFinalizationBackgroundTasks.Expiration?

    var dependencies: RecordingFinalizationBackgroundTasks {
        RecordingFinalizationBackgroundTasks { [weak self] expiration in
            guard let self else { return nil }
            beginCount += 1
            self.expiration = expiration
            return { [weak self] in self?.endCount += 1 }
        }
    }

    func expire() {
        expiration?()
        expiration = nil
    }
}

@MainActor
private final class CameraResourceFake {
    private(set) var idleTimerReleaseCount = 0

    func releaseIdleTimer() {
        idleTimerReleaseCount += 1
    }
}

private final class CameraFinalizationFake: @unchecked Sendable {
    let handle: RecordingFinalizationHandle
    private let writer: RecordingWriter<Int>

    init(boundary: CMTime) {
        let video = RecordingWriterInput<Int>(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        )
        let audio = RecordingWriterInput<Int>(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        )
        writer = RecordingWriter(
            videoInput: video,
            audioInput: audio,
            assetWriter: RecordingAssetWriterAdapter(
                startSession: { _ in },
                endSession: { _ in },
                finishWriting: { _ in }
            )
        )
        handle = writer.requestStop(boundary: boundary)
        writer.completeAcceptedVideoFlush()
    }
}

private func makeCameraConfiguration() -> RecordingConfiguration {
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
