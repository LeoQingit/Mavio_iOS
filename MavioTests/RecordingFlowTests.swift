import AVFoundation
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class RecordingFlowTests: XCTestCase {
    func testGuideOrderIsTripodHeightZoomReminders() {
        XCTAssertEqual(
            RecordingGuidePage.allCases,
            [.tripod, .height, .zoom, .reminders]
        )
    }

    func testHomeCheckedUnseenEntryShowsBlackGuideShellBeforeLandscapeAndFade() async {
        let harness = makeHarness(beginDecision: .showGuide)
        harness.orientation.onEnterLandscape = { [weak flow = harness.flow] in
            XCTAssertEqual(flow?.route, .guide(.tripod))
            XCTAssertEqual(flow?.isFullscreenPresented, true)
            XCTAssertEqual(flow?.isContentVisible, false)
        }

        await harness.flow.start(source: .home)

        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        XCTAssertTrue(harness.flow.isFullscreenPresented)
        XCTAssertTrue(harness.flow.isContentVisible)
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape])
        let durations = await harness.sleeper.recordedDurations()
        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(durations, [.milliseconds(200)])
        XCTAssertEqual(markedUserIDs, [])
    }

    func testHomeCheckedSeenEntryGoesDirectlyToCameraInitializing() async {
        let harness = makeHarness(beginDecision: .enterCamera)

        await harness.flow.start(source: .home)

        XCTAssertEqual(harness.flow.route, .camera(.initializing))
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape])
        let beginCallCount = await harness.gate.beginCallCount()
        XCTAssertEqual(beginCallCount, 1)
    }

    func testContentFadeWaitsUntilLandscapeGeometryFinishes() async {
        let harness = makeHarness(beginDecision: .showGuide)
        harness.orientation.suspendNextLandscapeEntry()
        let start = Task { await harness.flow.start(source: .home) }
        await harness.orientation.waitUntilLandscapeEntryIsSuspended()

        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        XCTAssertFalse(harness.flow.isContentVisible)

        harness.orientation.releaseLandscapeEntry()
        await start.value

        XCTAssertTrue(harness.flow.isContentVisible)
    }

    func testLandscapeGeometryFailuresNeverRevealContentAndPublishEntryFailure() async {
        let failures: [any Error] = [
            RecordingGeometryUpdateError.windowSceneUnavailable,
            RecordingGeometryUpdateError.requestFailed,
            RecordingGeometryUpdateError.timedOut(
                expected: .landscapeRight,
                actual: .portrait
            ),
            CancellationError()
        ]

        for failure in failures {
            let harness = makeHarness(beginDecision: .showGuide)
            harness.orientation.enterLandscapeError = failure

            await harness.flow.start(source: .home)

            XCTAssertNil(harness.flow.route)
            XCTAssertFalse(harness.flow.isFullscreenPresented)
            XCTAssertFalse(harness.flow.isContentVisible)
            XCTAssertEqual(harness.flow.output, .entryFailed(.home))
            XCTAssertEqual(
                harness.orientation.events,
                [.preparePortrait, .enterLandscape, .leaveForPortrait]
            )
        }
    }

    func testPortraitPreparationFailureClearsRouteAndPublishesEntryFailure() async {
        let harness = makeHarness(beginDecision: .showGuide)
        harness.orientation.preparePortraitError = RecordingGeometryUpdateError.requestFailed

        await harness.flow.start(source: .profile)

        XCTAssertNil(harness.flow.route)
        XCTAssertFalse(harness.flow.isFullscreenPresented)
        XCTAssertEqual(harness.flow.output, .entryFailed(.profile))
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .leaveForPortrait])
    }

    func testProfileAlwaysBypassesGateAndStartsAtTripod() async {
        let harness = makeHarness(beginDecision: .notEnoughStorage)

        await harness.flow.start(source: .profile)

        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        let beginCallCount = await harness.gate.beginCallCount()
        XCTAssertEqual(beginCallCount, 0)
        XCTAssertNil(harness.flow.output)
    }

    func testGuideTransitionStaysLockedUntilMatchingRenderedCompletion() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)

        await harness.flow.advanceGuide()

        XCTAssertEqual(harness.flow.route, .guide(.height))
        XCTAssertTrue(harness.flow.isTransitioning)
        XCTAssertTrue(harness.flow.isPageTransitioning)
        let transition = try! XCTUnwrap(harness.flow.guideTransition)
        XCTAssertEqual(transition.fromPage, .tripod)
        XCTAssertEqual(transition.toPage, .height)
        XCTAssertEqual(transition.direction, .forward)
        XCTAssertEqual(transition.duration, RecordingDesign.Motion.guideTransitionDuration)

        await harness.flow.start(source: .profile)
        await harness.flow.closeGuide()
        await harness.flow.skipGuide()
        await harness.flow.advanceGuide()
        await harness.flow.backGuide()

        XCTAssertEqual(harness.flow.route, .guide(.height))
        XCTAssertNil(harness.flow.output)
        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(markedUserIDs, [])

        harness.flow.completeGuideTransition(id: transition.id &+ 1)

        XCTAssertTrue(harness.flow.isTransitioning)
        XCTAssertTrue(harness.flow.isPageTransitioning)
        XCTAssertEqual(harness.flow.guideTransition?.id, transition.id)

        harness.flow.completeGuideTransition(id: transition.id)

        XCTAssertFalse(harness.flow.isTransitioning)
        XCTAssertFalse(harness.flow.isPageTransitioning)
        XCTAssertNil(harness.flow.guideTransition)
        let durations = await harness.sleeper.recordedDurations()
        XCTAssertFalse(durations.contains(.milliseconds(250)))
    }

    func testGuideTransitionOffsetsRemainExactForwardAndBackward() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)

        await harness.flow.advanceGuide()
        let forward = try! XCTUnwrap(harness.flow.guideTransition)
        XCTAssertEqual(
            forward.horizontalOffsets(at: 0),
            RecordingGuideTransitionOffsets(outgoing: 0, incoming: 1)
        )
        XCTAssertEqual(
            forward.horizontalOffsets(at: 0.5),
            RecordingGuideTransitionOffsets(outgoing: -0.5, incoming: 0.5)
        )
        XCTAssertEqual(
            forward.horizontalOffsets(at: 1),
            RecordingGuideTransitionOffsets(outgoing: -1, incoming: 0)
        )
        harness.flow.completeGuideTransition(id: forward.id)

        await harness.flow.advanceGuide()
        XCTAssertEqual(harness.flow.route, .guide(.zoom))
        let secondForward = try! XCTUnwrap(harness.flow.guideTransition)
        harness.flow.completeGuideTransition(id: secondForward.id)
        await harness.flow.backGuide()

        XCTAssertEqual(harness.flow.route, .guide(.height))
        XCTAssertTrue(harness.flow.isTransitioning)
        let backward = try! XCTUnwrap(harness.flow.guideTransition)
        XCTAssertEqual(backward.fromPage, .zoom)
        XCTAssertEqual(backward.toPage, .height)
        XCTAssertEqual(backward.direction, .backward)
        XCTAssertEqual(
            backward.horizontalOffsets(at: 0),
            RecordingGuideTransitionOffsets(outgoing: 0, incoming: -1)
        )
        XCTAssertEqual(
            backward.horizontalOffsets(at: 0.5),
            RecordingGuideTransitionOffsets(outgoing: 0.5, incoming: -0.5)
        )
        XCTAssertEqual(
            backward.horizontalOffsets(at: 1),
            RecordingGuideTransitionOffsets(outgoing: 1, incoming: 0)
        )
        harness.flow.completeGuideTransition(id: backward.id)

        XCTAssertNil(harness.flow.guideTransition)
        XCTAssertFalse(harness.flow.isTransitioning)
    }

    func testStaleRenderedCompletionCannotMutateClearedOrNewAttempt() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)
        await harness.flow.advanceGuide()
        let staleTransition = try! XCTUnwrap(harness.flow.guideTransition)

        await harness.flow.teardown()
        harness.flow.completeGuideTransition(id: staleTransition.id)

        XCTAssertNil(harness.flow.route)
        XCTAssertNil(harness.flow.guideTransition)
        XCTAssertFalse(harness.flow.isTransitioning)

        await harness.flow.start(source: .profile)
        await harness.flow.advanceGuide()
        let currentTransition = try! XCTUnwrap(harness.flow.guideTransition)

        harness.flow.completeGuideTransition(id: staleTransition.id)

        XCTAssertEqual(harness.flow.route, .guide(.height))
        XCTAssertEqual(harness.flow.guideTransition?.id, currentTransition.id)
        XCTAssertTrue(harness.flow.isTransitioning)
        XCTAssertTrue(harness.flow.isPageTransitioning)

        harness.flow.completeGuideTransition(id: currentTransition.id)

        XCTAssertNil(harness.flow.guideTransition)
        XCTAssertFalse(harness.flow.isTransitioning)
        XCTAssertFalse(harness.flow.isPageTransitioning)
    }

    func testSkipIsAvailableOnlyOnFirstThreePages() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)

        XCTAssertTrue(harness.flow.canSkipGuide)
        await completeGuideAdvance(harness.flow)
        XCTAssertTrue(harness.flow.canSkipGuide)
        await completeGuideAdvance(harness.flow)
        XCTAssertTrue(harness.flow.canSkipGuide)
        await completeGuideAdvance(harness.flow)
        XCTAssertFalse(harness.flow.canSkipGuide)

        await harness.flow.skipGuide()

        XCTAssertEqual(harness.flow.route, .guide(.reminders))
        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(markedUserIDs, [])
    }

    func testHomeSkipMarksSeenThenCrossfadesToCamera() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)

        await harness.flow.skipGuide()

        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(markedUserIDs, ["user-a"])
        XCTAssertEqual(harness.flow.route, .camera(.initializing))
        XCTAssertNil(harness.flow.output)
        let durations = await harness.sleeper.recordedDurations()
        XCTAssertEqual(Array(durations.suffix(1)), [.milliseconds(200)])
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape])
    }

    func testProfileSkipMarksSeenThenFadesAndReturnsToProfile() async {
        let harness = makeHarness(beginDecision: .cameraUnavailable)
        await harness.flow.start(source: .profile)

        await harness.flow.skipGuide()

        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(markedUserIDs, ["user-a"])
        XCTAssertNil(harness.flow.route)
        XCTAssertEqual(harness.flow.output, .returned(.profile))
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape, .leaveForPortrait])
        let durations = await harness.sleeper.recordedDurations()
        XCTAssertEqual(Array(durations.suffix(1)), [.milliseconds(200)])
    }

    func testFinalPageMarksSeenAndUsesSourceSpecificDestination() async {
        for source in [RecordingSource.home, .profile] {
            let harness = makeHarness(beginDecision: .showGuide)
            await harness.flow.start(source: source)
            await completeGuideAdvance(harness.flow)
            await completeGuideAdvance(harness.flow)
            await completeGuideAdvance(harness.flow)

            await harness.flow.advanceGuide()

            let markedUserIDs = await harness.marker.markedUserIDs()
            XCTAssertEqual(markedUserIDs, ["user-a"], "\(source)")
            switch source {
            case .home:
                XCTAssertEqual(harness.flow.route, .camera(.initializing))
                XCTAssertNil(harness.flow.output)
            case .profile:
                XCTAssertNil(harness.flow.route)
                XCTAssertEqual(harness.flow.output, .returned(.profile))
            }
        }
    }

    func testCloseFromEveryGuidePageReturnsToSourceWithoutMarkingSeen() async {
        for source in [RecordingSource.home, .profile] {
            for pageIndex in RecordingGuidePage.allCases.indices {
                let harness = makeHarness(beginDecision: .showGuide)
                await harness.flow.start(source: source)
                for _ in 0..<pageIndex {
                    await completeGuideAdvance(harness.flow)
                }

                await harness.flow.closeGuide()

                XCTAssertNil(harness.flow.route, "\(source) page \(pageIndex)")
                XCTAssertEqual(harness.flow.output, .returned(source), "\(source) page \(pageIndex)")
                let markedUserIDs = await harness.marker.markedUserIDs()
                XCTAssertEqual(markedUserIDs, [], "\(source) page \(pageIndex)")
            }
        }
    }

    func testCurrentPageSurvivesSceneActiveEventsWithoutPersistenceWrites() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .profile)
        await completeGuideAdvance(harness.flow)
        await completeGuideAdvance(harness.flow)

        await harness.flow.resumeAfterSettings()

        XCTAssertEqual(harness.flow.route, .guide(.zoom))
        let resumeCallCount = await harness.gate.resumeCallCount()
        let markedUserIDs = await harness.marker.markedUserIDs()
        XCTAssertEqual(resumeCallCount, 0)
        XCTAssertEqual(markedUserIDs, [])
    }

    func testPermissionAlertUsesGateModelAndCancelReturnsHomeInPortrait() async {
        let alert = RecordingPermissionAlert(
            title: "Camera & Microphone Access Required",
            message: "Allow camera and microphone access in Settings to record your session."
        )
        let harness = makeHarness(beginDecision: .permissionAlert(alert))

        await harness.flow.start(source: .home)

        XCTAssertEqual(harness.flow.route, .permissionAlert(alert))
        XCTAssertFalse(harness.flow.isFullscreenPresented)
        XCTAssertEqual(harness.orientation.events, [.preparePortrait])

        await harness.flow.respondToPermissionAlert(.cancel)

        XCTAssertNil(harness.flow.route)
        XCTAssertEqual(harness.flow.output, .returned(.home))
        let permissionActions = await harness.gate.permissionActions()
        XCTAssertEqual(permissionActions, [.cancel])
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .leaveForPortrait])
    }

    func testOpenSettingsWaitsForSceneActiveAndUsesResumeDecision() async {
        let alert = RecordingPermissionAlert(
            title: "Camera Access Required",
            message: "Allow camera access in Settings to record your session."
        )
        let harness = makeHarness(
            beginDecision: .permissionAlert(alert),
            resumeDecision: .showGuide
        )
        await harness.flow.start(source: .home)

        await harness.flow.respondToPermissionAlert(.openSettings)

        XCTAssertEqual(harness.flow.route, .awaitingSettings)
        XCTAssertFalse(harness.flow.isFullscreenPresented)
        let permissionActions = await harness.gate.permissionActions()
        XCTAssertEqual(permissionActions, [.openSettings])

        await harness.flow.resumeAfterSettings()

        let resumeCallCount = await harness.gate.resumeCallCount()
        XCTAssertEqual(resumeCallCount, 1)
        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape])
    }

    func testStillDeniedAfterSettingsReturnsHomeWithoutSecondAlert() async {
        let alert = RecordingPermissionAlert(
            title: "Microphone Access Required",
            message: "Allow microphone access in Settings to record your session."
        )
        let harness = makeHarness(
            beginDecision: .permissionAlert(alert),
            resumeDecision: nil
        )
        await harness.flow.start(source: .home)
        await harness.flow.respondToPermissionAlert(.openSettings)

        await harness.flow.resumeAfterSettings()

        XCTAssertNil(harness.flow.route)
        XCTAssertEqual(harness.flow.output, .returned(.home))
        let beginCallCount = await harness.gate.beginCallCount()
        let resumeCallCount = await harness.gate.resumeCallCount()
        XCTAssertEqual(beginCallCount, 1)
        XCTAssertEqual(resumeCallCount, 1)
    }

    func testEntryFailuresAreExposedAsExplicitOutputsWithoutFullscreenRoute() async {
        let cases: [(RecordingEntryDecision?, RecordingFlowOutput)] = [
            (nil, .entryFailed(.home)),
            (.notEnoughStorage, .notEnoughStorage),
            (.cameraUnavailable, .cameraUnavailable),
            (.microphoneUnavailable, .microphoneUnavailable)
        ]

        for (decision, expectedOutput) in cases {
            let harness = makeHarness(beginDecision: decision)

            await harness.flow.start(source: .home)

            XCTAssertNil(harness.flow.route)
            XCTAssertEqual(harness.flow.output, expectedOutput)
            XCTAssertFalse(harness.flow.isFullscreenPresented)
            XCTAssertEqual(harness.orientation.events, [.preparePortrait, .leaveForPortrait])
        }
    }

    func testRepeatedStartWhileGateIsRunningDoesNothing() async {
        let harness = makeHarness(beginDecision: .enterCamera)
        await harness.gate.suspendNextBegin()
        let firstStart = Task { await harness.flow.start(source: .home) }
        await harness.gate.waitUntilBeginIsSuspended()

        await harness.flow.start(source: .profile)

        let beginCallCount = await harness.gate.beginCallCount()
        XCTAssertEqual(beginCallCount, 1)
        XCTAssertEqual(harness.flow.route, .checking(.home))

        await harness.gate.releaseBegin()
        await firstStart.value
        XCTAssertEqual(harness.flow.route, .camera(.initializing))
    }

    func testTeardownDuringGateInvalidatesStaleEntryAndRestoresPortraitOnce() async {
        let harness = makeHarness(beginDecision: .enterCamera)
        await harness.gate.suspendNextBegin()
        let start = Task { await harness.flow.start(source: .home) }
        await harness.gate.waitUntilBeginIsSuspended()

        await harness.flow.teardown()

        XCTAssertNil(harness.flow.route)
        XCTAssertNil(harness.flow.output)
        XCTAssertFalse(harness.flow.isFullscreenPresented)
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .leaveForPortrait])

        await harness.flow.teardown()
        await harness.gate.releaseBegin()
        await start.value

        XCTAssertNil(harness.flow.route)
        XCTAssertNil(harness.flow.output)
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .leaveForPortrait])
    }

    func testTeardownDuringLandscapeEntryCannotRevealStaleGuide() async {
        let harness = makeHarness(beginDecision: .showGuide)
        harness.orientation.suspendNextLandscapeEntry()
        let start = Task { await harness.flow.start(source: .home) }
        await harness.orientation.waitUntilLandscapeEntryIsSuspended()

        await harness.flow.teardown()

        XCTAssertNil(harness.flow.route)
        XCTAssertNil(harness.flow.output)
        XCTAssertFalse(harness.flow.isContentVisible)
        XCTAssertEqual(
            harness.orientation.events,
            [.preparePortrait, .enterLandscape, .leaveForPortrait]
        )

        harness.orientation.releaseLandscapeEntry()
        await start.value

        XCTAssertNil(harness.flow.route)
        XCTAssertNil(harness.flow.output)
        XCTAssertFalse(harness.flow.isContentVisible)
    }

    func testRecordingMaskWinsWhenAnalysisCompletionRoutesUnderlyingHomeToClips() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .profile)
        let sessionID = UUID()
        let homeFlow = HomeAnalysisFlow()
        homeFlow.showAnalysis(sessionID)
        RecordingSupportedOrientationLock.mask = .landscapeLeft

        XCTAssertTrue(homeFlow.showClipsAfterCompletion(sessionID))
        MainTabOrientationPolicy.update(
            for: homeFlow.path,
            isHomeSelected: false,
            recordingIsFullscreen: harness.flow.isFullscreenPresented
        )

        XCTAssertEqual(RecordingSupportedOrientationLock.mask, .landscapeLeft)

        await harness.flow.closeGuide()
        MainTabOrientationPolicy.update(
            for: homeFlow.path,
            isHomeSelected: false,
            recordingIsFullscreen: harness.flow.isFullscreenPresented
        )

        XCTAssertEqual(RecordingSupportedOrientationLock.mask, .portrait)

        MainTabOrientationPolicy.update(
            for: homeFlow.path,
            isHomeSelected: true,
            recordingIsFullscreen: false
        )
        XCTAssertNil(RecordingSupportedOrientationLock.mask)
    }

    func testMainTabOwnerInvalidationRejectsStaleTaskCompletion() async {
        let owner = MainTabRecordingTaskOwner()
        let staleSleeper = RecordingFlowSleeperProbe()
        let currentSleeper = RecordingFlowSleeperProbe()
        let staleFinished = expectation(description: "stale task finished")
        await staleSleeper.blockNextSleep()
        await currentSleeper.blockNextSleep()

        owner.run {
            await staleSleeper.sleep(for: .seconds(1))
            staleFinished.fulfill()
        }
        await staleSleeper.waitUntilBlocked()
        owner.cancel()
        owner.run {
            await currentSleeper.sleep(for: .seconds(1))
        }
        await currentSleeper.waitUntilBlocked()

        await staleSleeper.releaseBlockedSleep()
        await fulfillment(of: [staleFinished], timeout: 1)

        XCTAssertTrue(owner.hasCurrentAction)

        owner.cancel()
        await currentSleeper.releaseBlockedSleep()
    }

    func testMainTabOwnerCancelBeforeStartDoesNotInvokeCurrentAction() async {
        let owner = MainTabRecordingTaskOwner()
        let invoked = expectation(description: "canceled action was not invoked")
        invoked.isInverted = true

        owner.run {
            invoked.fulfill()
        }
        owner.cancel()

        await fulfillment(of: [invoked], timeout: 0.05)
        XCTAssertFalse(owner.hasCurrentAction)
    }

    func testMainTabOwnerRejectsRunWhileFollowUpIsSuspended() async {
        let owner = MainTabRecordingTaskOwner()
        let followUpSuspension = RecordingActionSuspension()
        let followUpStarted = expectation(description: "follow-up started")
        let rejectedRun = expectation(description: "run was rejected")
        rejectedRun.isInverted = true

        owner.run {}
        owner.runAfterCurrent {
            followUpStarted.fulfill()
            await followUpSuspension.suspend()
        }
        await fulfillment(of: [followUpStarted], timeout: 1)

        owner.run {
            rejectedRun.fulfill()
        }

        await fulfillment(of: [rejectedRun], timeout: 0.05)
        XCTAssertTrue(owner.hasCurrentAction)
        followUpSuspension.resume()
    }

    func testMainTabOwnerCancellationDoesNotRunQueuedFollowUp() async {
        let owner = MainTabRecordingTaskOwner()
        let currentSuspension = RecordingActionSuspension()
        let currentStarted = expectation(description: "current action started")
        let followUpInvoked = expectation(description: "canceled follow-up was not invoked")
        followUpInvoked.isInverted = true

        owner.run {
            currentStarted.fulfill()
            await currentSuspension.suspend()
        }
        await fulfillment(of: [currentStarted], timeout: 1)
        owner.runAfterCurrent {
            followUpInvoked.fulfill()
        }

        owner.cancel()
        currentSuspension.resume()

        await fulfillment(of: [followUpInvoked], timeout: 0.05)
        XCTAssertFalse(owner.hasCurrentAction)
    }

    func testMainTabOwnerAcceptsNewActionAfterFollowUpCleanup() async {
        let owner = MainTabRecordingTaskOwner()
        let followUpFinished = expectation(description: "follow-up finished")
        let newActionInvoked = expectation(description: "new action invoked")

        owner.runAfterCurrent {
            followUpFinished.fulfill()
        }
        await fulfillment(of: [followUpFinished], timeout: 1)

        owner.run {
            newActionInvoked.fulfill()
        }

        await fulfillment(of: [newActionInvoked], timeout: 1)
        XCTAssertFalse(owner.hasCurrentAction)
    }

    func testMainTabOwnerStaleFollowUpCannotClearNewerFollowUpSlot() async {
        let owner = MainTabRecordingTaskOwner()
        let staleSuspension = RecordingActionSuspension()
        let currentSuspension = RecordingActionSuspension()
        let staleStarted = expectation(description: "stale follow-up started")
        let staleFinished = expectation(description: "stale follow-up finished")
        let currentStarted = expectation(description: "current follow-up started")
        let currentFinished = expectation(description: "current follow-up finished")

        owner.runAfterCurrent {
            staleStarted.fulfill()
            await staleSuspension.suspend()
            staleFinished.fulfill()
        }
        await fulfillment(of: [staleStarted], timeout: 1)

        owner.cancel()
        owner.runAfterCurrent {
            currentStarted.fulfill()
            await currentSuspension.suspend()
            currentFinished.fulfill()
        }
        await fulfillment(of: [currentStarted], timeout: 1)

        staleSuspension.resume()
        await fulfillment(of: [staleFinished], timeout: 1)

        XCTAssertTrue(owner.hasCurrentAction)

        currentSuspension.resume()
        await fulfillment(of: [currentFinished], timeout: 1)
        XCTAssertFalse(owner.hasCurrentAction)
    }

    func testMainTabSceneActiveResumesAfterRetainedOpenSettingsAction() async {
        let alert = RecordingPermissionAlert(
            title: "Camera Access Required",
            message: "Allow camera access in Settings to record your session."
        )
        let harness = makeHarness(
            beginDecision: .permissionAlert(alert),
            resumeDecision: .showGuide
        )
        let owner = MainTabRecordingTaskOwner()
        let resumeFinished = expectation(description: "Settings resume finished")
        await harness.flow.start(source: .home)
        await harness.gate.suspendNextPermissionResponse()

        owner.run {
            await harness.flow.respondToPermissionAlert(.openSettings)
        }
        await harness.gate.waitUntilPermissionResponseIsSuspended()

        owner.resumeAfterSettingsWhenCurrentCompletes(harness.flow) {
            resumeFinished.fulfill()
        }
        await harness.gate.releasePermissionResponse()

        await fulfillment(of: [resumeFinished], timeout: 1)
        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        let resumeCallCount = await harness.gate.resumeCallCount()
        XCTAssertEqual(resumeCallCount, 1)
        XCTAssertFalse(owner.hasCurrentAction)
    }

    func testExitFadesBeforePortraitAndIdleTimerRestoration() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)
        await harness.sleeper.blockNextSleep()

        let close = Task { await harness.flow.closeGuide() }
        await harness.sleeper.waitUntilBlocked()

        XCTAssertEqual(harness.flow.route, .exiting(.home))
        XCTAssertFalse(harness.flow.isContentVisible)
        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape])

        await harness.sleeper.releaseBlockedSleep()
        await close.value

        XCTAssertEqual(harness.orientation.events, [.preparePortrait, .enterLandscape, .leaveForPortrait])
        XCTAssertEqual(harness.flow.output, .returned(.home))
    }

    func testCameraEntryDoesNotStartCapture() async {
        let captureStarted = expectation(description: "AV capture must remain stopped in Task 4")
        captureStarted.isInverted = true
        let observer = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.didStartRunningNotification,
            object: nil,
            queue: .main
        ) { _ in
            captureStarted.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let harness = makeHarness(beginDecision: .enterCamera)

        await harness.flow.start(source: .home)
        await fulfillment(of: [captureStarted], timeout: 0.05)

        XCTAssertEqual(harness.flow.route, .camera(.initializing))
    }

    func testInjectedGuideAndCameraRoutesHostOnSimulatorWithoutHardware() async {
        for (decision, expectedRoute) in [
            (RecordingEntryDecision.showGuide, RecordingRoute.guide(.tripod)),
            (.enterCamera, .camera(.initializing))
        ] {
            let harness = makeHarness(beginDecision: decision)
            await harness.flow.start(source: .home)
            let host = UIHostingController(
                rootView: RecordingFlowView(flow: harness.flow, onAction: { _ in })
            )

            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 844, height: 390))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()

            XCTAssertEqual(harness.flow.route, expectedRoute)
            XCTAssertTrue(window.rootViewController === host)
            XCTAssertTrue(host.view.window === window)
            XCTAssertEqual(host.view.bounds.size, CGSize(width: 844, height: 390))
            window.isHidden = true
        }
    }

    func testHostedRouteShellHasNoScrollContainerAndBackAtTripodIsNoOp() async {
        let harness = makeHarness(beginDecision: .showGuide)
        await harness.flow.start(source: .home)
        let host = UIHostingController(
            rootView: RecordingFlowView(flow: harness.flow, onAction: { _ in })
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 844, height: 390))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()

        await harness.flow.backGuide()

        XCTAssertEqual(harness.flow.route, .guide(.tripod))
        XCTAssertFalse(host.view.recursiveSubviews.contains { $0 is UIScrollView })
        XCTAssertEqual(host.traitCollection.userInterfaceStyle, .dark)
        window.isHidden = true
    }

    private func completeGuideAdvance(_ flow: RecordingFlow) async {
        await flow.advanceGuide()
        let transition = try! XCTUnwrap(flow.guideTransition)
        flow.completeGuideTransition(id: transition.id)
    }

    private func makeHarness(
        beginDecision: RecordingEntryDecision?,
        resumeDecision: RecordingEntryDecision? = nil
    ) -> RecordingFlowHarness {
        let gate = RecordingFlowGateProbe(
            beginDecision: beginDecision,
            resumeDecision: resumeDecision
        )
        let marker = RecordingGuideMarkerProbe()
        let orientation = RecordingOrientationProbe()
        let sleeper = RecordingFlowSleeperProbe()
        let flow = RecordingFlow(
            userIDProvider: { "user-a" },
            gateFactory: { _ in gate },
            guideMarker: marker,
            orientationController: orientation,
            sleeper: sleeper
        )
        return RecordingFlowHarness(
            flow: flow,
            gate: gate,
            marker: marker,
            orientation: orientation,
            sleeper: sleeper
        )
    }
}

