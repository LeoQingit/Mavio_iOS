import Foundation
import XCTest
@testable import Mavio

private extension Array where Element == AnalysisSchedulerDirective {
    var startedLease: AnalysisExecutionLease? {
        compactMap {
            if case .start(let lease) = $0 { return lease }
            return nil
        }.first
    }

    var startedSessionID: UUID? {
        startedLease?.sessionID
    }

    var cancelledSessionID: UUID? {
        compactMap {
            if case .cancel(let lease) = $0 { return lease.sessionID }
            return nil
        }.first
    }
}

final class AnalysisExecutionSchedulerTests: XCTestCase {
    func testABCCompletionRestoresBThenA() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        let enterB = await scheduler.enter(b)
        XCTAssertEqual(enterB.cancelledSessionID, a)
        let startB = await scheduler.workerStopped(leaseA)
        let leaseB = try XCTUnwrap(startB.startedLease)
        let enterC = await scheduler.enter(c)
        let repeatedEnterC = await scheduler.enter(c)
        XCTAssertEqual(enterC.cancelledSessionID, b)
        XCTAssertEqual(repeatedEnterC, [])
        let startC = await scheduler.workerStopped(leaseB)
        let leaseC = try XCTUnwrap(startC.startedLease)

        let restoreB = await scheduler.completed(leaseC)
        XCTAssertEqual(restoreB.startedSessionID, b)
        let restoredLeaseB = try XCTUnwrap(restoreB.startedLease)
        let restoreA = await scheduler.completed(restoredLeaseB)
        XCTAssertEqual(restoreA.startedSessionID, a)
    }

    func testSameActiveEntryIsIdempotent() async {
        let scheduler = AnalysisExecutionScheduler()
        let id = UUID()

        _ = await scheduler.enter(id)

        let directives = await scheduler.enter(id)
        XCTAssertEqual(directives, [])
    }

    func testCameraReservationStopsActiveWorkerAndCancellationResumesIt() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let sessionID = UUID()
        let start = await scheduler.enter(sessionID)
        let lease = try XCTUnwrap(start.startedLease)

        let reservation = await scheduler.beginCameraReservation()
        let whileStopping = await scheduler.cancelCameraReservation(
            token: reservation.token
        )
        let resumed = await scheduler.workerStopped(lease)

        XCTAssertEqual(reservation.directives, [.cancel(lease)])
        XCTAssertEqual(whileStopping, [])
        XCTAssertEqual(resumed.startedSessionID, sessionID)
        XCTAssertNotEqual(resumed.startedLease, lease)
    }

    func testCameraPromotionAfterWorkerStopsRunsRecordedSessionThenRestoresPriorSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let priorSessionID = UUID()
        let recordedSessionID = UUID()
        let priorStart = await scheduler.enter(priorSessionID)
        let priorLease = try XCTUnwrap(priorStart.startedLease)
        let reservation = await scheduler.beginCameraReservation()

        let whileReserved = await scheduler.workerStopped(priorLease)
        let recordedStart = await scheduler.promoteCameraReservation(
            token: reservation.token,
            to: recordedSessionID
        )
        let recordedLease = try XCTUnwrap(recordedStart.startedLease)
        let restored = await scheduler.completed(recordedLease)

        XCTAssertEqual(reservation.directives, [.cancel(priorLease)])
        XCTAssertEqual(whileReserved, [])
        XCTAssertEqual(recordedLease.sessionID, recordedSessionID)
        XCTAssertEqual(restored.startedSessionID, priorSessionID)
    }

    func testDuplicateCameraBeginAndCancelAreIdempotent() async {
        let scheduler = AnalysisExecutionScheduler()

        let first = await scheduler.beginCameraReservation()
        let duplicate = await scheduler.beginCameraReservation()
        let firstCancel = await scheduler.cancelCameraReservation(token: first.token)
        let duplicateCancel = await scheduler.cancelCameraReservation(token: first.token)

        XCTAssertEqual(duplicate.token, first.token)
        XCTAssertEqual(duplicate.directives, [])
        XCTAssertEqual(firstCancel, [])
        XCTAssertEqual(duplicateCancel, [])
    }

    func testCameraReservationsAreIdempotentPerRequestAndNewestAttemptKeepsPriority() async {
        let scheduler = AnalysisExecutionScheduler()
        let requestA = UUID()
        let requestB = UUID()
        let sessionA = UUID()
        let sessionB = UUID()

        let first = await scheduler.beginCameraReservation(requestID: requestA)
        let duplicate = await scheduler.beginCameraReservation(requestID: requestA)
        let newest = await scheduler.beginCameraReservation(requestID: requestB)
        let duplicateAfterSupersession = await scheduler.beginCameraReservation(
            requestID: requestA
        )

        XCTAssertEqual(first.token, duplicate.token)
        XCTAssertNotEqual(first.token, newest.token)
        guard duplicateAfterSupersession.token == first.token else {
            XCTFail("A repeated begin must retain its original attempt token")
            return
        }
        let supersededPromotion = await scheduler.promoteCameraReservation(
            token: first.token,
            to: sessionA
        )
        XCTAssertEqual(supersededPromotion, [])
        let newestPromotion = await scheduler.promoteCameraReservation(
            token: newest.token,
            to: sessionB
        )
        guard case let .start(newestLease)? = newestPromotion.first else {
            XCTFail("The newest Camera attempt must start first")
            return
        }
        XCTAssertEqual(newestLease.sessionID, sessionB)

        let resumed = await scheduler.completed(newestLease)
        guard case let .start(resumedLease)? = resumed.first else {
            XCTFail("The superseded attempt's valid Session must remain queued")
            return
        }
        XCTAssertEqual(resumedLease.sessionID, sessionA)
    }

    func testStaleCameraTokenCannotCancelOrPromoteNewReservation() async {
        let scheduler = AnalysisExecutionScheduler()
        let stale = await scheduler.beginCameraReservation()
        _ = await scheduler.cancelCameraReservation(token: stale.token)
        let current = await scheduler.beginCameraReservation()

        let staleCancel = await scheduler.cancelCameraReservation(token: stale.token)
        let stalePromote = await scheduler.promoteCameraReservation(
            token: stale.token,
            to: UUID()
        )
        let pendingSessionID = UUID()
        let pendingEntry = await scheduler.enter(pendingSessionID)
        let currentCancel = await scheduler.cancelCameraReservation(token: current.token)

        XCTAssertNotEqual(current.token, stale.token)
        XCTAssertEqual(staleCancel, [])
        XCTAssertEqual(stalePromote, [])
        XCTAssertEqual(pendingEntry, [])
        XCTAssertEqual(currentCancel.startedSessionID, pendingSessionID)
    }

    func testPromotionBeforePriorWorkerStopsWaitsWithoutConcurrentLease() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let priorSessionID = UUID()
        let recordedSessionID = UUID()
        let priorStart = await scheduler.enter(priorSessionID)
        let priorLease = try XCTUnwrap(priorStart.startedLease)
        let reservation = await scheduler.beginCameraReservation()

        let earlyPromotion = await scheduler.promoteCameraReservation(
            token: reservation.token,
            to: recordedSessionID
        )
        let leaseBeforeStop = await scheduler.activeLease
        let recordedStart = await scheduler.workerStopped(priorLease)

        XCTAssertEqual(earlyPromotion, [])
        XCTAssertEqual(leaseBeforeStop, priorLease)
        XCTAssertEqual(recordedStart.startedSessionID, recordedSessionID)
    }

    func testPromotedSessionFailureRestoresPriorSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let priorSessionID = UUID()
        let recordedSessionID = UUID()
        let priorStart = await scheduler.enter(priorSessionID)
        let priorLease = try XCTUnwrap(priorStart.startedLease)
        let reservation = await scheduler.beginCameraReservation()
        _ = await scheduler.workerStopped(priorLease)
        let recordedStart = await scheduler.promoteCameraReservation(
            token: reservation.token,
            to: recordedSessionID
        )
        let recordedLease = try XCTUnwrap(recordedStart.startedLease)

        let restored = await scheduler.failed(recordedLease, pageVisible: false)

        XCTAssertEqual(restored.startedSessionID, priorSessionID)
    }

    func testLogoutInvalidatesCameraReservationToken() async {
        let scheduler = AnalysisExecutionScheduler()
        let reservation = await scheduler.beginCameraReservation()

        let logout = await scheduler.logout()
        let staleCancel = await scheduler.cancelCameraReservation(token: reservation.token)
        let stalePromote = await scheduler.promoteCameraReservation(
            token: reservation.token,
            to: UUID()
        )
        let freshEntry = await scheduler.enter(UUID())

        XCTAssertEqual(logout, [])
        XCTAssertEqual(staleCancel, [])
        XCTAssertEqual(stalePromote, [])
        XCTAssertNotNil(freshEntry.startedLease)
    }

    func testVisibleFailureHoldsUntilHomeRelease() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let start = await scheduler.enter(UUID())
        let lease = try XCTUnwrap(start.startedLease)

        let failed = await scheduler.failed(lease, pageVisible: true)
        let activeLease = await scheduler.activeLease
        let prioritySessionID = await scheduler.prioritySessionID
        XCTAssertEqual(failed, [])
        XCTAssertNil(activeLease)
        XCTAssertEqual(prioritySessionID, lease.sessionID)
    }

    func testRepeatedPriorityEntryDoesNotDuplicateRestoration() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        let enterB = await scheduler.enter(b)
        let repeatedEnterB = await scheduler.enter(b)
        let startB = await scheduler.workerStopped(leaseA)
        let leaseB = try XCTUnwrap(startB.startedLease)
        XCTAssertEqual(enterB.cancelledSessionID, a)
        XCTAssertEqual(repeatedEnterB, [])

        let restoreA = await scheduler.completed(leaseB)
        XCTAssertEqual(restoreA.startedSessionID, a)
    }

    func testLatestReentryDuringCancellationStartsNewLeaseAbovePendingSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let reenterA = await scheduler.enter(a)
        let restartA = await scheduler.workerStopped(leaseA)
        let replacementLeaseA = try XCTUnwrap(restartA.startedLease)
        let restoreB = await scheduler.completed(replacementLeaseA)

        XCTAssertEqual(reenterA, [])
        XCTAssertEqual(replacementLeaseA.sessionID, a)
        XCTAssertNotEqual(replacementLeaseA, leaseA)
        XCTAssertEqual(restoreB.startedSessionID, b)
    }

    func testPriorityReportsLatestEntryDuringCancellationHandoff() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let priorityB = await scheduler.prioritySessionID
        _ = await scheduler.enter(c)
        let priorityC = await scheduler.prioritySessionID
        let startC = await scheduler.workerStopped(leaseA)

        XCTAssertEqual(priorityB, b)
        XCTAssertEqual(priorityC, c)
        XCTAssertEqual(startC.startedSessionID, c)
    }

    func testReenteringVisibleFailedSessionRemainsHeldWithoutStarting() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let id = UUID()

        let start = await scheduler.enter(id)
        let lease = try XCTUnwrap(start.startedLease)
        _ = await scheduler.failed(lease, pageVisible: true)
        let reenter = await scheduler.enter(id)
        let activeLease = await scheduler.activeLease
        let prioritySessionID = await scheduler.prioritySessionID

        XCTAssertEqual(reenter, [])
        XCTAssertNil(activeLease)
        XCTAssertEqual(prioritySessionID, id)
    }

    func testEnteringAnotherSessionReleasesVisibleFailedPriorityAndRestoresEarlierSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let startB = await scheduler.workerStopped(leaseA)
        let leaseB = try XCTUnwrap(startB.startedLease)
        _ = await scheduler.failed(leaseB, pageVisible: true)

        let startC = await scheduler.enter(c)
        let leaseC = try XCTUnwrap(startC.startedLease)
        let restoreA = await scheduler.completed(leaseC)

        XCTAssertEqual(leaseC.sessionID, c)
        XCTAssertEqual(restoreA.startedSessionID, a)
    }

    func testCompletionFromCancelledLeaseDoesNotReplacePendingPriority() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)

        let completed = await scheduler.completed(leaseA)
        let startB = await scheduler.workerStopped(leaseA)
        XCTAssertEqual(completed, [])
        XCTAssertEqual(startB.startedSessionID, b)
    }

    func testDurablyCompletedCancellingWorkerIsNotRestoredAfterReplacement() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let startB = await scheduler.workerStopped(leaseA, discardingSession: true)
        let leaseB = try XCTUnwrap(startB.startedLease)

        let afterB = await scheduler.completed(leaseB)
        let activeLease = await scheduler.activeLease
        let prioritySessionID = await scheduler.prioritySessionID

        XCTAssertEqual(afterB, [])
        XCTAssertNil(activeLease)
        XCTAssertNil(prioritySessionID)
    }

    func testOffscreenFailureRemovesSessionAndRestoresPriorSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let startB = await scheduler.workerStopped(leaseA)
        let leaseB = try XCTUnwrap(startB.startedLease)

        let restoreA = await scheduler.failed(leaseB, pageVisible: false)
        XCTAssertEqual(restoreA.startedSessionID, a)
    }

    func testReleasingVisibleFailureRestoresPriorSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let a = UUID()
        let b = UUID()

        let startA = await scheduler.enter(a)
        let leaseA = try XCTUnwrap(startA.startedLease)
        _ = await scheduler.enter(b)
        let startB = await scheduler.workerStopped(leaseA)
        let leaseB = try XCTUnwrap(startB.startedLease)
        _ = await scheduler.failed(leaseB, pageVisible: true)

        let restoreA = await scheduler.releaseFailedPriority(b)
        XCTAssertEqual(restoreA.startedSessionID, a)
    }

    func testEnteringPersistedFailurePreemptsWithoutStartingFailedSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let activeID = UUID()
        let failedID = UUID()

        let start = await scheduler.enter(activeID)
        let activeLease = try XCTUnwrap(start.startedLease)
        let enterFailed = await scheduler.enterFailedPriority(failedID)
        let afterStop = await scheduler.workerStopped(activeLease)
        let prioritySessionID = await scheduler.prioritySessionID
        let currentLease = await scheduler.activeLease

        XCTAssertEqual(enterFailed, [.cancel(activeLease)])
        XCTAssertEqual(afterStop, [])
        XCTAssertEqual(prioritySessionID, failedID)
        XCTAssertNil(currentLease)
    }

    func testRetryFailedPriorityStartsHeldSessionWithoutRestoringPrevious() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let previousID = UUID()
        let failedID = UUID()

        let previousStart = await scheduler.enter(previousID)
        let previousLease = try XCTUnwrap(previousStart.startedLease)
        _ = await scheduler.enterFailedPriority(failedID)
        _ = await scheduler.workerStopped(previousLease)

        let retry = await scheduler.retryFailedPriority(failedID)
        let prioritySessionID = await scheduler.prioritySessionID

        XCTAssertEqual(retry.startedSessionID, failedID)
        XCTAssertEqual(prioritySessionID, failedID)
    }

    func testRetryDuringPreemptionStartsFailedSessionAfterWorkerStops() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let previousID = UUID()
        let failedID = UUID()

        let previousStart = await scheduler.enter(previousID)
        let previousLease = try XCTUnwrap(previousStart.startedLease)
        _ = await scheduler.enterFailedPriority(failedID)

        let retry = await scheduler.retryFailedPriority(failedID)
        let afterStop = await scheduler.workerStopped(previousLease)
        let repeatedRetry = await scheduler.retryFailedPriority(failedID)

        XCTAssertEqual(retry, [])
        XCTAssertEqual(afterStop.startedSessionID, failedID)
        XCTAssertEqual(repeatedRetry, [])
    }

    func testRetryFailedPriorityFirstTapWins() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let failedID = UUID()

        _ = await scheduler.enterFailedPriority(failedID)

        let firstRetry = await scheduler.retryFailedPriority(failedID)
        let secondRetry = await scheduler.retryFailedPriority(failedID)
        let activeLease = await scheduler.activeLease

        XCTAssertNotNil(firstRetry.startedLease)
        XCTAssertEqual(secondRetry, [])
        XCTAssertEqual(activeLease, firstRetry.startedLease)
    }

    func testStaleLeaseCallbacksDoNothing() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let start = await scheduler.enter(UUID())
        let lease = try XCTUnwrap(start.startedLease)
        let staleLease = AnalysisExecutionLease(sessionID: lease.sessionID, token: UUID())

        let stopped = await scheduler.workerStopped(staleLease)
        let completed = await scheduler.completed(staleLease)
        let failed = await scheduler.failed(staleLease, pageVisible: false)
        let activeLease = await scheduler.activeLease
        let isCurrent = await scheduler.isCurrent(lease)
        let staleIsCurrent = await scheduler.isCurrent(staleLease)
        XCTAssertEqual(stopped, [])
        XCTAssertEqual(completed, [])
        XCTAssertEqual(failed, [])
        XCTAssertEqual(activeLease, lease)
        XCTAssertTrue(isCurrent)
        XCTAssertFalse(staleIsCurrent)
    }

    func testLogoutAfterCancellationDoesNotEmitDuplicateCancelAndClearsState() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let startA = await scheduler.enter(UUID())
        let leaseA = try XCTUnwrap(startA.startedLease)
        let enterB = await scheduler.enter(UUID())

        let logout = await scheduler.logout()
        let activeLease = await scheduler.activeLease
        let prioritySessionID = await scheduler.prioritySessionID
        let stopped = await scheduler.workerStopped(leaseA)
        XCTAssertEqual(enterB, [.cancel(leaseA)])
        XCTAssertEqual(logout, [])
        XCTAssertNil(activeLease)
        XCTAssertNil(prioritySessionID)
        XCTAssertEqual(stopped, [])
    }

    func testLogoutCancelsNonCancellingActiveLease() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let start = await scheduler.enter(UUID())
        let lease = try XCTUnwrap(start.startedLease)

        let logout = await scheduler.logout()
        let activeLease = await scheduler.activeLease
        let prioritySessionID = await scheduler.prioritySessionID

        XCTAssertEqual(logout, [.cancel(lease)])
        XCTAssertNil(activeLease)
        XCTAssertNil(prioritySessionID)
    }

    func testRetiringQueuedSessionLeavesActiveWorkRunning() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let activeID = UUID()
        let queuedID = UUID()
        let activeStart = await scheduler.enter(activeID)
        let activeLease = try XCTUnwrap(activeStart.startedLease)
        _ = await scheduler.enter(queuedID)

        let retirement = await scheduler.retire(queuedID)
        let afterStop = await scheduler.workerStopped(activeLease)

        XCTAssertEqual(retirement, [])
        XCTAssertEqual(afterStop.startedSessionID, activeID)
    }

    func testRetiringActiveSessionCancelsExactlyOnceAndStartsNextAfterStop() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let nextID = UUID()
        let activeID = UUID()
        let nextStart = await scheduler.enter(nextID)
        let nextLease = try XCTUnwrap(nextStart.startedLease)
        _ = await scheduler.enter(activeID)
        let activeStart = await scheduler.workerStopped(nextLease)
        let activeLease = try XCTUnwrap(activeStart.startedLease)

        let first = await scheduler.retire(activeID)
        let duplicate = await scheduler.retire(activeID)
        let afterStop = await scheduler.workerStopped(activeLease)
        let afterNext = try XCTUnwrap(afterStop.startedLease)
        let completedNext = await scheduler.completed(afterNext)

        XCTAssertEqual(first, [.cancel(activeLease)])
        XCTAssertEqual(duplicate, [])
        XCTAssertEqual(afterStop.startedSessionID, nextID)
        XCTAssertEqual(completedNext, [])
    }

    func testRetiringFailedPriorityHolderReleasesNextQueuedSession() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let nextID = UUID()
        let failedID = UUID()
        let nextStart = await scheduler.enter(nextID)
        let nextLease = try XCTUnwrap(nextStart.startedLease)
        _ = await scheduler.enterFailedPriority(failedID)
        _ = await scheduler.workerStopped(nextLease)

        let retirement = await scheduler.retire(failedID)

        XCTAssertEqual(retirement.startedSessionID, nextID)
    }

    func testRetiringAbsentOrCompletedSessionIsNoOp() async throws {
        let scheduler = AnalysisExecutionScheduler()
        let completedID = UUID()
        let completedStart = await scheduler.enter(completedID)
        let completedLease = try XCTUnwrap(completedStart.startedLease)
        _ = await scheduler.completed(completedLease)

        let completed = await scheduler.retire(completedID)
        let absent = await scheduler.retire(UUID())

        XCTAssertEqual(completed, [])
        XCTAssertEqual(absent, [])
    }
}
