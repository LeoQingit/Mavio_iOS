import AVFoundation
import CoreMedia
import Foundation
import XCTest
@testable import Mavio

@MainActor
final class RecordingIntegrationTests: XCTestCase {
    func testDeletionFreezeRejectsNewRecordingButKeepsAlreadyAdmittedIdentityReadable() async throws {
        let userCore = UserCore()
        await userCore.update(token: Token(token: "account-token"))
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let gate = RecordingIntegrationEntryGate(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )
        let flow = RecordingFlow(
            userIDProvider: { await userCore.currentIdentity()?.userID },
            identityProvider: { await userCore.currentIdentity() },
            writeIdentityProvider: { await userCore.currentAccountWriteIdentity() },
            gateFactory: { _ in gate },
            guideMarker: RecordingIntegrationGuideMarker(),
            orientationController: RecordingIntegrationOrientation(),
            sleeper: RecordingIntegrationSleeper()
        )

        await flow.start(source: .home)
        XCTAssertEqual(flow.cameraIdentity, identity)
        let deletionAdmission = await userCore.beginAccountDeletion()
        let readableIdentity = await userCore.currentIdentity()
        let writeIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(deletionAdmission, identity)
        XCTAssertEqual(flow.cameraIdentity, identity, "already-admitted work keeps its capture")
        XCTAssertEqual(readableIdentity, identity)
        XCTAssertNil(writeIdentity)

        await flow.teardown()
        await flow.start(source: .home)

        XCTAssertNil(flow.cameraIdentity)
        XCTAssertEqual(flow.output, .entryFailed(.home))
    }

    func testEntryGateProbesOnceAndCameraReceivesExactSelectedConfiguration() async throws {
        let configuration = integrationConfiguration(.hevc1080p30VBR)
        let capability = RecordingIntegrationCapabilityChecker(configuration: configuration)
        let gate = RecordingEntryGate(
            userID: "user-a",
            capacityReader: RecordingIntegrationStorage(),
            permissionAuthorizer: RecordingIntegrationPermissionAuthorizer(),
            capabilityChecker: capability,
            guideStateReader: RecordingIntegrationGuideReader(),
            settingsOpener: RecordingIntegrationSettingsOpener()
        )
        let orientation = RecordingIntegrationOrientation()
        let flow = RecordingFlow(
            userIDProvider: { "user-a" },
            gateFactory: { _ in gate },
            guideMarker: RecordingIntegrationGuideMarker(),
            orientationController: orientation,
            sleeper: RecordingIntegrationSleeper()
        )
        let analysis = RecordingIntegrationAnalysisProbe(
            identity: UserSessionIdentity(userID: "user-a", generation: 1)
        )
        let factory = RecordingIntegrationCameraFactory(
            analysis: analysis,
            releaseIdleTimer: { flow.releaseIdleTimer() }
        )
        let integration = RecordingIntegrationController(
            flow: flow,
            identityProvider: { UserSessionIdentity(userID: "user-a", generation: 1) },
            cameraFactory: { configuration, orientation, identity in
                factory.make(
                    configuration: configuration,
                    orientation: orientation,
                    identity: identity
                )
            },
            beginRecordedPreparation: { _ in throw RecordingIntegrationError.unexpectedDraft },
            showHome: {},
            showUpload: { _ in },
            presentToast: { _ in },
            coordinatorDidEnterBackground: {},
            coordinatorDidBecomeActive: {}
        )

        await flow.start(source: .home)
        await integration.synchronizeCameraRoute()

        let counts = await capability.counts()
        XCTAssertEqual(counts.configuration, 1)
        XCTAssertEqual(counts.capability, 0)
        let received = try XCTUnwrap(factory.configurations.first)
        XCTAssertEqual(factory.configurations.count, 1)
        XCTAssertEqual(received.videoMode, configuration.videoMode)
        XCTAssertEqual(received.captureFormat, configuration.captureFormat)
        XCTAssertEqual(received.rateControl, configuration.rateControl)
    }

    func testGuideDoesNotCreateCameraOrReserveAnalysis() async {
        let configuration = integrationConfiguration(.hevc1080p60VBR)
        let harness = makeHarness(
            decision: .showGuide,
            configuration: configuration
        )

        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()

        XCTAssertEqual(harness.flow.route, .guide(.mountItHigh))
        XCTAssertEqual(harness.cameraFactory.invocationCount, 0)
        XCTAssertEqual(harness.analysis.reservationCount, 0)
    }

    func testCameraAttemptUsesSelectedConfigurationAndCreatesOneViewModel() async throws {
        let configuration = integrationConfiguration(.hevc1080p30CBR)
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: configuration
        )

        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let first = try XCTUnwrap(harness.integration.cameraViewModel)
        await harness.integration.synchronizeCameraRoute()
        let second = try XCTUnwrap(harness.integration.cameraViewModel)
        first.enter()
        await Task.yield()