private extension UIView {
    var recursiveSubviews: [UIView] {
        subviews + subviews.flatMap(\.recursiveSubviews)
    }
}

@MainActor
final class RecordingOrientationControllerTests: XCTestCase {
    func testMostRecentValidLandscapeWinsAndEntryUsesSingleMask() async throws {
        let adapter = RecordingOrientationSystemProbe()
        let controller = RecordingOrientationController(adapter: adapter)
        controller.recordRecentLandscape(.landscapeRight)
        controller.recordRecentLandscape(.landscapeLeft)

        try await controller.enterLandscape()

        XCTAssertEqual(controller.lockedLandscape, .landscapeLeft)
        XCTAssertEqual(
            adapter.events,
            [
                .readIdleTimer(false),
                .setIdleTimer(true),
                .setSupportedOrientation(.landscapeLeft),
                .requestGeometry(.landscapeLeft)
            ]
        )
    }

    func testEntryDefaultsToLandscapeRight() async throws {
        let adapter = RecordingOrientationSystemProbe()
        let controller = RecordingOrientationController(adapter: adapter)

        try await controller.enterLandscape()

        XCTAssertEqual(controller.lockedLandscape, .landscapeRight)
        XCTAssertEqual(adapter.requestedGeometries, [.landscapeRight])
    }

    func testOneEightyDegreeRotationCannotFlipLockedOrientation() async throws {
        let adapter = RecordingOrientationSystemProbe()
        let controller = RecordingOrientationController(adapter: adapter)
        controller.recordRecentLandscape(.landscapeLeft)
        try await controller.enterLandscape()
        let eventsAtLock = adapter.events

        controller.recordRecentLandscape(.landscapeRight)
        try await controller.enterLandscape()

        XCTAssertEqual(controller.lockedLandscape, .landscapeLeft)
        XCTAssertEqual(adapter.events, eventsAtLock)
    }

    func testLeaveRestoresPortraitAndOriginalIdleTimerInOrder() async throws {
        let adapter = RecordingOrientationSystemProbe(isIdleTimerDisabled: false)
        let controller = RecordingOrientationController(adapter: adapter)
        try await controller.enterLandscape()

        await controller.leaveForPortrait()

        XCTAssertNil(controller.lockedLandscape)
        XCTAssertEqual(
            Array(adapter.events.suffix(3)),
            [
                .setSupportedOrientation(.portrait),
                .setIdleTimer(false),
                .requestGeometry(.portrait)
            ]
        )
    }

    func testIdleTimerReleaseKeepsLandscapeLockedAndLeaveIsIdempotent() async throws {
        let adapter = RecordingOrientationSystemProbe(isIdleTimerDisabled: false)
        let controller = RecordingOrientationController(adapter: adapter)
        try await controller.enterLandscape()

        controller.releaseIdleTimer()
        controller.releaseIdleTimer()

        XCTAssertEqual(controller.lockedLandscape, .landscapeRight)
        XCTAssertEqual(Array(adapter.events.suffix(1)), [.setIdleTimer(false)])

        await controller.leaveForPortrait()

        XCTAssertNil(controller.lockedLandscape)
        XCTAssertEqual(
            Array(adapter.events.suffix(3)),
            [
                .setIdleTimer(false),
                .setSupportedOrientation(.portrait),
                .requestGeometry(.portrait)
            ]
        )
    }