        XCTAssertTrue(first === second)
        XCTAssertEqual(harness.cameraFactory.invocationCount, 1)
        XCTAssertEqual(harness.cameraFactory.configurations.map(\.videoMode), [.hevc1080p30CBR])
        XCTAssertEqual(harness.analysis.reservationCount, 1)
    }

    func testConcurrentCameraSynchronizationCreatesOneViewModelAndReservation() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(identity)
        let harness = makeHarness(
            identity: identity,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )
        await harness.flow.start(source: .home)
        await identityProbe.suspendNextCurrent()

        let firstSynchronization = Task {
            await harness.integration.synchronizeCameraRoute()
        }
        await identityProbe.waitUntilCurrentIsSuspended()
        let secondSynchronization = Task {
            await harness.integration.synchronizeCameraRoute()
        }
        await Task.yield()
        await identityProbe.releaseCurrent()
        await firstSynchronization.value
        await secondSynchronization.value

        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        model.enter()
        for _ in 0..<100 where harness.analysis.reservationCount == 0 {
            await Task.yield()
        }

        XCTAssertEqual(harness.cameraFactory.invocationCount, 1)
        XCTAssertEqual(harness.analysis.reservationCount, 1)
    }

    func testLockedLandscapeChoiceIsPassedToCameraFactory() async {
        let configuration = integrationConfiguration(.hevc1080p60CBR)
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: configuration
        )
        harness.flow.recordRecentLandscape(.landscapeLeft)

        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()

        XCTAssertEqual(harness.cameraFactory.orientations, [.landscapeLeft])
    }

    func testRouteObserverWaitsForEstablishedLandscapeBeforeCreatingCamera() async {
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR)
        )
        harness.flow.recordRecentLandscape(.landscapeLeft)
        harness.orientation.suspendNextLandscapeEntry()
        let entry = Task { await harness.flow.start(source: .home) }
        await harness.orientation.waitUntilLandscapeEntryIsSuspended()

        XCTAssertEqual(harness.flow.route, .camera(.initializing))
        await harness.integration.synchronizeCameraRoute()
        XCTAssertEqual(harness.cameraFactory.invocationCount, 0)

        harness.orientation.releaseLandscapeEntry()
        await entry.value
        await harness.integration.synchronizeCameraRoute()
        await harness.integration.synchronizeCameraRoute()

        XCTAssertEqual(harness.cameraFactory.orientations, [.landscapeLeft])
    }

    func testCameraTerminalReleasesIdleTimerBeforePortraitTransitionExactlyOnce() async throws {
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR)
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        harness.orientation.events?.reset()

        model.hostDidDisappear()
        model.hostDidDisappear()

        XCTAssertEqual(harness.orientation.events?.events, [.releaseIdleTimer])
        XCTAssertEqual(harness.orientation.lockedLandscape, .landscapeRight)

        await harness.flow.completeCameraTransition()
        await harness.flow.completeCameraTransition()

        XCTAssertEqual(
            harness.orientation.events?.events,
            [.releaseIdleTimer, .restorePortrait]
        )
        XCTAssertNil(harness.orientation.lockedLandscape)
    }

    func testUploadBeginsPreparationAndRoutesBeforeWriterCompletionExactlyOnce() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let configuration = integrationConfiguration(.hevc1080p60CBR)
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: identity,
            decision: .enterCamera,
            configuration: configuration,
            events: events
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        events.reset()
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: identity)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: identity),
            terminalEvent: RecordingTerminalEvent(reason: .lowStorage),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )

        await harness.integration.handleCameraOutput(
            .upload(preparation, toast: .recordingStoppedLowStorage),
            from: model
        )
        await harness.integration.handleCameraOutput(
            .upload(preparation, toast: .recordingStoppedLowStorage),
            from: model
        )

        XCTAssertFalse(finalization.handle.isCompleted)
        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showUpload(paths.draft.sessionID),
            .presentToast(.recordingStoppedLowStorage),
            .beginPreparation(paths.draft.sessionID)
        ])
        XCTAssertNil(harness.integration.cameraViewModel)
        await finalization.fail()
    }

    func testUploadTransitionAndRouteCompleteBeforeRecordedPreparationBegins() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let events = RecordingIntegrationEventProbe()
        let gate = RecordingIntegrationPreparationGate()
        let harness = makeHarness(
            identity: identity,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events,
            beginRecordedPreparation: { preparation in
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                await gate.suspend()
                return preparation.draftPaths.draft.sessionID
            }
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: identity)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: identity),
            terminalEvent: RecordingTerminalEvent(reason: .lowStorage),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        events.reset()

        let handling = Task {
            await harness.integration.handleCameraOutput(
                .upload(preparation, toast: .recordingStoppedLowStorage),
                from: model
            )
        }
        await gate.waitUntilSuspended()

        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showUpload(paths.draft.sessionID),
            .presentToast(.recordingStoppedLowStorage),
            .beginPreparation(paths.draft.sessionID)
        ])

        gate.release()
        await handling.value
        XCTAssertEqual(events.events.filter { $0 == .showUpload(paths.draft.sessionID) }.count, 1)
        await finalization.fail()
    }

    func testCurrentRecordedPreparationFailureReturnsHomeAndPresentsFailureOnce() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: identity,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events,
            beginRecordedPreparation: { preparation in
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                throw RecordingIntegrationError.unexpectedDraft
            }
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: identity)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: identity),
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        events.reset()

        await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)
        await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)

        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showUpload(paths.draft.sessionID),
            .beginPreparation(paths.draft.sessionID),
            .showHome,
            .presentToast(.recordingFailed)
        ])
        await finalization.fail()
    }

    func testStaleRecordedPreparationFailurePresentsNothingAfterUploadRoute() async throws {
        let original = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(original)
        let events = RecordingIntegrationEventProbe()
        let gate = RecordingIntegrationPreparationGate()
        let harness = makeHarness(
            identity: original,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events,
            beginRecordedPreparation: { preparation in
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                await gate.suspend()
                throw RecordingIntegrationError.unexpectedDraft
            }
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: original)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: original),
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        events.reset()
        let handling = Task {
            await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)
        }
        await gate.waitUntilSuspended()

        await identityProbe.set(UserSessionIdentity(userID: "user-b", generation: 2))
        gate.release()
        await handling.value

        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showUpload(paths.draft.sessionID),
            .beginPreparation(paths.draft.sessionID)
        ])
        await finalization.fail()
    }

    func testPriorAttemptPreparationFailureDoesNotReplaceNewRecordingAttempt() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let events = RecordingIntegrationEventProbe()
        let gate = RecordingIntegrationPreparationGate()
        let harness = makeHarness(
            identity: identity,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events,
            beginRecordedPreparation: { preparation in
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                await gate.suspend()
                throw RecordingIntegrationError.unexpectedDraft
            }
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: identity)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: identity),
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        let handling = Task {
            await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)
        }
        await gate.waitUntilSuspended()

        harness.flow.cancel()
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let replacementModel = try XCTUnwrap(harness.integration.cameraViewModel)
        XCTAssertFalse(replacementModel === model)
        XCTAssertNotNil(harness.flow.cameraAttemptID)
        events.reset()

        gate.release()
        await handling.value

        XCTAssertFalse(events.events.contains(.showHome))
        XCTAssertFalse(events.events.contains(.presentToast(.recordingFailed)))
        XCTAssertNotNil(harness.flow.cameraAttemptID)
        XCTAssertTrue(harness.integration.cameraViewModel === replacementModel)
        await finalization.fail()
    }

    func testNewAttemptDuringPostTransitionIdentityCheckSuppressesOldUploadRoute() async throws {
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(identity)
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: identity,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: identity)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: identity),
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        harness.orientation.suspendNextPortraitRestore()
        let handling = Task {
            await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)
        }
        await harness.orientation.waitUntilPortraitRestoreIsSuspended()
        await identityProbe.suspendNextCurrent()
        harness.orientation.releasePortraitRestore()
        await identityProbe.waitUntilCurrentIsSuspended()

        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let replacementModel = try XCTUnwrap(harness.integration.cameraViewModel)
        XCTAssertFalse(replacementModel === model)
        events.reset()

        await identityProbe.releaseCurrent()
        await handling.value

        XCTAssertFalse(events.events.contains(.showUpload(paths.draft.sessionID)))
        XCTAssertFalse(events.events.contains(.beginPreparation(paths.draft.sessionID)))
        XCTAssertTrue(harness.integration.cameraViewModel === replacementModel)
        await finalization.fail()
    }

    func testUploadIntegrationPromotesThroughCoordinatorBeforeWriterCompletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordingFinalizationRegistry: RecordingFinalizationRegistry()
        )
        let reservationValue = await coordinator.beginCameraReservation(
            expectedIdentity: identity
        )
        let reservation = try XCTUnwrap(reservationValue)
        let paths = try await coordinator.createRecordingDraft(
            startedAt: Date(),
            identity: identity
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: identity,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events,
            beginRecordedPreparation: { preparation in
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                return try await coordinator.beginRecordedSourcePreparation(preparation)
            }
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        events.reset()
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )

        await harness.integration.handleCameraOutput(.upload(preparation, toast: nil), from: model)

        XCTAssertFalse(finalization.handle.isCompleted)
        XCTAssertEqual(
            coordinator.session(id: paths.draft.sessionID)?.resolvedPhase,
            .preparingVideo
        )
        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showUpload(paths.draft.sessionID),
            .beginPreparation(paths.draft.sessionID)
        ])
        await finalization.fail()
        await coordinator.waitForScheduling()
    }

    func testPermissionAlertRemainsPortraitAndProfileGuideNeverCreatesCamera() async {
        let alert = RecordingPermissionAlert(title: "Camera", message: "Denied")
        let home = makeHarness(
            decision: .permissionAlert(alert),
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )

        await home.flow.start(source: .home)
        await home.integration.synchronizeCameraRoute()

        XCTAssertEqual(home.flow.route, .permissionAlert(alert))
        XCTAssertNil(home.orientation.lockedLandscape)
        XCTAssertEqual(home.cameraFactory.invocationCount, 0)

        let profile = makeHarness(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )
        await profile.flow.start(source: .profile)
        await profile.integration.synchronizeCameraRoute()
        XCTAssertEqual(profile.flow.route, .guide(.mountItHigh))
        XCTAssertEqual(profile.cameraFactory.invocationCount, 0)
    }

    func testProfileGuideCompletionReturnsToProfileWithoutCreatingCamera() async {
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )

        await harness.flow.start(source: .profile)

        for expectedPage in [RecordingGuidePage.fillTheFrame, .betterResults] {
            await harness.flow.advanceGuide()
            guard let transition = harness.flow.guideTransition else {
                XCTFail("Expected transition to \(expectedPage)")
                return
            }
            XCTAssertEqual(transition.toPage, expectedPage)
            harness.flow.completeGuideTransition(id: transition.id)
        }

        await harness.flow.advanceGuide()
        await harness.integration.synchronizeCameraRoute()

        XCTAssertEqual(harness.flow.output, .returned(.profile))
        XCTAssertEqual(harness.cameraFactory.invocationCount, 0)
        XCTAssertNil(harness.orientation.lockedLandscape)
    }

    func testStaleCameraOutputCannotBeginPreparationOrNavigateUpload() async throws {
        let original = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(original)
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: original,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: original)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: original),
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        events.reset()
        await identityProbe.set(UserSessionIdentity(userID: "user-a", generation: 2))

        await harness.integration.handleCameraOutput(
            .upload(preparation, toast: nil),
            from: model
        )

        XCTAssertEqual(events.events, [.restorePortrait, .showHome])
        XCTAssertNil(harness.integration.cameraViewModel)
        await finalization.fail()
    }

    func testIdentityChangeDuringEntryChecksCannotCreateCameraForReplacementAccount() async {
        let original = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(original)
        let harness = makeHarness(
            identity: original,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR)
        )
        harness.entryGate.suspendNextBegin()
        let entry = Task { await harness.flow.start(source: .home) }
        await harness.entryGate.waitUntilBeginIsSuspended()

        await identityProbe.set(UserSessionIdentity(userID: "user-b", generation: 2))
        harness.entryGate.releaseBegin()
        await entry.value
        await harness.integration.synchronizeCameraRoute()

        XCTAssertEqual(harness.flow.output, .entryFailed(.home))
        XCTAssertEqual(harness.cameraFactory.invocationCount, 0)
        XCTAssertNil(harness.integration.cameraViewModel)
    }

    func testCapturedCameraIdentityCannotReserveReplacementAccount() async {
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let originalValue = await userCore.currentIdentity()
        let original = try! XCTUnwrap(originalValue)
        let coordinator = AnalysisSessionCoordinator(userCore: userCore)
        await userCore.update(user: User(id: "user-b"))

        let reservation = await coordinator.beginCameraReservation(expectedIdentity: original)

        XCTAssertNil(reservation)
    }

    func testIdentityChangeDuringPortraitRestoreCannotNavigateOldUpload() async throws {
        let original = UserSessionIdentity(userID: "user-a", generation: 1)
        let identityProbe = RecordingIntegrationIdentityProbe(original)
        let events = RecordingIntegrationEventProbe()
        let harness = makeHarness(
            identity: original,
            identityProbe: identityProbe,
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR),
            events: events
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        let finalization = RecordingFinalizationTestDriver(commonEnd: integrationTime(3))
        let paths = try integrationDraftPaths(identity: original)
        defer { try? FileManager.default.removeItem(at: paths.directory) }
        let preparation = CameraUploadPreparation(
            draftPaths: paths,
            finalizationHandle: finalization.handle,
            reservation: AnalysisCameraReservation(token: UUID(), identity: original),
            terminalEvent: RecordingTerminalEvent(reason: .lowStorage),
            stopBoundary: integrationTime(3),
            provisionalDuration: integrationTime(3)
        )
        events.reset()
        harness.orientation.suspendNextPortraitRestore()
        let handling = Task {
            await harness.integration.handleCameraOutput(
                .upload(preparation, toast: .recordingStoppedLowStorage),
                from: model
            )
        }
        await harness.orientation.waitUntilPortraitRestoreIsSuspended()

        await identityProbe.set(UserSessionIdentity(userID: "user-b", generation: 2))
        harness.orientation.releasePortraitRestore()
        await handling.value

        XCTAssertEqual(events.events, [
            .restorePortrait,
            .showHome
        ])
        XCTAssertNil(harness.integration.cameraViewModel)
        await finalization.fail()
    }

    func testScenePhaseNotificationsReachCameraAndCoordinatorExactlyOnce() async throws {
        let harness = makeHarness(
            decision: .enterCamera,
            configuration: integrationConfiguration(.hevc1080p60CBR)
        )
        await harness.flow.start(source: .home)
        await harness.integration.synchronizeCameraRoute()
        let model = try XCTUnwrap(harness.integration.cameraViewModel)
        model.enter()
        for _ in 0..<100 where model.state != .preview { await Task.yield() }
        XCTAssertEqual(model.state, .preview)

        harness.integration.applicationPhaseChanged(.inactive)
        harness.integration.applicationPhaseChanged(.background)
        XCTAssertEqual(model.state, .initializing)
        XCTAssertEqual(harness.lifecycle.backgroundCount, 1)

        harness.integration.applicationPhaseChanged(.active)
        harness.integration.applicationPhaseChanged(.active)
        for _ in 0..<100 where model.state != .preview { await Task.yield() }
        XCTAssertEqual(model.state, .preview)
        XCTAssertEqual(harness.lifecycle.foregroundCount, 1)
    }

    func testLifecycleDeliveryDoesNotDirectlyResumeSettingsGate() async {
        let alert = RecordingPermissionAlert(title: "Camera", message: "Denied")
        let harness = makeHarness(
            decision: .permissionAlert(alert),
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )
        await harness.flow.start(source: .home)

        harness.integration.applicationPhaseChanged(.inactive)
        harness.integration.applicationPhaseChanged(.active)

        XCTAssertEqual(harness.lifecycle.backgroundCount, 1)
        XCTAssertEqual(harness.lifecycle.foregroundCount, 1)
        XCTAssertEqual(harness.entryGate.resumeCallCount, 0)
        XCTAssertEqual(harness.flow.route, .permissionAlert(alert))
    }

    func testFlowOutputDispositionPresentsEveryEntryFailureAndPreservesSource() {
        let cases: [(RecordingFlowOutput, RecordingSource, String?)] = [
            (.returned(.home), .home, nil),
            (.returned(.profile), .profile, nil),
            (.notEnoughStorage, .home, "Not Enough Storage"),
            (.cameraUnavailable, .home, "Camera Unavailable"),
            (.microphoneUnavailable, .home, "Microphone Unavailable"),
            (.entryFailed(.profile), .profile, "Recording Failed")
        ]

        for (output, expectedSource, expectedPresentation) in cases {
            let disposition = RecordingFlowOutputDisposition(output)
            XCTAssertEqual(disposition.source, expectedSource, "\(output)")
            XCTAssertEqual(disposition.presentation?.rawValue, expectedPresentation, "\(output)")
        }
    }

    func testIntegrationConsumesTerminalFlowOutputExactlyOnce() async {
        let harness = makeHarness(
            decision: .notEnoughStorage,
            configuration: integrationConfiguration(.hevc1080p30CBR)
        )
        await harness.flow.start(source: .home)

        let first = harness.integration.consumeFlowOutput()
        let second = harness.integration.consumeFlowOutput()

        XCTAssertEqual(first, RecordingFlowOutputDisposition(.notEnoughStorage))
        XCTAssertNil(second)
    }

    func testMalformedDraftMarkerAndEmptyDirectoryAreRemovedWithOrphanOutput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([0xFF]).write(to: paths.manifest)
        try Data([1, 2, 3]).write(to: paths.output)

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.manifest.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.output.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
    }

    func testToastDismissalIncludesFadeInPlusTwoVisibleSecondsAndRouteCancelsStaleToast() async {
        let toastSleeper = RecordingIntegrationToastSleeper()
        let harness = makeHarness(
            decision: .showGuide,
            configuration: integrationConfiguration(.hevc1080p30CBR),
            toastSleep: { duration in try await toastSleeper.sleep(duration: duration) }
        )

        harness.integration.present(.recordingStopped)
        await toastSleeper.waitUntilScheduled()
        XCTAssertEqual(harness.integration.presentedToast, CameraToast.recordingStopped.rawValue)
        let durations = await toastSleeper.scheduledDurations()
        XCTAssertEqual(durations, [.milliseconds(2_200)])

        await toastSleeper.expire()
        for _ in 0..<100 where harness.integration.presentedToast != nil { await Task.yield() }
        XCTAssertNil(harness.integration.presentedToast)

        harness.integration.present(.recordingStoppedLowStorage)
        await toastSleeper.waitUntilScheduled()
        harness.integration.recordingRouteChanged(.guide(.mountItHigh))
        XCTAssertNil(harness.integration.presentedToast)
    }

    func testUnrecoverableFailureToastSurvivesAnalysisRouteDepartureUntilExpiry() async {
        let toastSleeper = RecordingIntegrationToastSleeper()
        let harness = makeHarness(
            decision: .showGuide,
            configuration: integrationConfiguration(.hevc1080p30CBR),
            toastSleep: { duration in try await toastSleeper.sleep(duration: duration) }
        )
        let analysisFlow = HomeAnalysisFlow()
        analysisFlow.showAnalysis(UUID())

        analysisFlow.showHome()
        harness.integration.present(CameraToast.recordingFailed)
        await toastSleeper.waitUntilScheduled()

        XCTAssertTrue(analysisFlow.path.isEmpty)
        XCTAssertEqual(
            harness.integration.presentedToast,
            CameraToast.recordingFailed.rawValue
        )
        let durations = await toastSleeper.scheduledDurations()
        XCTAssertEqual(durations, [.milliseconds(2_200)])

        await toastSleeper.expire()
        for _ in 0..<100 where harness.integration.presentedToast != nil {
            await Task.yield()
        }
        XCTAssertNil(harness.integration.presentedToast)
    }

    func testReplacingToastCancelsFirstDismissalAndStartsTheFullLifetimeAgain() async {
        let toastSleeper = RecordingIntegrationToastSleeper()
        let harness = makeHarness(
            decision: .showGuide,
            configuration: integrationConfiguration(.hevc1080p30CBR),
            toastSleep: { duration in try await toastSleeper.sleep(duration: duration) }
        )

        harness.integration.present(.recordingStopped)
        await toastSleeper.waitUntilScheduled(count: 1)
        harness.integration.present(CameraToast.recordingFailed)
        await toastSleeper.waitUntilScheduled(count: 2)
        for _ in 0..<100 where await toastSleeper.cancellationCount() == 0 {
            await Task.yield()
        }

        XCTAssertEqual(
            harness.integration.presentedToast,
            CameraToast.recordingFailed.rawValue
        )
        let durations = await toastSleeper.scheduledDurations()
        let cancellationCount = await toastSleeper.cancellationCount()
        XCTAssertEqual(durations, [.milliseconds(2_200), .milliseconds(2_200)])
        XCTAssertEqual(cancellationCount, 1)

        await toastSleeper.expireLatest()
        for _ in 0..<100 where harness.integration.presentedToast != nil {
            await Task.yield()
        }
        XCTAssertNil(harness.integration.presentedToast)
    }

    func testColdDraftOnlyReloadCreatesOwnerManualRetrySessionWithoutAnalysis() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let runner = RecordingIntegrationRunnerProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: integrationPreparationService(),
            analysisRunner: { _, _, _, _ in await runner.run() }
        )

        await coordinator.reload()

        let recovered = try XCTUnwrap(coordinator.session(id: draft.draft.sessionID))
        XCTAssertEqual(recovered.ownerUserID, "user-a")
        XCTAssertEqual(recovered.state, .failed)
        XCTAssertEqual(recovered.failureKind, .preparing)
        coordinator.enterSession(recovered.id)
        await coordinator.waitForScheduling()
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)

        await userCore.update(user: User(id: "user-b"))
        let otherAccount = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: integrationPreparationService(),
            analysisRunner: { _, _, _, _ in await runner.run() }
        )
        await otherAccount.reload()
        XCTAssertTrue(otherAccount.sessions.isEmpty)
    }

    func testColdInvalidDraftAndOrphanRecordingArtifactAreRemoved() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let invalid = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: invalid.output)
        let orphan = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([4, 5, 6]).write(to: orphan.output)
        try FileManager.default.removeItem(at: orphan.manifest)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: integrationTime(3))],
                        audioTimeRanges: [],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            )
        )

        await coordinator.reload()

        XCTAssertFalse(FileManager.default.fileExists(atPath: invalid.directory.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.output.path))
        XCTAssertTrue(coordinator.sessions.isEmpty)
    }

    func testColdRecoveryIdentityChangeAfterProvisionalCreateRollsBackOnlySessionManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let gate = RecordingIntegrationAsyncGate()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: integrationPreparationService(),
            recordedDraftRecoveryPostCreatePreparation: { await gate.wait() }
        )
        let reload = Task { await coordinator.reload() }
        await gate.waitUntilBlocked()

        await userCore.update(user: User(id: "user-b"))
        await gate.release()
        await reload.value

        let originalSessions = try await store.list(ownerUserID: "user-a")
        XCTAssertTrue(originalSessions.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
    }

    func testComposedLogoutClearsPublishedSessionsCallsAuthAndRetainsGuideState() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let guideStore = RecordingIntegrationGuideState()
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let session = AnalysisSession.provisionalRecorded(
            from: draft.draft,
            duration: integrationTime(3)
        )
        _ = try await store.createProvisional(session)
        await guideStore.markSeen(userID: identity.userID)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            guideStateClearing: { userID in await guideStore.clear(userID: userID) }
        )
        await coordinator.reload()
        XCTAssertNotNil(coordinator.session(id: session.id))
        XCTAssertNotNil(coordinator.pathsBySessionID[session.id])
        let logout = RecordingIntegrationLogoutProbe()

        await MainTabLogoutAction.perform(
            coordinator: coordinator,
            clearSession: { logout.recordSessionClear() },
            onLogout: { logout.recordAuthPresentation() }
        )

        let retainedGuide = await guideStore.hasSeenGuide(userID: identity.userID)
        XCTAssertTrue(retainedGuide)
        XCTAssertTrue(coordinator.sessions.isEmpty)
        XCTAssertTrue(coordinator.pathsBySessionID.isEmpty)
        XCTAssertNil(coordinator.session(id: session.id))
        XCTAssertEqual(logout.sessionClearCount, 1)
        XCTAssertEqual(logout.authPresentationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.directory.path))

        let persisted = try await store.load(id: session.id, ownerUserID: identity.userID)
        XCTAssertEqual(persisted.id, session.id)

        try await coordinator.deleteAccountData(
            target: AnalysisSessionStore.accountCleanupTarget(ownerUserID: identity.userID)
        )
        let retainedGuideAfterDeletion = await guideStore.hasSeenGuide(userID: identity.userID)
        XCTAssertTrue(retainedGuideAfterDeletion)
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
    }

    private func makeHarness(
        identity: UserSessionIdentity = UserSessionIdentity(userID: "user-a", generation: 1),
        identityProbe: RecordingIntegrationIdentityProbe? = nil,
        decision: RecordingEntryDecision,
        configuration: RecordingConfiguration,
        events: RecordingIntegrationEventProbe? = nil,
        beginRecordedPreparation: RecordingIntegrationController.BeginRecordedPreparation? = nil,
        toastSleep: @escaping RecordingIntegrationController.ToastSleep = { _ in }
    ) -> RecordingIntegrationHarness {
        let events = events ?? RecordingIntegrationEventProbe()
        let gate = RecordingIntegrationEntryGate(
            decision: decision,
            configuration: configuration
        )
        let orientation = RecordingIntegrationOrientation()
        orientation.events = events
        let flow = RecordingFlow(
            userIDProvider: { identity.userID },
            identityProvider: {
                if let identityProbe { return await identityProbe.current() }
                return identity
            },
            gateFactory: { _ in gate },
            guideMarker: RecordingIntegrationGuideMarker(),
            orientationController: orientation,
            sleeper: RecordingIntegrationSleeper()
        )
        let analysis = RecordingIntegrationAnalysisProbe(identity: identity)
        let factory = RecordingIntegrationCameraFactory(
            analysis: analysis,
            releaseIdleTimer: { flow.releaseIdleTimer() }
        )
        let lifecycle = RecordingIntegrationLifecycleProbe()
        let integration = RecordingIntegrationController(
            flow: flow,
            identityProvider: {
                if let identityProbe { return await identityProbe.current() }
                return identity
            },
            cameraFactory: { configuration, orientation, identity in
                factory.make(
                    configuration: configuration,
                    orientation: orientation,
                    identity: identity
                )
            },
            beginRecordedPreparation: { preparation in
                if let beginRecordedPreparation {
                    return try await beginRecordedPreparation(preparation)
                }
                events.record(.beginPreparation(preparation.draftPaths.draft.sessionID))
                return preparation.draftPaths.draft.sessionID
            },
            showHome: { events.record(.showHome) },
            showUpload: { events.record(.showUpload($0)) },
            presentToast: { events.record(.presentToast($0)) },
            coordinatorDidEnterBackground: { lifecycle.didEnterBackground() },
            coordinatorDidBecomeActive: { lifecycle.didBecomeActive() },
            toastSleep: toastSleep
        )
        return RecordingIntegrationHarness(
            flow: flow,
            integration: integration,
            entryGate: gate,
            cameraFactory: factory,
            analysis: analysis,
            orientation: orientation,
            lifecycle: lifecycle
        )
    }
}