    func testOriginallyDisabledIdleTimerIsRestoredAndBrightnessIsUntouched() async throws {
        let adapter = RecordingOrientationSystemProbe(isIdleTimerDisabled: true)
        adapter.brightness = 0.37
        let controller = RecordingOrientationController(adapter: adapter)

        try await controller.enterLandscape()
        await controller.leaveForPortrait()

        XCTAssertTrue(adapter.isIdleTimerDisabled)
        XCTAssertEqual(adapter.brightness, 0.37)
    }

    func testPortraitPreparationDoesNotDisableIdleTimer() async throws {
        let adapter = RecordingOrientationSystemProbe(isIdleTimerDisabled: false)
        let controller = RecordingOrientationController(adapter: adapter)

        try await controller.prepareForPortraitEntry()

        XCTAssertEqual(
            adapter.events,
            [
                .setSupportedOrientation(.portrait),
                .requestGeometry(.portrait)
            ]
        )
        XCTAssertFalse(adapter.isIdleTimerDisabled)
    }

    func testAppOrientationLockDefaultsAndExitsToPortrait() async {
        RecordingSupportedOrientationLock.mask = .portrait
        let adapter = UIApplicationRecordingOrientationAdapter()
        let controller = RecordingOrientationController(adapter: adapter)

        await controller.leaveForPortrait()

        XCTAssertEqual(RecordingSupportedOrientationLock.mask, .portrait)
    }