private struct RecordingIntegrationHarness {
    let flow: RecordingFlow
    let integration: RecordingIntegrationController
    let entryGate: RecordingIntegrationEntryGate
    let cameraFactory: RecordingIntegrationCameraFactory
    let analysis: RecordingIntegrationAnalysisProbe
    let orientation: RecordingIntegrationOrientation
    let lifecycle: RecordingIntegrationLifecycleProbe
}

@MainActor
private final class RecordingIntegrationEntryGate: RecordingEntryGating {
    let decision: RecordingEntryDecision
    let configuration: RecordingConfiguration
    private var shouldSuspendBegin = false
    private var beginIsSuspended = false
    private var beginContinuation: CheckedContinuation<Void, Never>?
    private(set) var resumeCallCount = 0

    init(decision: RecordingEntryDecision, configuration: RecordingConfiguration) {
        self.decision = decision
        self.configuration = configuration
    }

    func begin() async -> RecordingEntryDecision? {
        guard shouldSuspendBegin else { return decision }
        shouldSuspendBegin = false
        beginIsSuspended = true
        await withCheckedContinuation { beginContinuation = $0 }
        return decision
    }
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async { _ = action }
    func resumeAfterSettings() async -> RecordingEntryDecision? {
        resumeCallCount += 1
        return decision
    }
    func selectedConfiguration() async -> RecordingConfiguration? { configuration }