    func testLeaveRestoresIdleTimerEvenWhenPortraitGeometryFails() async throws {
        let adapter = RecordingOrientationSystemProbe(isIdleTimerDisabled: false)
        let controller = RecordingOrientationController(adapter: adapter)
        try await controller.enterLandscape()
        adapter.geometryError = { orientation in
            orientation == .portrait ? RecordingGeometryUpdateError.requestFailed : nil
        }

        await controller.leaveForPortrait()

        let cleanupEvents = Array(adapter.events.suffix(3))
        XCTAssertEqual(
            cleanupEvents,
            [
                .setSupportedOrientation(.portrait),
                .setIdleTimer(false),
                .requestGeometry(.portrait)
            ]
        )
        XCTAssertFalse(adapter.isIdleTimerDisabled)
        XCTAssertNil(controller.lockedLandscape)
    }

    func testGeometryUpdateWithoutWindowSceneReportsFailure() async {
        let adapter = UIApplicationRecordingOrientationAdapter(windowSceneProvider: { nil })

        do {
            try await adapter.requestGeometryUpdate(.portrait)
            XCTFail("Expected a missing window scene error")
        } catch {
            XCTAssertEqual(error as? RecordingGeometryUpdateError, .windowSceneUnavailable)
        }
    }

    func testDeviceLandscapeMapsToPhysicallyMatchingInterfaceOrientation() {
        XCTAssertEqual(
            RecordingLandscapeOrientation(deviceOrientation: .landscapeLeft),
            .landscapeRight
        )
        XCTAssertEqual(
            RecordingLandscapeOrientation(deviceOrientation: .landscapeRight),
            .landscapeLeft
        )
        XCTAssertNil(RecordingLandscapeOrientation(deviceOrientation: .portrait))
    }
}