    func suspendNextBegin() { shouldSuspendBegin = true }

    func waitUntilBeginIsSuspended() async {
        while !beginIsSuspended { await Task.yield() }
    }

    func releaseBegin() {
        beginIsSuspended = false
        beginContinuation?.resume()
        beginContinuation = nil
    }
}

private struct RecordingIntegrationGuideMarker: RecordingGuideMarking {
    func hasSeenGuide(userID: String) async -> Bool { false }
    func setSeen(_ seen: Bool, userID: String) async {}
}

private struct RecordingIntegrationSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws { _ = duration }
}

@MainActor
private final class RecordingIntegrationOrientation: RecordingOrientationControlling {
    private(set) var lockedLandscape: RecordingLandscapeOrientation?
    var events: RecordingIntegrationEventProbe?
    private var recentLandscape: RecordingLandscapeOrientation?
    private var shouldSuspendPortraitRestore = false
    private var portraitRestoreIsSuspended = false
    private var portraitRestoreContinuation: CheckedContinuation<Void, Never>?
    private var shouldSuspendLandscapeEntry = false
    private var landscapeEntryIsSuspended = false
    private var landscapeEntryContinuation: CheckedContinuation<Void, Never>?

    func prepareForPortraitEntry() async throws {}
    func enterLandscape() async throws {
        if shouldSuspendLandscapeEntry {
            shouldSuspendLandscapeEntry = false
            landscapeEntryIsSuspended = true
            await withCheckedContinuation { landscapeEntryContinuation = $0 }
        }
        lockedLandscape = recentLandscape ?? .landscapeRight
    }
    func leaveForPortrait() async {
        events?.record(.restorePortrait)
        if shouldSuspendPortraitRestore {
            shouldSuspendPortraitRestore = false
            portraitRestoreIsSuspended = true
            await withCheckedContinuation { portraitRestoreContinuation = $0 }
        }
        lockedLandscape = nil
    }
    func releaseIdleTimer() {
        events?.record(.releaseIdleTimer)
    }
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        recentLandscape = orientation
    }

    func suspendNextLandscapeEntry() { shouldSuspendLandscapeEntry = true }

    func waitUntilLandscapeEntryIsSuspended() async {
        while !landscapeEntryIsSuspended { await Task.yield() }
    }

    func releaseLandscapeEntry() {
        landscapeEntryIsSuspended = false
        landscapeEntryContinuation?.resume()
        landscapeEntryContinuation = nil
    }

    func suspendNextPortraitRestore() { shouldSuspendPortraitRestore = true }

    func waitUntilPortraitRestoreIsSuspended() async {
        while !portraitRestoreIsSuspended { await Task.yield() }
    }

    func releasePortraitRestore() {
        portraitRestoreIsSuspended = false
        portraitRestoreContinuation?.resume()
        portraitRestoreContinuation = nil
    }
}

@MainActor
private final class RecordingIntegrationAnalysisProbe {
    let identity: UserSessionIdentity
    private(set) var reservationCount = 0

    init(identity: UserSessionIdentity) {
        self.identity = identity
    }

    func beginReservation() -> AnalysisCameraReservation {
        reservationCount += 1
        return AnalysisCameraReservation(token: UUID(), identity: identity)
    }
}

@MainActor
private final class RecordingIntegrationCameraFactory {
    private let analysis: RecordingIntegrationAnalysisProbe
    private let releaseIdleTimer: @MainActor () -> Void
    private(set) var configurations: [RecordingConfiguration] = []
    private(set) var orientations: [RecordingLandscapeOrientation] = []

    var invocationCount: Int { configurations.count }

    init(
        analysis: RecordingIntegrationAnalysisProbe,
        releaseIdleTimer: @escaping @MainActor () -> Void
    ) {
        self.analysis = analysis
        self.releaseIdleTimer = releaseIdleTimer
    }

    func make(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation,
        identity: UserSessionIdentity
    ) -> CameraViewModel {
        configurations.append(configuration)
        orientations.append(orientation)
        return CameraViewModel(
            capture: RecordingIntegrationCapture(),
            configuration: configuration,
            orientation: orientation,
            identity: identity,
            storage: RecordingIntegrationStorage(),
            analysis: CameraAnalysisOperations(
                beginReservation: { [analysis] in analysis.beginReservation() },
                cancelReservation: { _ in },
                createDraft: { _, _ in throw RecordingIntegrationError.unexpectedDraft },
                removeDraft: { _, _ in },
                discardDraft: { _, _ in true }
            ),
            releaseIdleTimer: releaseIdleTimer
        )
    }
}