private struct RecordingFlowHarness {
    let flow: RecordingFlow
    let gate: RecordingFlowGateProbe
    let marker: RecordingGuideMarkerProbe
    let orientation: RecordingOrientationProbe
    let sleeper: RecordingFlowSleeperProbe
}

private actor RecordingFlowGateProbe: RecordingEntryGating {
    private let beginDecision: RecordingEntryDecision?
    private let resumeDecision: RecordingEntryDecision?
    private var beginCalls = 0
    private var resumeCalls = 0
    private var actions: [RecordingPermissionAlertAction] = []
    private var shouldSuspendBegin = false
    private var beginIsSuspended = false
    private var beginContinuation: CheckedContinuation<Void, Never>?
    private var shouldSuspendPermissionResponse = false
    private var permissionResponseIsSuspended = false
    private var permissionResponseContinuation: CheckedContinuation<Void, Never>?

    init(
        beginDecision: RecordingEntryDecision?,
        resumeDecision: RecordingEntryDecision?
    ) {
        self.beginDecision = beginDecision
        self.resumeDecision = resumeDecision
    }

    func begin() async -> RecordingEntryDecision? {
        beginCalls += 1
        if shouldSuspendBegin {
            beginIsSuspended = true
            await withCheckedContinuation { beginContinuation = $0 }
        }
        return beginDecision
    }

    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {
        actions.append(action)
        guard shouldSuspendPermissionResponse else { return }
        shouldSuspendPermissionResponse = false
        permissionResponseIsSuspended = true
        await withCheckedContinuation { permissionResponseContinuation = $0 }
    }

    func resumeAfterSettings() async -> RecordingEntryDecision? {
        resumeCalls += 1
        return resumeDecision
    }

    func beginCallCount() -> Int { beginCalls }
    func resumeCallCount() -> Int { resumeCalls }
    func permissionActions() -> [RecordingPermissionAlertAction] { actions }

    func suspendNextBegin() {
        shouldSuspendBegin = true
    }

    func waitUntilBeginIsSuspended() async {
        while !beginIsSuspended { await Task.yield() }
    }

    func releaseBegin() {
        shouldSuspendBegin = false
        beginIsSuspended = false
        beginContinuation?.resume()
        beginContinuation = nil
    }

    func suspendNextPermissionResponse() {
        shouldSuspendPermissionResponse = true
    }

    func waitUntilPermissionResponseIsSuspended() async {
        while !permissionResponseIsSuspended { await Task.yield() }
    }

    func releasePermissionResponse() {
        permissionResponseIsSuspended = false
        permissionResponseContinuation?.resume()
        permissionResponseContinuation = nil
    }
}

private actor RecordingGuideMarkerProbe: RecordingGuideMarking {
    private var userIDs: [String] = []

    func markSeen(userID: String) async {
        userIDs.append(userID)
    }

    func markedUserIDs() -> [String] { userIDs }
}

@MainActor
private final class RecordingOrientationProbe: RecordingOrientationControlling {
    enum Event: Equatable {
        case preparePortrait
        case enterLandscape
        case leaveForPortrait
    }

    private(set) var events: [Event] = []
    private(set) var lockedLandscape: RecordingLandscapeOrientation?
    var onEnterLandscape: (() -> Void)?
    var preparePortraitError: (any Error)?
    var enterLandscapeError: (any Error)?
    private var shouldSuspendLandscapeEntry = false
    private var landscapeEntryIsSuspended = false
    private var landscapeEntryContinuation: CheckedContinuation<Void, Never>?
    private var recentLandscape: RecordingLandscapeOrientation?

    func prepareForPortraitEntry() async throws {
        events.append(.preparePortrait)
        if let preparePortraitError { throw preparePortraitError }
    }

    func enterLandscape() async throws {
        onEnterLandscape?()
        events.append(.enterLandscape)
        if let enterLandscapeError { throw enterLandscapeError }
        if shouldSuspendLandscapeEntry {
            shouldSuspendLandscapeEntry = false
            landscapeEntryIsSuspended = true
            await withCheckedContinuation { landscapeEntryContinuation = $0 }
        }
        lockedLandscape = recentLandscape ?? .landscapeRight
    }