@MainActor
private final class RecordingIntegrationCapture: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?
    var previewSession: AVCaptureSession? { nil }
    var isReady = true
    var isRecording = false
    var currentZoom: CGFloat = 1

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        _ = configuration
        _ = orientation
    }

    func startRecording(draft: RecordingDraft) throws -> Bool {
        _ = draft
        return false
    }

    func stop(boundary: CMTime) -> RecordingFinalizationHandle? {
        _ = boundary
        return nil
    }

    func discard() {}
    func beginZoomGesture() {}
    func updateZoomGesture(scale: CGFloat) throws { _ = scale }
    func endZoomGesture() {}
    func cleanup() async {}
}

private struct RecordingIntegrationStorage: RecordingCapacityReading {
    func availableCapacityForImportantUsage() async throws -> Int64? { Int64.max }
}

private struct RecordingIntegrationPermissionAuthorizer: RecordingPermissionAuthorizing {
    func authorizationStatus(
        for permission: RecordingPermission
    ) async -> RecordingPermissionStatus { .allowed }

    func requestAccess(for permission: RecordingPermission) async -> Bool { true }
}

private struct RecordingIntegrationGuideReader: RecordingGuideStateReading {
    func hasSeenGuide(userID: String) async -> Bool { true }
}

private struct RecordingIntegrationSettingsOpener: RecordingSettingsOpening {
    func openSettings() async {}
}