    func leaveForPortrait() async {
        events.append(.leaveForPortrait)
        lockedLandscape = nil
    }

    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        recentLandscape = orientation
    }

    func suspendNextLandscapeEntry() {
        shouldSuspendLandscapeEntry = true
    }

    func waitUntilLandscapeEntryIsSuspended() async {
        while !landscapeEntryIsSuspended { await Task.yield() }
    }

    func releaseLandscapeEntry() {
        landscapeEntryIsSuspended = false
        landscapeEntryContinuation?.resume()
        landscapeEntryContinuation = nil
    }
}

private actor RecordingFlowSleeperProbe: RecordingFlowSleeping {
    private var durations: [Duration] = []
    private var shouldBlockNext = false
    private var isBlocked = false
    private var continuation: CheckedContinuation<Void, Never>?

    func sleep(for duration: Duration) async {
        durations.append(duration)
        guard shouldBlockNext else { return }
        shouldBlockNext = false
        isBlocked = true
        await withCheckedContinuation { continuation = $0 }
    }

    func recordedDurations() -> [Duration] { durations }

    func blockNextSleep() {
        shouldBlockNext = true
    }

    func waitUntilBlocked() async {
        while !isBlocked { await Task.yield() }
    }

    func releaseBlockedSleep() {
        isBlocked = false
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
private final class RecordingActionSuspension {
    private var continuation: CheckedContinuation<Void, Never>?

    func suspend() async {
        await withCheckedContinuation { continuation = $0 }
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
private final class RecordingOrientationSystemProbe: RecordingOrientationSystemAdapting {
    enum Event: Equatable {
        case readIdleTimer(Bool)
        case setIdleTimer(Bool)
        case setSupportedOrientation(RecordingInterfaceOrientation)
        case requestGeometry(RecordingInterfaceOrientation)
    }

    private var idleTimerDisabled: Bool
    private(set) var events: [Event] = []
    var brightness: CGFloat = 0.5
    var geometryError: ((RecordingInterfaceOrientation) -> (any Error)?)?

    init(isIdleTimerDisabled: Bool = false) {
        idleTimerDisabled = isIdleTimerDisabled
    }

    var isIdleTimerDisabled: Bool {
        get {
            events.append(.readIdleTimer(idleTimerDisabled))
            return idleTimerDisabled
        }
        set {
            idleTimerDisabled = newValue
            events.append(.setIdleTimer(newValue))
        }
    }

    var requestedGeometries: [RecordingInterfaceOrientation] {
        events.compactMap {
            guard case let .requestGeometry(orientation) = $0 else { return nil }
            return orientation
        }
    }

    func setSupportedInterfaceOrientation(_ orientation: RecordingInterfaceOrientation) {
        events.append(.setSupportedOrientation(orientation))
    }

    func requestGeometryUpdate(_ orientation: RecordingInterfaceOrientation) async throws {
        events.append(.requestGeometry(orientation))
        if let error = geometryError?(orientation) { throw error }
    }
}