private actor RecordingIntegrationCapabilityChecker: RecordingConfigurationChecking {
    let configuration: RecordingConfiguration
    private var configurationCount = 0
    private var capabilityCount = 0

    init(configuration: RecordingConfiguration) {
        self.configuration = configuration
    }

    func checkConfiguration() async -> RecordingConfigurationSelection {
        configurationCount += 1
        return .supported(configuration)
    }

    func checkCapability() async -> RecordingCapabilityResult {
        capabilityCount += 1
        return .supported
    }

    func counts() -> (configuration: Int, capability: Int) {
        (configurationCount, capabilityCount)
    }
}

private actor RecordingIntegrationIdentityProbe {
    private var identity: UserSessionIdentity?
    private var shouldSuspendNextCurrent = false
    private var currentIsSuspended = false
    private var suspendedWaiters: [CheckedContinuation<Void, Never>] = []
    private var currentContinuation: CheckedContinuation<Void, Never>?

    init(_ identity: UserSessionIdentity?) {
        self.identity = identity
    }

    func current() async -> UserSessionIdentity? {
        if shouldSuspendNextCurrent {
            shouldSuspendNextCurrent = false
            currentIsSuspended = true
            let waiters = suspendedWaiters
            suspendedWaiters.removeAll()
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { currentContinuation = $0 }
            currentIsSuspended = false
        }
        return identity
    }

    func set(_ identity: UserSessionIdentity?) { self.identity = identity }

    func suspendNextCurrent() { shouldSuspendNextCurrent = true }

    func waitUntilCurrentIsSuspended() async {
        if currentIsSuspended { return }
        await withCheckedContinuation { suspendedWaiters.append($0) }
    }

    func releaseCurrent() {
        currentContinuation?.resume()
        currentContinuation = nil
    }
}

@MainActor
private final class RecordingIntegrationLogoutProbe {
    private(set) var sessionClearCount = 0
    private(set) var authPresentationCount = 0

    func recordSessionClear() { sessionClearCount += 1 }
    func recordAuthPresentation() { authPresentationCount += 1 }
}

private actor RecordingIntegrationGuideState {
    private var seenUserIDs: Set<String> = []

    func markSeen(userID: String) { seenUserIDs.insert(userID) }
    func hasSeenGuide(userID: String) -> Bool { seenUserIDs.contains(userID) }
    func clear(userID: String) { seenUserIDs.remove(userID) }
}

private actor RecordingIntegrationAsyncGate {
    private var blocked = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        blocked = true
        let waiters = blockedWaiters
        blockedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiters.append($0) }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor RecordingIntegrationToastSleeper {
    private var durations: [Duration] = []
    private var scheduledWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
    private var continuations: [Int: CheckedContinuation<Void, any Error>] = [:]
    private var nextID = 0
    private var cancellations = 0

    func sleep(duration: Duration) async throws {
        let id = nextID
        nextID += 1
        durations.append(duration)
        let readyWaiters = scheduledWaiters.filter { durations.count >= $0.count }
        scheduledWaiters.removeAll { durations.count >= $0.count }
        readyWaiters.forEach { $0.continuation.resume() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuations[id] = $0 }
        } onCancel: {
            Task { await self.cancel(id: id) }
        }
    }

    func waitUntilScheduled(count: Int = 1) async {
        if durations.count >= count { return }
        await withCheckedContinuation { scheduledWaiters.append((count, $0)) }
    }

    func scheduledDurations() -> [Duration] { durations }
    func cancellationCount() -> Int { cancellations }

    func expire() {
        expireLatest()
    }

    func expireLatest() {
        guard let id = continuations.keys.max(), let continuation = continuations.removeValue(forKey: id) else {
            return
        }
        continuation.resume()
    }

    private func cancel(id: Int) {
        guard let continuation = continuations.removeValue(forKey: id) else { return }
        cancellations += 1
        continuation.resume(throwing: CancellationError())
    }
}

@MainActor
private final class RecordingIntegrationEventProbe {
    private(set) var events: [RecordingIntegrationEvent] = []
    func record(_ event: RecordingIntegrationEvent) { events.append(event) }
    func reset() { events.removeAll() }
}

@MainActor
private final class RecordingIntegrationLifecycleProbe {
    private(set) var backgroundCount = 0
    private(set) var foregroundCount = 0
    func didEnterBackground() { backgroundCount += 1 }
    func didBecomeActive() { foregroundCount += 1 }
}

private enum RecordingIntegrationEvent: Equatable {
    case beginPreparation(UUID)
    case releaseIdleTimer
    case restorePortrait
    case showHome
    case showUpload(UUID)
    case presentToast(CameraToast)
}

private enum RecordingIntegrationError: Error {
    case unexpectedDraft
}

private actor RecordingIntegrationRunnerProbe {
    private(set) var invocationCount = 0
    func run() { invocationCount += 1 }
}

@MainActor
private final class RecordingIntegrationPreparationGate {
    private var isSuspended = false
    private var continuation: CheckedContinuation<Void, Never>?
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func suspend() async {
        isSuspended = true
        let waiters = waiters
        self.waiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilSuspended() async {
        if isSuspended { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        continuation?.resume()
        continuation = nil
        isSuspended = false
    }
}

private func integrationPreparationService() -> RecordedSourcePreparationService {
    RecordedSourcePreparationService(
        inspectSource: { _ in
            RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: integrationTime(3))],
                audioTimeRanges: [CMTimeRange(start: .zero, duration: integrationTime(3))],
                byteCount: 3,
                modificationDate: Date()
            )
        }
    )
}

private func integrationConfiguration(
    _ mode: RecordingVideoMode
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

private func integrationDraftPaths(
    identity: UserSessionIdentity
) throws -> RecordingDraftPaths {
    let draft = RecordingDraft(
        sessionID: UUID(),
        ownerUserID: identity.userID,
        userSessionGeneration: identity.generation,
        startedAt: Date()
    )
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return RecordingDraftPaths(
        draft: draft,
        directory: directory,
        manifest: directory.appendingPathComponent(".recording-draft.json"),
        output: directory.appendingPathComponent(draft.outputFileName)
    )
}

private func integrationTime(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 600)
}
