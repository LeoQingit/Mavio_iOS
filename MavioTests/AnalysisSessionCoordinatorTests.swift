import CoreMedia
import Foundation
import MavioVideoClipper
import Observation
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class AnalysisSessionCoordinatorTests: XCTestCase {
    func testIdentityLossClearsPublishedSessionsWithoutDeletingAccountStore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a")
        _ = try await store.createProvisional(session)
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        await coordinator.reload()
        XCTAssertEqual(coordinator.sessions.map(\.id), [session.id])

        await userCore.update(user: nil)
        await coordinator.identityDidDisappear()

        XCTAssertTrue(coordinator.sessions.isEmpty)
        let persisted = try await store.load(id: session.id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.id, session.id)
    }

    func testColdStartReloadPublishesSessionsWithoutPreparingThumbnails() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a", cardThumbnailFileName: "session.png")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([1]).write(to: source)
        let paths = try await store.create(session, sourceURL: source)
        let thumbnailURL = paths.thumbnails.appendingPathComponent("session.png")
        try Data([2]).write(to: thumbnailURL)
        let thumbnailRequested = expectation(description: "reload requests thumbnail")
        thumbnailRequested.isInverted = true
        let cache = AnalysisSessionThumbnailCache(
            loader: AnalysisSessionThumbnailLoader { _ in
                thumbnailRequested.fulfill()
                return nil
            }
        )
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            thumbnailImageCache: cache
        )
        let sessionsPublished = expectation(description: "sessions published")
        withObservationTracking {
            _ = coordinator.sessions
        } onChange: {
            Task { @MainActor in
                XCTAssertEqual(
                    coordinator.pathsBySessionID[session.id]?.directory,
                    paths.directory
                )
                XCTAssertEqual(coordinator.thumbnailRevision(for: session.id), 1)
                sessionsPublished.fulfill()
            }
        }

        await coordinator.reload()

        await fulfillment(of: [sessionsPublished, thumbnailRequested], timeout: 0.2)
        XCTAssertEqual(coordinator.sessions.map(\.id), [session.id])
        XCTAssertNil(
            cache.image(
                for: AnalysisSessionThumbnailKey(url: thumbnailURL, revision: 1)
            )
        )
    }

    func testColdStartReloadPublishesPersistedThumbnailRevisionToPreexistingHomeObservation()
        async throws
    {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        let initialIdentity = await userCore.currentIdentity()
        XCTAssertNil(initialIdentity)
        let session = makeSession(owner: "user-a", cardThumbnailFileName: "session.png")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([1]).write(to: source)
        let paths = try await store.create(session, sourceURL: source)
        let thumbnailData = try XCTUnwrap(
            UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            }.pngData()
        )
        let persistedThumbnailURL = paths.thumbnails.appendingPathComponent("session.png")
        try thumbnailData.write(to: persistedThumbnailURL, options: .atomic)
        let thumbnailCache = AnalysisSessionThumbnailCache()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            thumbnailImageCache: thumbnailCache
        )
        let revisionChanged = expectation(description: "persisted thumbnail revision changed")
        let sessionPublished = expectation(description: "session published with thumbnail revision")
        let thumbnailKey = AnalysisSessionThumbnailKey(url: persistedThumbnailURL, revision: 1)
        withObservationTracking {
            _ = coordinator.thumbnailRevision(for: session.id)
        } onChange: {
            revisionChanged.fulfill()
        }
        withObservationTracking {
            _ = coordinator.sessions
        } onChange: {
            Task { @MainActor in
                XCTAssertEqual(
                    coordinator.pathsBySessionID[session.id]?.directory,
                    paths.directory
                )
                XCTAssertEqual(coordinator.thumbnailRevision(for: session.id), 1)
                sessionPublished.fulfill()
            }
        }

        await userCore.update(user: User(id: "user-a"))
        await coordinator.reload()

        XCTAssertEqual(coordinator.sessions.map(\.id), [session.id])
        let loadedPaths = try XCTUnwrap(coordinator.pathsBySessionID[session.id])
        let loadedThumbnail = loadedPaths.thumbnails.appendingPathComponent("session.png")
        XCTAssertNotNil(UIImage(contentsOfFile: loadedThumbnail.path))
        let identity = await userCore.currentIdentity()
        XCTAssertEqual(identity?.userID, "user-a")
        await fulfillment(of: [revisionChanged, sessionPublished], timeout: 0.2)
        XCTAssertEqual(coordinator.thumbnailRevision(for: session.id), 1)
        XCTAssertNil(thumbnailCache.image(for: thumbnailKey))
        let preparedThumbnail = await thumbnailCache.prepare(thumbnailKey)
        XCTAssertNotNil(preparedThumbnail)
        let size = CGSize(width: 68, height: 50)
        let render: (URL?) throws -> Data = { url in
            let renderer = ImageRenderer(
                content: AnalysisSessionThumbnailImage(
                    thumbnailURL: url,
                    thumbnailRevision: 1,
                    cache: thumbnailCache
                )
                .frame(width: size.width, height: size.height)
            )
            renderer.proposedSize = ProposedViewSize(size)
            renderer.scale = 1
            renderer.isOpaque = true
            return try XCTUnwrap(renderer.uiImage?.pngData())
        }
        XCTAssertNotEqual(try render(loadedThumbnail), try render(nil))

        await coordinator.reload()

        XCTAssertEqual(coordinator.thumbnailRevision(for: session.id), 1)
    }

    func testRestoredCredentialPlaceholderCannotSelectAnAccountDirectoryOnReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "stored"))
        )
        _ = try await userCore.restoreCredential()
        let coordinator = AnalysisSessionCoordinator(
            store: AnalysisSessionStore(rootURL: root),
            userCore: userCore
        )

        await coordinator.reload()

        let identity = await userCore.currentIdentity()
        XCTAssertNil(identity)
        XCTAssertTrue(coordinator.sessions.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testRejectedFinalizationBackgroundTaskBecomesManualRetryWithoutCancellingWriter() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        backgroundTasks.rejectNextAcquisition()
        let inspection = RecordedInspectionCountProbe()
        let registry = RecordingFinalizationRegistry()
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in inspection.inspect() },
            finalizationRegistry: registry,
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await backgroundTasks.waitUntilStarted()
        for _ in 0..<200 where fixture.coordinator.analysisTaskToken(sessionID: sessionID) != nil {
            await Task.yield()
        }

        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 0)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertFalse(finalization.handle.isCompleted)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: sessionID))
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.failureKind, .preparing)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.output.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
        let identity = preparation.reservation.identity
        let retained = await registry.handle(
            sessionID: sessionID,
            recordingIdentity: UserSessionIdentity(
                userID: identity.userID,
                generation: preparation.draftPaths.draft.finalizationOwnerGeneration
            ),
            requestingIdentity: identity
        )
        XCTAssertNotNil(retained)

        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertEqual(backgroundTasks.endCount, 0)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)
    }

    func testFinalizationBackgroundTaskExpirationLeavesManualRetryWithoutCancellingWriter() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let inspection = RecordedInspectionCountProbe()
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in inspection.inspect() },
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await backgroundTasks.waitUntilStarted()

        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 0)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertFalse(finalization.handle.isCompleted)

        backgroundTasks.expire()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let failed = try XCTUnwrap(fixture.coordinator.session(id: sessionID))
        XCTAssertEqual(failed.state, .failed)
        XCTAssertEqual(failed.failureKind, .preparing)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.output.path))
        XCTAssertEqual(backgroundTasks.endCount, 1)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: sessionID))
        let invocationCountAfterExpiration = await runner.invocationCount
        XCTAssertEqual(invocationCountAfterExpiration, 0)
        XCTAssertFalse(finalization.handle.isCompleted)

        await finalization.succeed()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(inspection.invocationCount, 0)
        let invocationCountAfterSettlement = await runner.invocationCount
        XCTAssertEqual(invocationCountAfterSettlement, 0)
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)

        fixture.coordinator.retrySession(sessionID)
        await runner.waitUntilStarted()

        XCTAssertEqual(inspection.invocationCount, 1)
        XCTAssertEqual(backgroundTasks.beginCount, 1)
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testFinalizationBackgroundTaskEndsBeforeInspectionAfterWriterSettles() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let inspection = SuspendedRecordedInspectionProbe()
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in try await inspection.inspect() },
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await backgroundTasks.waitUntilStarted()
        await finalization.succeed()
        await inspection.waitUntilStarted()

        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 1)
        let inspectionCount = await inspection.invocationCount
        XCTAssertEqual(inspectionCount, 1)
        let analysisCount = await runner.invocationCount
        XCTAssertEqual(analysisCount, 0)

        await inspection.release()
        await runner.waitUntilStarted()
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testTransferredLeaseExpirationBeforeCoordinatorAttachmentRequiresManualRetry() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let inspection = RecordedInspectionCountProbe()
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in inspection.inspect() },
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let base = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let transferred = CameraUploadPreparation(
            draftPaths: base.draftPaths,
            finalizationHandle: base.finalizationHandle,
            finalizationLease: RecordingFinalizationBackgroundLease(
                handle: base.finalizationHandle,
                backgroundTasks: backgroundTasks.dependencies
            ),
            reservation: base.reservation,
            terminalEvent: base.terminalEvent,
            stopBoundary: base.stopBoundary,
            provisionalDuration: base.provisionalDuration
        )
        backgroundTasks.expire()

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(transferred)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 1)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)
        XCTAssertFalse(finalization.handle.isCompleted)

        fixture.coordinator.retrySession(sessionID)
        for _ in 0..<500 where backgroundTasks.beginCount < 2 { await Task.yield() }

        XCTAssertEqual(backgroundTasks.beginCount, 2)
        XCTAssertEqual(backgroundTasks.endCount, 1)
        await finalization.succeed()
        await runner.waitUntilStarted()
        XCTAssertEqual(backgroundTasks.endCount, 2)
        XCTAssertEqual(inspection.invocationCount, 1)
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testTransferredLeaseSettlesBeforeCoordinatorAttachmentWithoutSecondLease() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let inspection = RecordedInspectionCountProbe()
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in inspection.inspect() },
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let base = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let lease = RecordingFinalizationBackgroundLease(
            handle: base.finalizationHandle,
            backgroundTasks: backgroundTasks.dependencies
        )
        let transferred = CameraUploadPreparation(
            draftPaths: base.draftPaths,
            finalizationHandle: base.finalizationHandle,
            finalizationLease: lease,
            reservation: base.reservation,
            terminalEvent: base.terminalEvent,
            stopBoundary: base.stopBoundary,
            provisionalDuration: base.provisionalDuration
        )

        await finalization.succeed()
        for _ in 0..<500 where backgroundTasks.endCount == 0 { await Task.yield() }
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(transferred)
        await runner.waitUntilStarted()

        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 1)
        XCTAssertEqual(inspection.invocationCount, 1)
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testRecordedPreparationCreatesImmediateZeroPercentUploadBeforeWriterCompletes() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(8))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(7.5)
        )

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await fixture.coordinator.waitForScheduling()

        let session = try XCTUnwrap(fixture.coordinator.session(id: sessionID))
        let ring = AnalysisProgressRing.renderedProgress(for: session.overallFraction)
        XCTAssertEqual(sessionID, preparation.draftPaths.draft.sessionID)
        XCTAssertEqual(session.originalDuration.cmTime, recordedTime(7.5))
        XCTAssertEqual(session.resolvedSourceAvailability, .localFile)
        XCTAssertEqual(session.resolvedPhase, .preparingVideo)
        XCTAssertEqual(session.stageFraction, 0)
        XCTAssertEqual(session.overallFraction, 0)
        XCTAssertEqual(ring.percent, 0)
        XCTAssertFalse(ring.showsArc)
        XCTAssertTrue(ring.showsDot)
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: session.state,
                phase: session.resolvedPhase,
                failure: session.failureKind
            ),
            "analyzing"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(
                state: session.state,
                phase: session.resolvedPhase
            ),
            [.loading, .inactive, .inactive, .inactive, .inactive]
        )
        XCTAssertFalse(finalization.handle.isCompleted)
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)

        await finalization.fail()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testRootRecordingPresentationDeliversValidatedPartialOnceAfterBack() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3),
            terminalEvent: RecordingTerminalEvent(reason: .runtimeError)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        let flow = HomeAnalysisFlow()
        flow.showAnalysis(sessionID)
        fixture.coordinator.leaveSession(sessionID, destination: .home)
        flow.showHome()

        XCTAssertNil(fixture.coordinator.recordingPresentationSessionID)

        await finalization.succeed()
        await runner.waitUntilStarted()

        XCTAssertEqual(fixture.coordinator.recordingPresentationSessionID, sessionID)
        var presentations: [CameraToast] = []
        await MainTabRecordingPresentationAction.perform(
            coordinator: fixture.coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )
        await MainTabRecordingPresentationAction.perform(
            coordinator: fixture.coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )

        XCTAssertTrue(flow.path.isEmpty)
        XCTAssertEqual(presentations, [.recordingStopped])
        let consumedAgain = await fixture.coordinator.consumeRecordingPresentation(for: sessionID)
        XCTAssertNil(consumedAgain)

        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testRootRecordingPresentationSuppressesPublishedResultAfterIdentityBecomesStale() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3),
            terminalEvent: RecordingTerminalEvent(reason: .writerFailure)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        await runner.waitUntilStarted()
        XCTAssertEqual(fixture.coordinator.recordingPresentationSessionID, sessionID)
        await fixture.userCore.update(user: User(id: "user-b"))
        let flow = HomeAnalysisFlow()
        flow.showHome()
        var presentations: [CameraToast] = []

        await MainTabRecordingPresentationAction.perform(
            coordinator: fixture.coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )

        XCTAssertNil(fixture.coordinator.recordingPresentationSessionID)
        XCTAssertTrue(presentations.isEmpty)
        XCTAssertTrue(flow.path.isEmpty)
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testRootRecordingPresentationForcesHomeAfterBackBeforeUnrecoverableResult() async throws {
        let fixture = try await makeRecordedPreparationFixture(
            inspection: RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                audioTimeRanges: [],
                byteCount: 3,
                modificationDate: Date()
            )
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3),
            terminalEvent: RecordingTerminalEvent(reason: .writerFailure)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        let flow = HomeAnalysisFlow()
        flow.showAnalysis(sessionID)
        fixture.coordinator.leaveSession(sessionID, destination: .home)
        flow.showHome()

        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
        var presentations: [CameraToast] = []

        await MainTabRecordingPresentationAction.perform(
            coordinator: fixture.coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )

        XCTAssertTrue(flow.path.isEmpty)
        XCTAssertEqual(presentations, [.recordingFailed])
        XCTAssertNil(fixture.coordinator.session(id: sessionID))
    }

    func testRootRecordingPresentationEmitsNothingForRecoverablePreparationFailureAfterBack() async throws {
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in throw RecordedSourceInspectionFailure.temporarilyUnavailable }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3),
            terminalEvent: RecordingTerminalEvent(reason: .runtimeError)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        let flow = HomeAnalysisFlow()
        flow.showAnalysis(sessionID)
        fixture.coordinator.leaveSession(sessionID, destination: .home)
        flow.showHome()

        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
        var presentations: [CameraToast] = []

        await MainTabRecordingPresentationAction.perform(
            coordinator: fixture.coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )

        XCTAssertTrue(presentations.isEmpty)
        XCTAssertTrue(flow.path.isEmpty)
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.failureKind, .preparing)
    }

    func testBackBeforeRecordedProvisionalKeepsFutureSessionHiddenAndReleasesFailedPriority() async throws {
        let runner = ControlledPriorityAnalysisRunner()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in throw RecordedSourceInspectionFailure.temporarilyUnavailable },
            runner: { source, _, _, callbacks in
                try await runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        let prior = makeSession(owner: "user-a")
        let priorSource = fixture.root.appendingPathComponent("prior.mov")
        try FileManager.default.createDirectory(at: fixture.root, withIntermediateDirectories: true)
        try Data([7, 8, 9]).write(to: priorSource)
        _ = try await fixture.store.create(prior, sourceURL: priorSource)
        await fixture.coordinator.reload()
        fixture.coordinator.enterSession(prior.id)
        await runner.waitForInvocationCount(1)

        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = preparation.draftPaths.draft.sessionID
        let flow = HomeAnalysisFlow()
        flow.showAnalysis(sessionID)
        fixture.coordinator.enterSession(sessionID)

        fixture.coordinator.leaveSession(sessionID, destination: .home)
        flow.showHome()

        XCTAssertTrue(flow.path.isEmpty)
        let preparedID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        XCTAssertEqual(preparedID, sessionID)
        XCTAssertNotNil(fixture.coordinator.session(id: sessionID))
        await runner.resolve(prior.id, with: .failure)
        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
        let invocationDeadline = ContinuousClock.now.advanced(by: .seconds(2))
        while await runner.invocationIDs.count < 2,
              ContinuousClock.now < invocationDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }

        let invocations = await runner.invocationIDs
        XCTAssertEqual(invocations, [prior.id, prior.id])
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.failureKind, .preparing)
        XCTAssertNil(fixture.coordinator.completedSessionID)
        XCTAssertTrue(flow.path.isEmpty)

        await fixture.coordinator.pauseForLogout()
        await runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)
    }

    func testRecordedPreparationMovesSourceCorrectsManifestAndStartsThumbnailAsynchronously() async throws {
        let runner = AnalysisStartProbe()
        let thumbnailData = try XCTUnwrap(
            UIGraphicsImageRenderer(size: CGSize(width: 68, height: 50)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 68, height: 50))
            }.jpegData(compressionQuality: 0.9)
        )
        let thumbnail = RecordedThumbnailGenerationProbe(data: thumbnailData)
        let thumbnailCache = AnalysisSessionThumbnailCache()
        let modificationDate = Date(timeIntervalSince1970: 5_000)
        let fixture = try await makeRecordedPreparationFixture(
            inspection: RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(6))],
                audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(5))],
                byteCount: 4,
                modificationDate: modificationDate
            ),
            thumbnailImageCache: thumbnailCache,
            thumbnailGeneration: { source, destination, requestedTime in
                try await thumbnail.generate(
                    sourceURL: source,
                    destinationURL: destination,
                    requestedTime: requestedTime
                )
            },
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(4))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3.5),
            bytes: Data([1, 2, 3, 4])
        )
        let inputFileNumber = try XCTUnwrap(
            FileManager.default.attributesOfItem(
                atPath: preparation.draftPaths.output.path
            )[.systemFileNumber] as? NSNumber
        )

        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.succeed()
        await thumbnail.waitUntilStarted()
        await runner.waitUntilStarted()
        XCTAssertEqual(fixture.coordinator.thumbnailRevision(for: sessionID), 0)

        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        let persisted = try await fixture.store.load(id: sessionID, ownerUserID: "user-a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: preparation.draftPaths.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertEqual(
            try FileManager.default.attributesOfItem(atPath: paths.source.path)[.systemFileNumber]
                as? NSNumber,
            inputFileNumber
        )
        XCTAssertEqual(persisted.sourceByteCount, 4)
        XCTAssertEqual(persisted.sourceModificationDate, modificationDate)
        XCTAssertEqual(persisted.originalDuration.cmTime, recordedTime(4))
        XCTAssertEqual(persisted.resolvedPhase, .detectingBallHits)
        XCTAssertEqual(persisted.overallFraction, 0.20)
        let requestedTimes = await thumbnail.requestedTimes
        XCTAssertEqual(requestedTimes, [recordedTime(1)])
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )
        let thumbnailURL = paths.thumbnails.appendingPathComponent("session.png")
        let thumbnailKey = AnalysisSessionThumbnailKey(url: thumbnailURL, revision: 1)
        let revisionChanged = expectation(description: "recorded thumbnail revision published")
        withObservationTracking {
            _ = fixture.coordinator.thumbnailRevision(for: sessionID)
        } onChange: {
            XCTAssertNotNil(thumbnailCache.image(for: thumbnailKey))
            revisionChanged.fulfill()
        }

        await thumbnail.release()
        await fixture.coordinator.waitForThumbnailPersistence(sessionID: sessionID)
        await fulfillment(of: [revisionChanged], timeout: 1)
        XCTAssertEqual(fixture.coordinator.thumbnailRevision(for: sessionID), 1)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )
        XCTAssertNotNil(
            thumbnailCache.image(for: thumbnailKey)
        )
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testSessionThumbnailLoaderDownsamplesJPEGStoredWithPNGExtension() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let thumbnailURL = root.appendingPathComponent("session.png")
        let thumbnail = UIGraphicsImageRenderer(size: CGSize(width: 1_024, height: 768)).image {
            context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1_024, height: 768))
        }
        try XCTUnwrap(thumbnail.jpegData(compressionQuality: 0.9)).write(
            to: thumbnailURL,
            options: .atomic
        )

        let loaded = await AnalysisSessionThumbnailLoader(maximumPixelDimension: 64)
            .prepare(thumbnailURL)
        let prepared = try XCTUnwrap(loaded)
        let image = try XCTUnwrap(prepared.image.cgImage)

        XCTAssertLessThanOrEqual(max(image.width, image.height), 64)
    }

    func testCancelledStaleThumbnailLoadCannotReplaceNewRevision() {
        let url = URL(fileURLWithPath: "/tmp/session.png")
        let staleKey = AnalysisSessionThumbnailKey(url: url, revision: 0)
        let currentKey = AnalysisSessionThumbnailKey(url: url, revision: 1)
        let staleImage = UIImage()
        let currentImage = UIImage()
        var state = AnalysisSessionThumbnailLoadState()

        XCTAssertTrue(state.begin(currentKey, isCancelled: false))
        state.finish(currentImage, for: currentKey, isCancelled: false)
        XCTAssertFalse(state.begin(staleKey, isCancelled: true))
        state.finish(staleImage, for: staleKey, isCancelled: false)

        XCTAssertTrue(state.activeKey == currentKey)
        XCTAssertTrue(state.image(for: currentKey) === currentImage)
    }

    func testSessionThumbnailViewLoadsPersistedImageAndReloadsForRevision() async throws {
        let size = CGSize(width: 68, height: 50)
        let image: (UIColor) -> UIImage = { color in
            UIGraphicsImageRenderer(size: size).image { context in
                color.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
        let probe = SessionThumbnailViewLoaderProbe(images: [
            image(.red),
            image(.blue)
        ])
        let load: AnalysisSessionThumbnailLoader.Load = { url in
            probe.load(url)
        }
        let loader = AnalysisSessionThumbnailLoader(load: load)
        let cache = AnalysisSessionThumbnailCache(loader: loader)
        let thumbnailURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("session.png")
        let content: (URL?, UInt64) -> AnyView = { url, revision in
            AnyView(
                AnalysisSessionThumbnailImage(
                    thumbnailURL: url,
                    thumbnailRevision: revision,
                    cache: cache
                )
                .frame(width: size.width, height: size.height)
            )
        }

        let placeholder = UIHostingController(rootView: content(nil, 0))
        placeholder.view.frame = CGRect(origin: .zero, size: size)
        placeholder.view.layoutIfNeeded()
        let placeholderData = try thumbnailSnapshot(of: placeholder.view, size: size)

        let controller = UIHostingController(rootView: content(thumbnailURL, 0))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        controller.view.frame = window.bounds
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()

        let loadedFirstRevision = await probe.waitForInvocationCount(1)
        XCTAssertTrue(loadedFirstRevision)
        let firstImageData = try await waitForThumbnailSnapshot(
            of: controller.view,
            size: size,
            differentFrom: placeholderData
        )

        controller.rootView = content(thumbnailURL, 1)
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        let loadedSecondRevision = await probe.waitForInvocationCount(2)
        XCTAssertTrue(loadedSecondRevision)
        let refreshedImageData = try await waitForThumbnailSnapshot(
            of: controller.view,
            size: size,
            differentFrom: firstImageData
        )

        XCTAssertNotEqual(refreshedImageData, placeholderData)
        XCTAssertEqual(probe.invocationCount, 2)
        XCTAssertFalse(probe.loadedOnMainThread)
    }

    func testRecordedJournalRemainsUntilDurableAnalysisCompletion() async throws {
        let runner = ControlledPriorityAnalysisRunner()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, callbacks in
                try await runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        await runner.waitForInvocationCount(1)

        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .active)

        await runner.resolve(sessionID, with: .completed(makeEmptyResult()))
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .completed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testRecordedFormalizationFailureUsesExistingRetryStateAndPreventsDuplicateRetry() async throws {
        let move = RetryingRecordedMoveProbe()
        let fixture = try await makeRecordedPreparationFixture(
            recordedSourceMove: { fileManager, input, source in
                try move.move(fileManager: fileManager, input: input, source: source)
            }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(4))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(4)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.succeed()
        await move.waitForInvocationCount(1)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let failed = try XCTUnwrap(fixture.coordinator.session(id: sessionID))
        XCTAssertEqual(failed.state, .failed)
        XCTAssertEqual(failed.failureKind, .preparing)
        XCTAssertEqual(failed.resolvedSourceAvailability, .localFile)
        XCTAssertNil(fixture.coordinator.recordingFailureSessionID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))

        fixture.coordinator.retrySession(sessionID)
        fixture.coordinator.retrySession(sessionID)
        await move.waitForInvocationCount(2)

        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .active)
        XCTAssertEqual(move.invocationCount, 2)

        move.releaseSecondFailure()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)
        XCTAssertEqual(move.invocationCount, 2)
    }

    func testTerminalWriterFailureRetryUsesDiskAndFormalizesValidHotDraft() async throws {
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.fail()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        fixture.coordinator.retrySession(sessionID)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let invocationCount = await runner.invocationCount
        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        XCTAssertEqual(invocationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testTerminalWriterFailureDiskRetryConfirmedCorruptionIsDestructive() async throws {
        let fixture = try await makeRecordedPreparationFixture(
            inspection: RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                audioTimeRanges: [],
                byteCount: 3,
                modificationDate: Date()
            )
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.fail()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        fixture.coordinator.retrySession(sessionID)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertNil(fixture.coordinator.session(id: sessionID))
        XCTAssertEqual(fixture.coordinator.recordingFailureSessionID, sessionID)
        XCTAssertFalse(FileManager.default.fileExists(atPath: preparation.draftPaths.directory.path))
    }

    func testTransientRecordedInspectionRetryRetainsDraftWithoutRecordingFailed() async throws {
        let inspection = RecordedInspectionFailureProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in try inspection.inspect() }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        for expectedCount in 1...2 {
            if expectedCount > 1 {
                fixture.coordinator.retrySession(sessionID)
                await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
            }
            XCTAssertEqual(inspection.invocationCount, expectedCount)
            XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .failed)
            XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.failureKind, .preparing)
            XCTAssertNil(fixture.coordinator.recordingFailureSessionID)
            XCTAssertNil(fixture.coordinator.recordingPresentationSessionID)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path)
            )
        }
    }

    func testUnrecoverableRecordedCorruptionDeletesSessionAndResumesPriorAnalysis() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let prior = makeSession(owner: "user-a")
        let priorInput = root.appendingPathComponent("prior.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([7, 8, 9]).write(to: priorInput)
        _ = try await store.create(prior, sourceURL: priorInput)
        let runner = ControlledPriorityAnalysisRunner()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(2))],
                        audioTimeRanges: [],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            ),
            analysisRunner: { source, _, _, callbacks in
                try await runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        await coordinator.reload()
        coordinator.enterSession(prior.id)
        await runner.waitForInvocationCount(1)
        let reservationValue = await coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        await runner.resolve(prior.id, with: .failure)
        await coordinator.waitForAnalysisWorker(sessionID: prior.id)
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(2))
        let preparation = CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(20),
            provisionalDuration: recordedTime(2)
        )

        _ = try await coordinator.beginRecordedSourcePreparation(preparation)
        await finalization.succeed()
        for _ in 0..<500 where coordinator.recordingFailureSessionID == nil {
            await Task.yield()
        }
        await runner.waitForInvocationCount(2)

        XCTAssertEqual(coordinator.recordingFailureSessionID, draft.draft.sessionID)
        XCTAssertNil(coordinator.session(id: draft.draft.sessionID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        let invocationIDs = await runner.invocationIDs
        XCTAssertEqual(invocationIDs, [prior.id, prior.id])

        await coordinator.pauseForLogout()
        await runner.resolve(prior.id, with: .failure)
        await coordinator.waitForAnalysisWorker(sessionID: prior.id)
    }

    func testRecordedPreparationContinuesAfterBackButWaitsForForegroundBeforeAnalysis() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        fixture.coordinator.leaveSession(sessionID, destination: .home)
        fixture.coordinator.pauseForBackground()
        await finalization.succeed()
        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: paths.source.path) {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertNotNil(fixture.coordinator.session(id: sessionID))
        let backgroundInvocationCount = await runner.invocationCount
        XCTAssertEqual(backgroundInvocationCount, 0)

        fixture.coordinator.resumeAfterBackground()
        await runner.waitUntilStarted()
        let foregroundInvocationCount = await runner.invocationCount
        XCTAssertEqual(foregroundInvocationCount, 1)

        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testBackgroundFormalizationReconstructionRequiresManualRetry() async throws {
        let registry = RecordingFinalizationRegistry()
        let fixture = try await makeRecordedPreparationFixture(
            finalizationRegistry: registry
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        fixture.coordinator.pauseForBackground()
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        for _ in 0..<200 where !FileManager.default.fileExists(atPath: paths.source.path) {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let runner = AnalysisStartProbe()
        let replacement = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            ),
            recordingFinalizationRegistry: registry,
            analysisRunner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        await replacement.reload()

        let reloaded = try XCTUnwrap(replacement.session(id: sessionID))
        XCTAssertEqual(reloaded.state, .failed)
        XCTAssertEqual(reloaded.failureKind, .preparing)
        replacement.enterSession(sessionID)
        await replacement.waitForScheduling()
        try await Task.sleep(for: .milliseconds(50))
        let automaticInvocationCount = await runner.invocationCount
        XCTAssertEqual(automaticInvocationCount, 0)
        if automaticInvocationCount > 0 {
            await runner.release()
            await replacement.waitForAnalysisWorker(sessionID: sessionID)
            return
        }

        replacement.retrySession(sessionID)
        await runner.waitUntilStarted()
        let retriedInvocationCount = await runner.invocationCount
        XCTAssertEqual(retriedInvocationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        await runner.release()
        await replacement.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testBackgroundDuringRecordedAnalysisAuthorizationReconstructsAsManualRetry() async throws {
        let gate = RecordedPromotionGate()
        let originalRunner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            recordedAnalysisStartPreparation: { await gate.wait() },
            runner: { source, _, _, _ in try await originalRunner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        await gate.waitUntilBlocked()
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        fixture.coordinator.pauseForBackground()
        await gate.release()
        try await Task.sleep(for: .milliseconds(50))

        let backgroundInvocationCount = await originalRunner.invocationCount
        XCTAssertEqual(backgroundInvocationCount, 0)
        await fixture.coordinator.pauseForLogout()
        if backgroundInvocationCount > 0 { await originalRunner.release() }
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let retryRunner = AnalysisStartProbe()
        let replacement = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            ),
            analysisRunner: { source, _, _, _ in try await retryRunner.run(sourceURL: source) }
        )
        await replacement.reload()

        let reloaded = try XCTUnwrap(replacement.session(id: sessionID))
        XCTAssertEqual(reloaded.state, .failed)
        XCTAssertEqual(reloaded.failureKind, .preparing)
        replacement.enterSession(sessionID)
        await replacement.waitForScheduling()
        try await Task.sleep(for: .milliseconds(50))
        let openInvocationCount = await retryRunner.invocationCount
        XCTAssertEqual(openInvocationCount, 0)

        replacement.retrySession(sessionID)
        await retryRunner.waitUntilStarted()
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        await retryRunner.release()
        await replacement.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testRecordedAnalysisStartIdentityRaceDoesNotInvokeRunner() async throws {
        let gate = RecordedPromotionGate()
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            recordedAnalysisStartPreparation: { await gate.wait() },
            runner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        await gate.waitUntilBlocked()
        await fixture.userCore.update(user: User(id: "user-b"))
        await gate.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testCompletedRecordedJournalRemovalFailureDefersCleanupToReload() async throws {
        let fileManager = CoordinatorRecordingJournalRemovalFailingFileManager()
        let runner = ControlledPriorityAnalysisRunner()
        let fixture = try await makeRecordedPreparationFixture(
            fileManager: fileManager,
            runner: { source, _, _, callbacks in
                try await runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await finalization.succeed()
        await runner.waitForInvocationCount(1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        await runner.resolve(sessionID, with: .completed(makeEmptyResult()))
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .completed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))

        await fixture.coordinator.reload()
        XCTAssertEqual(fixture.coordinator.session(id: sessionID)?.state, .completed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testReloadPreservesCompletedRecordedSessionWhileCleaningCommittedJournal() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = CoordinatorRecordingJournalRemovalFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let session = AnalysisSession.provisionalRecorded(
            from: draft.draft,
            duration: recordedTime(3)
        )
        _ = try await store.createProvisional(session)
        try? await store.finalizeRecordedSourceByMoving(
            draft.output,
            for: session,
            expectedOwnerUserID: identity.userID
        )
        var completed = session.correctedSourceMetadata(
            byteCount: 3,
            modificationDate: Date(),
            duration: recordedTime(3)
        )
        completed.state = .completed
        completed.phase = .finalizingResults
        completed.stageName = TennisVideoAnalysisStage.finalizingResults.title
        completed.stageFraction = 1
        completed.overallFraction = 1
        try await store.save(completed, expectedOwnerUserID: identity.userID)
        let userCore = UserCore()
        await userCore.update(user: User(id: identity.userID))
        let runner = NonblockingAnalysisProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            fileManager: fileManager,
            analysisRunner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )

        await coordinator.reload()

        XCTAssertEqual(coordinator.session(id: session.id)?.state, .completed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.manifest.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testInterruptedRecordedDraftReloadRequiresManualRetryWithoutAutoAnalysis() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let draft = try await store.createRecordingDraft(
            startedAt: Date(timeIntervalSince1970: 2_000),
            identity: identity
        )
        try Data([1, 2, 3]).write(to: draft.output)
        var interrupted = AnalysisSession.provisionalRecorded(
            from: draft.draft,
            duration: recordedTime(3)
        )
        interrupted.state = .active
        _ = try await store.createProvisional(interrupted)
        let userCore = UserCore()
        await userCore.update(user: User(id: identity.userID))
        let runner = AnalysisStartProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        byteCount: 3,
                        modificationDate: Date(timeIntervalSince1970: 3_000)
                    )
                }
            ),
            analysisRunner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )

        await coordinator.reload()

        let reloaded = try XCTUnwrap(coordinator.session(id: draft.draft.sessionID))
        XCTAssertEqual(reloaded.state, .failed)
        XCTAssertEqual(reloaded.failureKind, .preparing)
        XCTAssertEqual(reloaded.resolvedPhase, .preparingVideo)

        coordinator.enterSession(draft.draft.sessionID)
        await coordinator.waitForScheduling()
        XCTAssertNil(coordinator.analysisTaskToken(sessionID: draft.draft.sessionID))
        let openInvocationCount = await runner.invocationCount
        XCTAssertEqual(openInvocationCount, 0)

        coordinator.retrySession(draft.draft.sessionID)
        await runner.waitUntilStarted()

        let retried = try XCTUnwrap(coordinator.session(id: draft.draft.sessionID))
        XCTAssertEqual(retried.state, .active)
        XCTAssertNil(retried.failureKind)
        XCTAssertEqual(retried.sourceByteCount, 3)
        XCTAssertEqual(retried.originalDuration.cmTime, recordedTime(3))
        let retryInvocationCount = await runner.invocationCount
        XCTAssertEqual(retryInvocationCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        let paths = try await store.paths(id: draft.draft.sessionID, ownerUserID: identity.userID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))

        await runner.release()
        await coordinator.waitForAnalysisWorker(sessionID: draft.draft.sessionID)
    }

    func testReloadRemovesValidRecordingDraftWhoseCanonicalOutputIsMissing() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let currentIdentity = await userCore.currentIdentity()
        let identity = try XCTUnwrap(currentIdentity)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let runner = NonblockingAnalysisProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )

        await coordinator.reload()

        XCTAssertTrue(coordinator.sessions.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testColdRecordedRetryRepeatedMoveFailureRestoresPreparingRetry() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let move = ColdRecordedMoveFailureProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordedSourceMove: { _, _, _ in try move.fail() }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        var interrupted = AnalysisSession.provisionalRecorded(
            from: draft.draft,
            duration: recordedTime(3)
        )
        interrupted.state = .active
        _ = try await store.createProvisional(interrupted)
        let userCore = UserCore()
        await userCore.update(user: User(id: identity.userID))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            )
        )
        await coordinator.reload()
        coordinator.enterSession(draft.draft.sessionID)
        await coordinator.waitForScheduling()
        XCTAssertNil(coordinator.analysisTaskToken(sessionID: draft.draft.sessionID))

        for expectedCount in 1...2 {
            coordinator.retrySession(draft.draft.sessionID)
            await coordinator.waitForAnalysisWorker(sessionID: draft.draft.sessionID)

            XCTAssertEqual(move.invocationCount, expectedCount)
            XCTAssertEqual(coordinator.session(id: draft.draft.sessionID)?.state, .failed)
            XCTAssertEqual(
                coordinator.session(id: draft.draft.sessionID)?.failureKind,
                .preparing
            )
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
    }

    func testColdInvalidRecordedRetryDeletesSessionAndUploadForwardsRecordingFailed() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 1)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let interrupted = AnalysisSession.provisionalRecorded(
            from: draft.draft,
            duration: recordedTime(3)
        )
        _ = try await store.createProvisional(interrupted)
        let userCore = UserCore()
        await userCore.update(user: User(id: identity.userID))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            )
        )
        await coordinator.reload()
        coordinator.enterSession(draft.draft.sessionID)
        await coordinator.waitForScheduling()
        XCTAssertNil(coordinator.analysisTaskToken(sessionID: draft.draft.sessionID))
        let flow = HomeAnalysisFlow()
        flow.showAnalysis(draft.draft.sessionID)
        var presentations: [CameraToast] = []

        coordinator.retrySession(draft.draft.sessionID)
        await coordinator.waitForAnalysisWorker(sessionID: draft.draft.sessionID)
        await MainTabRecordingPresentationAction.perform(
            coordinator: coordinator,
            flow: flow,
            present: { presentations.append($0) }
        )

        XCTAssertNil(coordinator.session(id: draft.draft.sessionID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        XCTAssertEqual(flow.path, [])
        XCTAssertEqual(presentations, [.recordingFailed])
        let consumedAgain = await coordinator.consumeRecordingFailurePresentation(
            for: draft.draft.sessionID
        )
        XCTAssertNil(consumedAgain)
    }

    func testRecordedProvisionalPostCreateIdentityRaceRollsBackCapturedOwnerDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = RecordedProvisionalCreationGateFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordingFinalizationBackgroundTasks: backgroundTasks.dependencies
        )
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let reservationValue = await coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            finalizationLease: RecordingFinalizationBackgroundLease(
                handle: finalization.handle,
                backgroundTasks: backgroundTasks.dependencies
            ),
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(3),
            provisionalDuration: recordedTime(3)
        )
        fileManager.beginGatingProvisionalCreation()

        let begin = Task { try await coordinator.beginRecordedSourcePreparation(preparation) }
        await fileManager.waitUntilProvisionalManifestCreated()
        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 0)
        await userCore.update(user: User(id: "user-b"))
        fileManager.releaseProvisionalCreation()

        do {
            _ = try await begin.value
            XCTFail("The post-create identity guard should reject the stale owner")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        backgroundTasks.expire()
        XCTAssertEqual(backgroundTasks.endCount, 1)
    }

    func testRecordedProvisionalCreationFailureReleasesReservationAndRetainsRecoverableDraft() async throws {
        let fileManager = RecordedProvisionalFailureFileManager()
        let priorSession = makeSession(owner: "user-a")
        let fixture = try await makePriorityFixture(
            sessions: [priorSession],
            fileManager: fileManager
        )
        let registry = RecordingFinalizationRegistry()
        let coordinator = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            recordingFinalizationRegistry: registry,
            fileManager: fileManager,
            scheduler: fixture.scheduler,
            analysisRunner: { source, _, _, callbacks in
                try await fixture.runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        await coordinator.reload()
        coordinator.enterSession(priorSession.id)
        await fixture.runner.waitForInvocationCount(1)

        let currentIdentity = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(currentIdentity)
        let draft = try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let reservationValue = await coordinator.beginCameraReservation(expectedIdentity: identity)
        let reservation = try XCTUnwrap(reservationValue)
        await fixture.runner.resolve(priorSession.id, with: .failure)
        await coordinator.waitForAnalysisWorker(sessionID: priorSession.id)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(3),
            provisionalDuration: recordedTime(3)
        )
        fileManager.failNextProvisionalCreation()

        do {
            _ = try await coordinator.beginRecordedSourcePreparation(preparation)
            XCTFail("Provisional manifest creation should fail")
        } catch {
            XCTAssertNotEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
        for _ in 0..<500 {
            if await fixture.runner.invocationIDs.count >= 2 { break }
            await Task.yield()
        }

        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [priorSession.id, priorSession.id])
        XCTAssertNil(coordinator.session(id: draft.draft.sessionID))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        let retainedHandle = await registry.handle(
            sessionID: draft.draft.sessionID,
            recordingIdentity: identity,
            requestingIdentity: identity
        )
        XCTAssertNotNil(retainedHandle)

        await finalization.fail()
        await fixture.runner.releaseAll()
    }

    func testRecordedPromotionPostSchedulerIdentityRaceRollsBackAllProvisionalVisibility() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = RecordedPromotionGate()
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedPromotionApplicationPreparation: { await gate.wait() }
        )
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let reservationValue = await coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(3),
            provisionalDuration: recordedTime(3)
        )

        let begin = Task { try await coordinator.beginRecordedSourcePreparation(preparation) }
        await gate.waitUntilBlocked()
        XCTAssertNotNil(coordinator.session(id: draft.draft.sessionID))
        XCTAssertNotNil(coordinator.pathsBySessionID[draft.draft.sessionID])
        await userCore.update(user: User(id: "user-b"))
        await gate.release()

        do {
            _ = try await begin.value
            XCTFail("Stale promotion must reject recorded preparation")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
        XCTAssertNil(coordinator.session(id: draft.draft.sessionID))
        XCTAssertNil(coordinator.pathsBySessionID[draft.draft.sessionID])
        XCTAssertNil(coordinator.analysisTaskToken(sessionID: draft.draft.sessionID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        await finalization.fail()
    }

    func testDuplicateRecordedProvisionalCreationFailureDoesNotDeleteWinningSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = RecordedProvisionalCreationGateFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1, 2, 3]).write(to: draft.output)
        let reservationValue = await coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(3),
            provisionalDuration: recordedTime(3)
        )
        fileManager.beginGatingProvisionalCreation()

        let winning = Task { try await coordinator.beginRecordedSourcePreparation(preparation) }
        await fileManager.waitUntilProvisionalManifestCreated()
        let duplicate = Task { try await coordinator.beginRecordedSourcePreparation(preparation) }
        for _ in 0..<10 { await Task.yield() }
        fileManager.releaseProvisionalCreation()

        let sessionID = try await winning.value
        do {
            _ = try await duplicate.value
            XCTFail("Duplicate provisional creation should fail")
        } catch {
            XCTAssertNotEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
        XCTAssertEqual(coordinator.session(id: sessionID)?.id, sessionID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.directory.path))
        _ = try await store.load(id: sessionID, ownerUserID: identity.userID)

        await finalization.fail()
        await coordinator.waitForAnalysisWorker(sessionID: sessionID)
    }

    func testColdRetryAdoptsCurrentSameAccountGeneration() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let draftIdentity = UserSessionIdentity(userID: "user-a", generation: 1)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: draftIdentity)
        try Data([1, 2, 3]).write(to: draft.output)
        _ = try await store.createProvisional(
            AnalysisSession.provisionalRecorded(from: draft.draft, duration: recordedTime(3))
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: draftIdentity.userID))
        await userCore.clearSession()
        await userCore.update(user: User(id: draftIdentity.userID))
        let currentIdentityValue = await userCore.currentIdentity()
        let currentIdentity = try XCTUnwrap(currentIdentityValue)
        XCTAssertNotEqual(currentIdentity.generation, draftIdentity.generation)
        let runner = NonblockingAnalysisProbe()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { _ in
                    RecordedSourceInspection(
                        videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                        byteCount: 3,
                        modificationDate: Date()
                    )
                }
            ),
            analysisRunner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        await coordinator.reload()
        coordinator.enterSession(draft.draft.sessionID)
        await coordinator.waitForScheduling()

        coordinator.retrySession(draft.draft.sessionID)
        await coordinator.waitForAnalysisWorker(sessionID: draft.draft.sessionID)

        let invocationCount = await runner.invocationCount
        let paths = try await store.paths(
            id: draft.draft.sessionID,
            ownerUserID: draftIdentity.userID
        )
        XCTAssertEqual(invocationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
    }

    func testLogoutReloginClearsHotPayloadAndRetriesJournalWithCurrentIdentity() async throws {
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)

        await fixture.coordinator.pauseForLogout()
        await finalization.succeed()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)
        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: "user-a"))
        await fixture.coordinator.reload()

        let reloaded = try XCTUnwrap(fixture.coordinator.session(id: sessionID))
        XCTAssertEqual(reloaded.state, .failed)
        XCTAssertEqual(reloaded.failureKind, .preparing)
        fixture.coordinator.enterSession(sessionID)
        await fixture.coordinator.waitForScheduling()
        let beforeRetryCount = await runner.invocationCount
        XCTAssertEqual(beforeRetryCount, 0)

        fixture.coordinator.retrySession(sessionID)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let invocationCount = await runner.invocationCount
        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        XCTAssertEqual(invocationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testTwoReloginsAndCancelledAdoptedRetryJoinOriginalFinalizationOwner() async throws {
        let registry = RecordingFinalizationRegistry()
        let move = RecordedMoveObservationProbe()
        let inspection = RecordedSourceInspectionProbe(
            result: .success(
                RecordedSourceInspection(
                    videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                    audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
                    byteCount: 3,
                    modificationDate: Date()
                )
            )
        )
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { url in try inspection.inspect(url) },
            finalizationRegistry: registry,
            recordedSourceMove: { fileManager, input, source in
                try move.move(fileManager: fileManager, input: input, source: source)
            }
        )
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let sessionID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        let originalGeneration = preparation.draftPaths.draft.userSessionGeneration

        await fixture.coordinator.pauseForLogout()
        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: "user-a"))
        let firstIdentityValue = await fixture.userCore.currentIdentity()
        let firstIdentity = try XCTUnwrap(firstIdentityValue)
        _ = try await fixture.store.load(id: sessionID, ownerUserID: "user-a")
        let firstReplacement = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { url in try inspection.inspect(url) }
            ),
            recordingFinalizationRegistry: registry,
            analysisRunner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        await firstReplacement.reload()
        let reloaded = try XCTUnwrap(firstReplacement.session(id: sessionID))
        XCTAssertEqual(reloaded.state, .failed)
        XCTAssertEqual(reloaded.failureKind, .preparing)
        firstReplacement.enterSession(sessionID)
        await firstReplacement.waitForScheduling()
        firstReplacement.retrySession(sessionID)

        for _ in 0..<200 {
            let persistedDraft = try? JSONDecoder().decode(
                RecordingDraft.self,
                from: Data(contentsOf: preparation.draftPaths.manifest)
            )
            if persistedDraft?.userSessionGeneration == firstIdentity.generation
                || inspection.invocationCount > 0 {
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertEqual(move.invocationCount, 0)
        let firstAdopted = try JSONDecoder().decode(
            RecordingDraft.self,
            from: Data(contentsOf: preparation.draftPaths.manifest)
        )
        XCTAssertEqual(firstAdopted.userSessionGeneration, firstIdentity.generation)
        XCTAssertEqual(firstAdopted.finalizationOwnerGeneration, originalGeneration)

        await firstReplacement.pauseForLogout()
        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: "user-a"))
        let secondIdentityValue = await fixture.userCore.currentIdentity()
        let secondIdentity = try XCTUnwrap(secondIdentityValue)
        let secondReplacement = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: { url in try inspection.inspect(url) }
            ),
            recordingFinalizationRegistry: registry,
            analysisRunner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        await secondReplacement.reload()
        secondReplacement.enterSession(sessionID)
        await secondReplacement.waitForScheduling()
        secondReplacement.retrySession(sessionID)

        for _ in 0..<200 {
            let persistedDraft = try? JSONDecoder().decode(
                RecordingDraft.self,
                from: Data(contentsOf: preparation.draftPaths.manifest)
            )
            if persistedDraft?.userSessionGeneration == secondIdentity.generation
                || inspection.invocationCount > 0 {
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }

        let secondAdopted = try JSONDecoder().decode(
            RecordingDraft.self,
            from: Data(contentsOf: preparation.draftPaths.manifest)
        )
        XCTAssertEqual(secondAdopted.userSessionGeneration, secondIdentity.generation)
        XCTAssertEqual(secondAdopted.finalizationOwnerGeneration, originalGeneration)
        XCTAssertEqual(inspection.invocationCount, 0)
        XCTAssertEqual(move.invocationCount, 0)
        let pendingInvocationCount = await runner.invocationCount
        XCTAssertEqual(pendingInvocationCount, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
        XCTAssertNotNil(secondReplacement.session(id: sessionID))

        await finalization.succeed()
        await secondReplacement.waitForAnalysisWorker(sessionID: sessionID)
        await firstReplacement.waitForAnalysisWorker(sessionID: sessionID)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionID)

        let paths = try await fixture.store.paths(id: sessionID, ownerUserID: "user-a")
        let completedInvocationCount = await runner.invocationCount
        XCTAssertEqual(inspection.invocationCount, 1)
        XCTAssertEqual(move.invocationCount, 1)
        XCTAssertEqual(completedInvocationCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: preparation.draftPaths.manifest.path))
    }

    func testPendingWriterLogoutReleasesWorkerSlotBeforeFinalizationSettles() async throws {
        let backgroundTasks = RecordingFinalizationBackgroundTaskProbe()
        let inspection = RecordedInspectionCountProbe()
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeRecordedPreparationFixture(
            sourceInspection: { _ in inspection.inspect() },
            finalizationBackgroundTasks: backgroundTasks.dependencies,
            runner: { source, _, _, _ in await runner.run(sourceURL: source) }
        )
        let unrelated = makeSession(owner: "user-a")
        let unrelatedSource = fixture.root.appendingPathComponent("unrelated.mov")
        try FileManager.default.createDirectory(
            at: fixture.root,
            withIntermediateDirectories: true
        )
        try Data([7, 8, 9]).write(to: unrelatedSource)
        _ = try await fixture.store.create(unrelated, sourceURL: unrelatedSource)
        await fixture.coordinator.reload()
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let basePreparation = try await makeRecordedPreparation(
            fixture: fixture,
            finalization: finalization,
            provisionalDuration: recordedTime(3)
        )
        let preparation = CameraUploadPreparation(
            draftPaths: basePreparation.draftPaths,
            finalizationHandle: basePreparation.finalizationHandle,
            finalizationLease: RecordingFinalizationBackgroundLease(
                handle: basePreparation.finalizationHandle,
                backgroundTasks: backgroundTasks.dependencies
            ),
            reservation: basePreparation.reservation,
            terminalEvent: basePreparation.terminalEvent,
            stopBoundary: basePreparation.stopBoundary,
            provisionalDuration: basePreparation.provisionalDuration
        )
        let recordedID = try await fixture.coordinator.beginRecordedSourcePreparation(preparation)
        await backgroundTasks.waitUntilStarted()

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.reload()
        fixture.coordinator.enterSession(unrelated.id)
        await fixture.coordinator.waitForScheduling()
        for _ in 0..<200 {
            if await runner.invocationCount > 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }

        let invocationCountBeforeSettlement = await runner.invocationCount
        XCTAssertEqual(invocationCountBeforeSettlement, 1)
        XCTAssertFalse(finalization.handle.isCompleted)
        XCTAssertEqual(backgroundTasks.beginCount, 1)
        XCTAssertEqual(backgroundTasks.endCount, 0)
        XCTAssertEqual(inspection.invocationCount, 0)

        await finalization.succeed()
        for _ in 0..<100 { await Task.yield() }
        XCTAssertEqual(backgroundTasks.endCount, 1)
        XCTAssertEqual(inspection.invocationCount, 0)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: recordedID)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: unrelated.id)
    }

    func testCameraReservationCheckpointsThenCancellationResumesWithoutOverlap() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]
        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)

        let reservationValue = await fixture.coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)

        let paused = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        let reservedInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(paused.state, .paused)
        XCTAssertEqual(reservedInvocations, [session.id])

        fixture.coordinator.cancelCameraReservation(reservation)
        await fixture.runner.waitForInvocationCount(2)

        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
    }

    func testCameraPromotionRunsRecordedSessionThenRestoresPriorSession() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let prior = fixture.sessions[0]
        let recorded = fixture.sessions[1]
        fixture.coordinator.enterSession(prior.id)
        await fixture.runner.waitForInvocationCount(1)
        let reservationValue = await fixture.coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)

        await fixture.coordinator.promoteCameraReservation(reservation, to: recorded.id)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(recorded.id, with: .completed(makeEmptyResult()))
        await fixture.runner.waitForInvocationCount(3)

        let invocations = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocations, [prior.id, recorded.id, prior.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)
    }

    func testRejectedCameraPromotionReleasesReservationAndResumesPriorWithoutOverlap() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let prior = fixture.sessions[0]
        fixture.coordinator.enterSession(prior.id)
        await fixture.runner.waitForInvocationCount(1)
        let priorToken = try XCTUnwrap(
            fixture.coordinator.analysisTaskToken(sessionID: prior.id)
        )
        let reservationValue = await fixture.coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)

        await fixture.coordinator.promoteCameraReservation(reservation, to: UUID())
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)

        let resumedToken = try XCTUnwrap(
            fixture.coordinator.analysisTaskToken(sessionID: prior.id)
        )
        XCTAssertNotEqual(resumedToken, priorToken)
        await fixture.runner.waitForInvocationCount(2)
        let invocations = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocations, [prior.id, prior.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)

        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)
    }

    func testAccountSwitchBeginInvalidatesPriorCameraReservationGeneration() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let firstValue = await fixture.coordinator.beginCameraReservation()
        let first = try XCTUnwrap(firstValue)

        await fixture.userCore.update(user: User(id: "user-b"))
        let secondValue = await fixture.coordinator.beginCameraReservation()
        let second = try XCTUnwrap(secondValue)

        fixture.coordinator.cancelCameraReservation(first)
        await fixture.coordinator.promoteCameraReservation(first, to: fixture.sessions[0].id)
        await fixture.coordinator.waitForScheduling()
        let activeLease = await fixture.scheduler.activeLease
        let invocations = await fixture.runner.invocationIDs

        XCTAssertNotEqual(second.token, first.token)
        XCTAssertNotEqual(second.identity, first.identity)
        XCTAssertNil(activeLease)
        XCTAssertEqual(invocations, [])
        fixture.coordinator.cancelCameraReservation(second)
        await fixture.coordinator.waitForScheduling()
    }

    func testDuplicateBeginCancelAndStaleCameraCallbacksDoNotAffectNewReservation() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]
        let firstValue = await fixture.coordinator.beginCameraReservation()
        let first = try XCTUnwrap(firstValue)
        let duplicateValue = await fixture.coordinator.beginCameraReservation()
        let duplicate = try XCTUnwrap(duplicateValue)

        fixture.coordinator.cancelCameraReservation(first)
        fixture.coordinator.cancelCameraReservation(duplicate)
        await fixture.coordinator.waitForScheduling()
        let secondValue = await fixture.coordinator.beginCameraReservation()
        let second = try XCTUnwrap(secondValue)

        fixture.coordinator.cancelCameraReservation(first)
        await fixture.coordinator.promoteCameraReservation(first, to: session.id)
        await fixture.coordinator.waitForScheduling()
        let staleInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(duplicate, first)
        XCTAssertNotEqual(second.token, first.token)
        XCTAssertEqual(staleInvocations, [])

        await fixture.coordinator.promoteCameraReservation(second, to: session.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
    }

    func testSameUserReloginFencesStaleCameraReservationGeneration() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]
        let staleValue = await fixture.coordinator.beginCameraReservation()
        let stale = try XCTUnwrap(staleValue)

        await fixture.coordinator.pauseForLogout()
        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: session.ownerUserID))
        await fixture.coordinator.reload()
        await fixture.coordinator.promoteCameraReservation(stale, to: session.id)
        await fixture.coordinator.waitForScheduling()
        let staleInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(staleInvocations, [])

        let freshValue = await fixture.coordinator.beginCameraReservation()
        let fresh = try XCTUnwrap(freshValue)
        XCTAssertNotEqual(fresh.token, stale.token)
        XCTAssertNotEqual(fresh.identity, stale.identity)
        await fixture.coordinator.promoteCameraReservation(fresh, to: session.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
    }

    func testCameraPromotionBeforeStopWaitsAndFailureRestoresPriorWithoutOverlap() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let prior = fixture.sessions[0]
        let recorded = fixture.sessions[1]
        fixture.coordinator.enterSession(prior.id)
        await fixture.runner.waitForInvocationCount(1)
        let reservationValue = await fixture.coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)

        await fixture.coordinator.promoteCameraReservation(reservation, to: recorded.id)
        await fixture.coordinator.waitForScheduling()
        let beforeStop = await fixture.runner.invocationIDs
        XCTAssertEqual(beforeStop, [prior.id])

        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(recorded.id, with: .failure)
        await fixture.runner.waitForInvocationCount(3)

        let invocations = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocations, [prior.id, recorded.id, prior.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(prior.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: prior.id)
    }

    func testSupersededCameraPreparationCreatesSessionWithoutConsumingNewestReservation() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeRecordedPreparationFixture(
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let identityValue = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let requestA = UUID()
        let reservationAValue = await fixture.coordinator.beginCameraReservation(
            requestID: requestA,
            expectedIdentity: identity
        )
        let reservationA = try XCTUnwrap(reservationAValue)
        let draftA = try await fixture.coordinator.createRecordingDraft(
            startedAt: Date(),
            identity: identity
        )
        try Data([1, 2, 3]).write(to: draftA.output)
        let finalizationA = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let preparationA = CameraUploadPreparation(
            draftPaths: draftA,
            finalizationHandle: finalizationA.handle,
            reservation: reservationA,
            terminalEvent: RecordingTerminalEvent(reason: .userStop),
            stopBoundary: recordedTime(3),
            provisionalDuration: recordedTime(3)
        )
        let reservationBValue = await fixture.coordinator.beginCameraReservation(
            requestID: UUID(),
            expectedIdentity: identity
        )
        let reservationB = try XCTUnwrap(reservationBValue)
        let duplicateAValue = await fixture.coordinator.beginCameraReservation(
            requestID: requestA,
            expectedIdentity: identity
        )
        let duplicateA = try XCTUnwrap(duplicateAValue)

        XCTAssertNotEqual(reservationA.token, reservationB.token)
        guard duplicateA == reservationA else {
            XCTFail("A repeated begin must retain its superseded attempt token")
            fixture.coordinator.cancelCameraReservation(duplicateA)
            fixture.coordinator.cancelCameraReservation(reservationB)
            return
        }
        let sessionA = try await fixture.coordinator.beginRecordedSourcePreparation(preparationA)
        await finalizationA.succeed()
        for _ in 0..<500 where await runner.invocationCount == 0 {
            await Task.yield()
        }

        XCTAssertNotNil(fixture.coordinator.session(id: sessionA))
        let invocationCountBeforeNewestCancellation = await runner.invocationCount
        XCTAssertEqual(invocationCountBeforeNewestCancellation, 0)

        fixture.coordinator.cancelCameraReservation(reservationB)
        await runner.waitUntilStarted()
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: sessionA)
    }

    func testGlobalWorkerDoesNotOverlapDuringPreemption() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()

        let invocationsBeforeStop = await fixture.runner.invocationIDs
        XCTAssertEqual(invocationsBeforeStop, [a.id])
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)

        let invocations = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocations, [a.id, b.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        let pausedA = try await fixture.store.load(id: a.id, ownerUserID: a.ownerUserID)
        XCTAssertEqual(pausedA.state, .paused)
        XCTAssertEqual(pausedA.stageFraction, 0)
        XCTAssertEqual(pausedA.overallFraction, pausedA.resolvedPhase.baseFraction)

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(b.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: b.id)
    }

    func testABCCompletionRestoresBThenAWithOneWorker() async throws {
        let fixture = try await makePriorityFixture(count: 3)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]
        let c = fixture.sessions[2]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        fixture.coordinator.enterSession(c.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(b.id, with: .failure)
        await fixture.runner.waitForInvocationCount(3)

        await fixture.runner.resolve(c.id, with: .completed(makeEmptyResult()))
        await fixture.runner.waitForInvocationCount(4)
        await fixture.runner.resolve(b.id, with: .completed(makeEmptyResult()))
        await fixture.runner.waitForInvocationCount(5)
        await fixture.runner.resolve(a.id, with: .completed(makeEmptyResult()))
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)

        let invocations = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocations, [a.id, b.id, c.id, b.id, a.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
    }

    func testRapidABCPreemptionStartsLatestBeforeRestoringMiddle() async throws {
        let fixture = try await makePriorityFixture(count: 3)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]
        let c = fixture.sessions[2]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        fixture.coordinator.enterSession(c.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)

        let latestInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(latestInvocations, [a.id, c.id])
        await fixture.runner.resolve(c.id, with: .completed(makeEmptyResult()))
        await fixture.runner.waitForInvocationCount(3)
        let restoredInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(restoredInvocations, [a.id, c.id, b.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(b.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: b.id)
    }

    func testSameIDEntryAndActiveHomeReturnAreIdempotent() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]

        fixture.coordinator.enterSession(session.id)
        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)
        let token = fixture.coordinator.analysisTaskToken(sessionID: session.id)
        fixture.coordinator.leaveSession(session.id, destination: .home)
        await fixture.coordinator.waitForScheduling()

        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [session.id])
        XCTAssertEqual(fixture.coordinator.analysisTaskToken(sessionID: session.id), token)

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
    }

    func testVisibleFailureHoldsPriorityUntilHomeThenRestoresPrevious() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(b.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: b.id)

        XCTAssertEqual(fixture.coordinator.session(id: b.id)?.state, .failed)
        let heldInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(heldInvocations, [a.id, b.id])

        fixture.coordinator.leaveSession(b.id, destination: .home)
        await fixture.runner.waitForInvocationCount(3)
        let restoredInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(restoredInvocations, [a.id, b.id, a.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)
    }

    func testOffscreenFailureReleasesPriorityImmediately() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        fixture.coordinator.leaveSession(b.id, destination: .home)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(b.id, with: .failure)
        await fixture.runner.waitForInvocationCount(3)

        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [a.id, b.id, a.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)
    }

    func testFailedSessionWaitsForRetryAndFirstTapWins() async throws {
        var failed = makeSession(owner: "user-a")
        let committedClip = makeClip()
        failed.state = .failed
        failed.phase = .creatingClips
        failed.failureKind = .analysis
        failed.stageFraction = 0.75
        failed.overallFraction = 0.55
        failed.detectedHitCount = 7
        failed.detectedClipCount = 3
        failed.clips = [committedClip]
        failed.errorMessage = "failed"
        let fixture = try await makePriorityFixture(sessions: [failed])
        let paths = try await fixture.store.paths(id: failed.id, ownerUserID: failed.ownerUserID)
        let committedThumbnail = paths.thumbnails.appendingPathComponent(
            committedClip.thumbnailFileName
        )
        let partialThumbnail = paths.thumbnails.appendingPathComponent("clip-partial.png")
        try Data([1]).write(to: committedThumbnail)
        try Data([2]).write(to: partialThumbnail)

        fixture.coordinator.enterSession(failed.id)
        await fixture.coordinator.waitForScheduling()
        let invocationsBeforeRetry = await fixture.runner.invocationIDs
        XCTAssertEqual(invocationsBeforeRetry, [])

        fixture.coordinator.retrySession(failed.id)
        fixture.coordinator.retrySession(failed.id)
        await fixture.runner.waitForInvocationCount(1)

        let retryInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(retryInvocations, [failed.id])
        let retryState = try await fixture.store.load(id: failed.id, ownerUserID: failed.ownerUserID)
        XCTAssertEqual(retryState.state, .active)
        XCTAssertEqual(retryState.phase, .creatingClips)
        XCTAssertEqual(retryState.stageFraction, 0)
        XCTAssertEqual(retryState.overallFraction, 0.40)
        XCTAssertEqual(retryState.detectedHitCount, 7)
        XCTAssertEqual(retryState.detectedClipCount, 1)
        XCTAssertEqual(retryState.clips, [committedClip])
        XCTAssertNil(retryState.failureKind)
        XCTAssertNil(retryState.errorMessage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: committedThumbnail.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: partialThumbnail.path))

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(failed.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: failed.id)
    }

    func testBackgroundCompletionReleasesWithoutNavigation() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        fixture.coordinator.leaveSession(b.id, destination: .home)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(b.id, with: .completed(makeResultWithClip()))
        await fixture.runner.waitForInvocationCount(3)

        XCTAssertNil(fixture.coordinator.completedSessionID)
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [a.id, b.id, a.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)
    }

    func testVisibleNonemptyCompletionReleasesBeforeNavigatingExactSession() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(b.id, with: .completed(makeResultWithClip()))
        await fixture.runner.waitForInvocationCount(3)

        XCTAssertEqual(fixture.coordinator.completedSessionID, b.id)
        XCTAssertEqual(fixture.coordinator.consumeCompletedSessionID(), b.id)
        XCTAssertNil(fixture.coordinator.completedSessionID)
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [a.id, b.id, a.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)
    }

    func testZeroClipCompletionReleasesPreviousAndStaysOnUpload() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let a = fixture.sessions[0]
        let b = fixture.sessions[1]

        fixture.coordinator.enterSession(a.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(b.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(b.id, with: .completed(makeEmptyResult()))
        await fixture.runner.waitForInvocationCount(3)

        XCTAssertEqual(fixture.coordinator.session(id: b.id)?.state, .completed)
        XCTAssertNil(fixture.coordinator.completedSessionID)
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [a.id, b.id, a.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(a.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: a.id)
    }

    func testBackgroundDoesNotCancelAndColdReloadDoesNotResume() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]

        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)
        let token = fixture.coordinator.analysisTaskToken(sessionID: session.id)
        fixture.coordinator.pauseForBackground()
        await fixture.coordinator.waitForScheduling()

        XCTAssertEqual(fixture.coordinator.analysisTaskToken(sessionID: session.id), token)
        let liveInvocations = await fixture.runner.invocationIDs
        XCTAssertEqual(liveInvocations, [session.id])

        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)

        var interrupted = try await fixture.store.load(id: session.id, ownerUserID: session.ownerUserID)
        interrupted.state = .active
        interrupted.stageFraction = 0.65
        interrupted.overallFraction = 0.33
        try await fixture.store.save(interrupted, expectedOwnerUserID: session.ownerUserID)
        let coldRunner = ControlledPriorityAnalysisRunner()
        let coldCoordinator = AnalysisSessionCoordinator(
            store: fixture.store,
            userCore: fixture.userCore,
            analysisRunner: { source, _, _, callbacks in
                try await coldRunner.run(sourceURL: source, callbacks: callbacks)
            }
        )

        await coldCoordinator.reload()

        let coldInvocations = await coldRunner.invocationIDs
        XCTAssertEqual(coldInvocations, [])
        let recovered = try await fixture.store.load(id: session.id, ownerUserID: session.ownerUserID)
        XCTAssertEqual(recovered.state, .paused)
        XCTAssertEqual(recovered.stageFraction, 0)
        XCTAssertEqual(recovered.overallFraction, recovered.resolvedPhase.baseFraction)
    }

    func testLogoutDurablyPausesThenRejectsStaleCommitAndLoginDoesNotResume() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]

        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()

        let paused = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        let activeLease = await fixture.scheduler.activeLease
        let prioritySessionID = await fixture.scheduler.prioritySessionID
        XCTAssertEqual(paused.state, .paused)
        XCTAssertEqual(paused.stageFraction, 0)
        XCTAssertEqual(paused.overallFraction, paused.resolvedPhase.baseFraction)
        XCTAssertNil(activeLease)
        XCTAssertNil(prioritySessionID)
        let staleCommitRejected = await fixture.runner.commitIsRejected(
            session.id,
            result: makeResultWithClip()
        )
        XCTAssertTrue(staleCommitRejected)

        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
        await fixture.userCore.update(user: nil)
        await fixture.coordinator.reload()
        await fixture.userCore.update(user: User(id: session.ownerUserID))
        await fixture.coordinator.reload()

        let invocationIDs = await fixture.runner.invocationIDs
        XCTAssertEqual(invocationIDs, [session.id])
        XCTAssertEqual(fixture.coordinator.session(id: session.id)?.state, .paused)
    }

    func testSuccessfulRetirementStillDurablyPausesCapturedAccountBeforeClearingPublishedState() async throws {
        let fixture = try await makePriorityFixture(count: 1)
        let session = fixture.sessions[0]
        let identity = await fixture.userCore.currentIdentity()
        let capturedIdentity = try XCTUnwrap(identity)

        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.userCore.update(user: nil)

        await fixture.coordinator.pauseForRetiredLogout(capturedIdentity: capturedIdentity)
        await fixture.coordinator.waitForScheduling()

        let paused = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        XCTAssertEqual(paused.state, .paused)
        XCTAssertEqual(paused.stageFraction, 0)
        XCTAssertEqual(paused.overallFraction, paused.resolvedPhase.baseFraction)
        XCTAssertTrue(fixture.coordinator.sessions.isEmpty)
        XCTAssertTrue(fixture.coordinator.pathsBySessionID.isEmpty)

        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
    }

    func testDelayedRetiredLogoutCannotMutateActiveReplacementLifecycleRuntime() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let session = fixture.sessions[0]
        let replacementSession = fixture.sessions[1]
        let capturedIdentityValue = await fixture.userCore.currentIdentity()
        let capturedIdentity = try XCTUnwrap(capturedIdentityValue)
        let teardown = DelayedRetiredTeardownGate()

        fixture.coordinator.enterSession(session.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.userCore.update(user: nil)
        let delayedCleanup = Task { @MainActor in
            await teardown.wait()
            await fixture.coordinator.pauseForRetiredLogout(
                capturedIdentity: capturedIdentity
            )
        }
        await teardown.waitUntilBlocked()

        await fixture.userCore.update(user: User(id: capturedIdentity.userID))
        let replacementIdentityValue = await fixture.userCore.currentIdentity()
        let replacementIdentity = try XCTUnwrap(replacementIdentityValue)
        XCTAssertEqual(replacementIdentity.userID, capturedIdentity.userID)
        XCTAssertNotEqual(replacementIdentity, capturedIdentity)
        await fixture.coordinator.reload()
        await fixture.runner.resolve(session.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: session.id)
        fixture.coordinator.enterSession(replacementSession.id)
        await fixture.runner.waitForInvocationCount(2)
        let replacementWorkerToken = try XCTUnwrap(
            fixture.coordinator.analysisTaskToken(sessionID: replacementSession.id)
        )
        let replacementActiveLease = await fixture.scheduler.activeLease
        let replacementLease = try XCTUnwrap(replacementActiveLease)
        XCTAssertEqual(
            Set(fixture.coordinator.sessions.map(\.id)),
            Set([session.id, replacementSession.id])
        )
        XCTAssertNotNil(fixture.coordinator.pathsBySessionID[session.id])
        XCTAssertNotNil(fixture.coordinator.pathsBySessionID[replacementSession.id])

        await teardown.release()
        await delayedCleanup.value

        let checkpoint = try? await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        let retiredWorkerTokenAfterCleanup = fixture.coordinator.analysisTaskToken(
            sessionID: session.id
        )
        let replacementWorkerTokenAfterCleanup = fixture.coordinator.analysisTaskToken(
            sessionID: replacementSession.id
        )
        let activeLeaseAfterCleanup = await fixture.scheduler.activeLease
        let replacementLeaseIsCurrent = await fixture.scheduler.isCurrent(replacementLease)
        let sessionIDsAfterCleanup = Set(fixture.coordinator.sessions.map(\.id))
        let retainedSessionPath = fixture.coordinator.pathsBySessionID[session.id]
        let retainedReplacementPath = fixture.coordinator.pathsBySessionID[replacementSession.id]

        await fixture.runner.resolve(replacementSession.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: replacementSession.id)
        await fixture.coordinator.pauseForLogout()

        XCTAssertEqual(checkpoint?.state, .paused)
        XCTAssertNil(retiredWorkerTokenAfterCleanup)
        XCTAssertEqual(replacementWorkerTokenAfterCleanup, replacementWorkerToken)
        XCTAssertEqual(activeLeaseAfterCleanup, replacementLease)
        XCTAssertTrue(replacementLeaseIsCurrent)
        XCTAssertEqual(sessionIDsAfterCleanup, Set([session.id, replacementSession.id]))
        XCTAssertNotNil(retainedSessionPath)
        XCTAssertNotNil(retainedReplacementPath)
    }

    func testCancellingRetiredLogoutOwnerStopsPersistentCheckpointRetryAndReleasesWorker() async throws {
        let attempts = RetiredLogoutPersistenceAttemptProbe()
        let runner = ProgressAnalysisProbe()
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await attempts.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            try await runner.run(callbacks: callbacks)
        }
        let capturedIdentity = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(capturedIdentity)
        fixture.coordinator.enterSession(fixture.session.id)
        await runner.waitUntilStarted()
        let paths = try await fixture.store.paths(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        let originalManifest = try Data(contentsOf: paths.manifest)
        try Data("invalid manifest".utf8).write(to: paths.manifest)
        await fixture.userCore.update(user: nil)

        let completed = expectation(description: "cancelled retired logout returns")
        let logout = Task { @MainActor in
            await fixture.coordinator.pauseForRetiredLogout(capturedIdentity: identity)
            completed.fulfill()
        }
        await attempts.waitForInvocationCount(2)
        logout.cancel()

        await fulfillment(of: [completed], timeout: 0.4)
        try originalManifest.write(to: paths.manifest)
        await logout.value
        let attemptsAfterReturn = await attempts.invocationCount
        try await Task.sleep(for: .milliseconds(250))
        let attemptsAfterDelay = await attempts.invocationCount

        XCTAssertEqual(attemptsAfterDelay, attemptsAfterReturn)
        XCTAssertTrue(fixture.coordinator.sessions.isEmpty)
        await runner.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testPauseForLogoutReturnsOnlyAfterCheckpointIsDurable() async throws {
        let persistence = PersistenceGate(targetState: .paused, blocksFirst: true)
        let probe = ProgressAnalysisProbe()
        let completion = CompletionProbe()
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        let logout = Task { @MainActor in
            await fixture.coordinator.pauseForLogout()
            await completion.markCompleted()
        }
        await persistence.waitUntilBlocked()

        let completedBeforeCheckpoint = await completion.isCompleted
        XCTAssertFalse(completedBeforeCheckpoint)
        await persistence.release()
        await logout.value

        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(persisted.state, .paused)
        let completedAfterCheckpoint = await completion.isCompleted
        XCTAssertTrue(completedAfterCheckpoint)
        await probe.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
    }

    func testDeleteAccountDataRetainsPersistedGuideState() async throws {
        let suiteName = "AnalysisSessionCoordinatorTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let guideStore = RecordingGuideStore(defaults: defaults)
        await guideStore.markSeen(userID: "user-a")
        let fixture = try await makeFixture(
            guideStateClearing: { await guideStore.clear(userID: $0) }
        ) { _, _, _, _ in }
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }

        try await fixture.coordinator.deleteAccountData(
            target: AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")
        )

        let hasSeenGuide = await guideStore.hasSeenGuide(userID: "user-a")
        XCTAssertTrue(hasSeenGuide)
        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
    }

    func testDeleteAccountDataRemovesVisibleSessionWithoutCallingGuideClear() async throws {
        let guideClear = GuideStateClearingProbe()
        let fixture = try await makeFixture(
            guideStateClearing: { await guideClear.clear(userID: $0) }
        ) { _, _, _, _ in }

        try await fixture.coordinator.deleteAccountData(
            target: AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")
        )

        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
        let clearedUserIDs = await guideClear.clearedUserIDs
        XCTAssertEqual(clearedUserIDs, [])
    }

    func testDeleteAccountDataFailureKeepsSessionAndDoesNotClearGuide() async throws {
        let fileManager = AccountDataDeletionFailingFileManager()
        let guideClear = GuideStateClearingProbe()
        let fixture = try await makeFixture(
            fileManager: fileManager,
            guideStateClearing: { await guideClear.clear(userID: $0) }
        ) { _, _, _, _ in }
        let paths = try await fixture.store.paths(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        fileManager.failRemoval(
            at: paths.directory.deletingLastPathComponent().deletingLastPathComponent()
        )

        do {
            try await fixture.coordinator.deleteAccountData(
                target: AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")
            )
            XCTFail("Expected persistent account-data deletion to fail")
        } catch {
            XCTAssertEqual(error as? AccountDataDeletionFailure, .expected)
        }

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id), fixture.session)
        let clearedUserIDs = await guideClear.clearedUserIDs
        XCTAssertEqual(clearedUserIDs, [])
    }

    func testPauseForLogoutDoesNotClearGuideState() async throws {
        let guideClear = GuideStateClearingProbe()
        let fixture = try await makeFixture(
            guideStateClearing: { await guideClear.clear(userID: $0) }
        ) { _, _, _, _ in }

        await fixture.coordinator.pauseForLogout()

        let clearedUserIDs = await guideClear.clearedUserIDs
        XCTAssertEqual(clearedUserIDs, [])
    }

    func testNewLoginEntryWaitsForLoggedOutWorkerThenStarts() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let oldSession = fixture.sessions[0]
        let newSession = fixture.sessions[1]

        fixture.coordinator.enterSession(oldSession.id)
        await fixture.runner.waitForInvocationCount(1)
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()

        await fixture.userCore.update(user: nil)
        await fixture.coordinator.reload()
        await fixture.userCore.update(user: User(id: oldSession.ownerUserID))
        await fixture.coordinator.reload()
        fixture.coordinator.enterSession(newSession.id)
        await fixture.coordinator.waitForScheduling()

        let beforeOldWorkerStops = await fixture.runner.invocationIDs
        XCTAssertEqual(beforeOldWorkerStops, [oldSession.id])

        await fixture.runner.resolve(oldSession.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: oldSession.id)

        XCTAssertNotNil(fixture.coordinator.analysisTaskToken(sessionID: newSession.id))
    }

    func testCreateRecordingDraftRequiresCurrentCapturedIdentity() async throws {
        let fixture = try await makeProvisionalFixture()
        let startedAt = Date(timeIntervalSince1970: 2_500)
        let capturedValue = await fixture.userCore.currentIdentity()
        let captured = try XCTUnwrap(capturedValue)

        let paths = try await fixture.coordinator.createRecordingDraft(
            startedAt: startedAt,
            identity: captured
        )

        XCTAssertEqual(paths.draft.ownerUserID, captured.userID)
        XCTAssertEqual(paths.draft.userSessionGeneration, captured.generation)
        XCTAssertEqual(paths.draft.startedAt, startedAt)

        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: captured.userID))
        do {
            _ = try await fixture.coordinator.createRecordingDraft(
                startedAt: startedAt,
                identity: captured
            )
            XCTFail("A stale camera identity must not create a recording Draft")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
    }

    func testDiscardCleanupUsesCapturedDraftOwnerAfterIdentityChanges() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let originalIdentity = await userCore.currentIdentity()
        let original = try XCTUnwrap(originalIdentity)
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        let paths = try await coordinator.createRecordingDraft(
            startedAt: Date(),
            identity: original
        )
        try Data([1, 2, 3]).write(to: paths.output)
        await userCore.update(user: User(id: "user-b"))

        await coordinator.discardRecordingDraft(paths, expectedIdentity: original)

        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
    }

    func testDiscardRetriesTransientTombstonePersistenceBeforeCaptureCleanupReturns() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = RecordingDraftWriteFailOnceProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingDraftWrite: { data, url in try writer.write(data, to: url) }
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        let paths = try await coordinator.createRecordingDraft(
            startedAt: Date(),
            identity: identity
        )
        writer.failNextWrite()

        let discarded = await coordinator.discardRecordingDraft(
            paths,
            expectedIdentity: identity
        )

        XCTAssertTrue(discarded)
        XCTAssertEqual(writer.failureCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
    }

    func testPersistentTombstoneWriteFailureInvalidatesDraftWithoutUnboundedWaiting() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = RecordingDraftPersistentWriteFailureProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingDraftWrite: { data, url in try writer.write(data, to: url) }
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        let paths = try await coordinator.createRecordingDraft(
            startedAt: Date(),
            identity: identity
        )
        writer.startFailingWrites()
        let completed = expectation(description: "discard returns after durable invalidation")
        let discardTask = Task { @MainActor in
            let result = await coordinator.discardRecordingDraft(
                paths,
                expectedIdentity: identity
            )
            completed.fulfill()
            return result
        }

        await fulfillment(of: [completed], timeout: 0.2)
        writer.allowWrites()
        let discarded = await discardTask.value

        XCTAssertTrue(discarded)
        XCTAssertEqual(writer.failureCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.manifest.path))
    }

    func testColdReloadDeletesTombstonedDraftAndNeverExposesSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        _ = try await store.markRecordingDraftDiscarded(
            paths.draft,
            expectedIdentity: identity
        )
        try Data([1, 2, 3]).write(to: paths.output)
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)

        await coordinator.reload()

        XCTAssertNil(coordinator.session(id: paths.draft.sessionID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
    }

    func testIdentityChangeDuringDraftCreationRemovesStaleDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = RecordingDraftCreationGate()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingOutputPolicy: { fileManager, url, protection in
                try gate.apply(fileManager: fileManager, url: url, protection: protection)
            }
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { _, _, _, _ in }
        )
        let creation = Task { @MainActor in
            try await coordinator.createRecordingDraft(startedAt: Date(), identity: identity)
        }
        await gate.waitUntilStarted()

        await userCore.clearSession()
        await userCore.update(user: User(id: identity.userID))
        gate.release()

        do {
            _ = try await creation.value
            XCTFail("A Draft created after the identity changed must be rejected")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
        }
        let names = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { ($0 as? URL)?.lastPathComponent } ?? []
        XCTAssertFalse(names.contains(".recording-draft.json"))
    }

    func testCreateProvisionalSessionPersistsManifestBeforeSourceExists() async throws {
        let fixture = try await makeProvisionalFixture()
        let asset = PhotoLibraryVideo(
            id: "photo-asset",
            creationDate: Date(timeIntervalSince1970: 2_000),
            duration: 42
        )

        let id = try await fixture.coordinator.createProvisionalSession(
            asset: asset,
            thumbnailData: nil
        )

        let session = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(session.ownerUserID, "user-a")
        XCTAssertEqual(session.sourceAvailability, .photoAsset)
        XCTAssertEqual(session.sourceAssetIdentifier, asset.id)
        XCTAssertEqual(session.sourceByteCount, 0)
        XCTAssertEqual(session.originalDuration.cmTime.seconds, 42, accuracy: 0.001)
        XCTAssertEqual(session.createdAt, asset.creationDate)
        XCTAssertEqual(session.sourceFileName, "source.mov")
        XCTAssertEqual(session.cardThumbnailFileName, "session.png")
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
    }

    func testCreateProvisionalSessionReturnsBeforeThumbnailPreparationCompletes() async throws {
        let gate = ThumbnailDataGate()
        let thumbnailData = try XCTUnwrap(
            UIGraphicsImageRenderer(size: CGSize(width: 68, height: 50)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 68, height: 50))
            }.jpegData(compressionQuality: 0.9)
        )
        let thumbnailCache = AnalysisSessionThumbnailCache()
        let fixture = try await makeProvisionalFixture(
            thumbnailImageCache: thumbnailCache,
            thumbnailDataPreparation: { data in await gate.prepare(data) }
        )

        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: thumbnailData
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        await gate.waitUntilStarted()
        XCTAssertEqual(fixture.coordinator.thumbnailRevision(for: id), 0)
        let revisionChanged = expectation(description: "thumbnail revision is observable")
        let thumbnailURL = paths.thumbnails.appendingPathComponent("session.png")
        let thumbnailKey = AnalysisSessionThumbnailKey(url: thumbnailURL, revision: 1)
        withObservationTracking {
            _ = fixture.coordinator.thumbnailRevision(for: id)
        } onChange: {
            XCTAssertNotNil(thumbnailCache.image(for: thumbnailKey))
            revisionChanged.fulfill()
        }

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.id, id)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )

        await gate.release()
        await fixture.coordinator.waitForThumbnailPersistence(sessionID: id)
        await fulfillment(of: [revisionChanged], timeout: 1)
        XCTAssertEqual(fixture.coordinator.thumbnailRevision(for: id), 1)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )
        XCTAssertNotNil(
            thumbnailCache.image(for: thumbnailKey)
        )
    }

    func testStaleIdentityCannotWriteDeferredThumbnail() async throws {
        let gate = ThumbnailDataGate()
        let fixture = try await makeProvisionalFixture(
            thumbnailDataPreparation: { data in await gate.prepare(data) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: Data([1])
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        await gate.waitUntilStarted()

        await fixture.userCore.update(user: User(id: "user-b"))
        await gate.release()
        await fixture.coordinator.waitForThumbnailPersistence(sessionID: id)

        XCTAssertEqual(fixture.coordinator.thumbnailRevision(for: id), 0)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )
    }

    func testPhotoAssetPreparationInstallsSourceAndTransitionsManifestBeforeAnalysis() async throws {
        let runner = AnalysisStartProbe()
        let modificationDate = Date(timeIntervalSince1970: 3_000)
        let fixture = try await makeProvisionalFixture(
            source: SuccessfulCoordinatorPhotoSource(data: Data([1, 2, 3, 4])),
            validator: CoordinatorVideoValidator(
                duration: CMTime(seconds: 24, preferredTimescale: 600),
                byteCount: 4,
                modificationDate: modificationDate
            ),
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        await runner.waitUntilStarted()

        let session = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3, 4]))
        XCTAssertEqual(session.sourceAvailability, .localFile)
        XCTAssertNil(session.sourceAssetIdentifier)
        XCTAssertEqual(session.sourceByteCount, 4)
        XCTAssertEqual(session.sourceModificationDate, modificationDate)
        XCTAssertEqual(session.originalDuration.cmTime.seconds, 24, accuracy: 0.001)
        XCTAssertEqual(session.phase, .detectingBallHits)
        XCTAssertEqual(session.overallFraction, 0.20, accuracy: 0.000_001)
        await runner.release()
    }

    func testPhotoAssetPreparationFailureRetainsPreparingFailureManifest() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            source: FailingCoordinatorPhotoSource(),
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "missing", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.state, .failed)
        XCTAssertEqual(persisted.phase, .preparingVideo)
        XCTAssertEqual(persisted.failureKind, .preparing)
        XCTAssertEqual(persisted.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted.sourceAssetIdentifier, "missing")
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testDownloadFailurePersistsDownloadKindBeforeHoldingPriority() async throws {
        let fixture = try await makeProvisionalFixture(source: NetworkFailingCoordinatorPhotoSource())
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: id))
        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.phase, .downloadingSource)
        XCTAssertEqual(visible.failureKind, .download)
        XCTAssertEqual(visible.detectedHitCount, 0)
        XCTAssertEqual(visible.detectedClipCount, 0)
        XCTAssertEqual(persisted, visible)
    }

    func testInstallOutOfSpacePersistsPreparingInsufficientStorageFailure() async throws {
        let fileManager = OutOfSpacePartialFileManager()
        let fixture = try await makeProvisionalFixture(fileManager: fileManager)
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: id))
        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.failureKind, .preparing)
        XCTAssertEqual(visible.errorMessage, "There is not enough storage to prepare this video.")
        XCTAssertEqual(persisted, visible)
    }

    func testCancellationDuringInstallCommitsLocalSourcePausedBeforeStopping() async throws {
        let fileManager = BlockingPartialFileManager()
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            fileManager: fileManager,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )
        let blocker = makeFailedBlocker()
        try await addPersistedSession(
            blocker,
            coordinator: fixture.coordinator,
            root: fixture.root
        )
        fixture.coordinator.enterSession(id)
        await fileManager.waitUntilInstallBlocked()
        let workerToken = fixture.coordinator.analysisTaskToken(sessionID: id)

        fixture.coordinator.enterSession(blocker.id)
        await fixture.coordinator.waitForScheduling()
        XCTAssertEqual(fixture.coordinator.analysisTaskToken(sessionID: id), workerToken)
        fileManager.releaseInstall()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: id))
        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(visible.state, .paused)
        XCTAssertEqual(visible.sourceAvailability, .localFile)
        XCTAssertNil(visible.sourceAssetIdentifier)
        XCTAssertEqual(persisted, visible)
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3]))
        let runnerInvocationCount = await runner.invocationCount
        XCTAssertEqual(runnerInvocationCount, 0)
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
    }

    func testIdentityChangeDuringPreparationCannotInstallSourceOrStartAnalysis() async throws {
        let source = GatedCoordinatorPhotoSource()
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            source: source,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        fixture.coordinator.enterSession(id)
        await source.waitUntilStarted()

        await fixture.userCore.update(user: User(id: "user-b"))
        await source.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted.sourceAssetIdentifier, "asset")
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testAnalyzerProgressMapsTwentyFortySixtyEightyOneHundredAndFiltersPreparing() async throws {
        let probe = ProgressAnalysisProbe()
        let persistence = ProgressPersistenceBarrier()
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                guard candidate.state == .active,
                      candidate.stageFraction == 1,
                      candidate.overallFraction >= 0.40,
                      candidate.overallFraction != previous.overallFraction else { return }
                await persistence.observe(candidate)
            }
        ) { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        await probe.emit(stage: .preparingVideo, fraction: 1)
        for (index, value) in [
            (TennisVideoAnalysisStage.detectingBallHits, AnalysisPhase.detectingBallHits, 0.40),
            (.creatingClips, .creatingClips, 0.60),
            (.generatingSummary, .generatingSummary, 0.80),
            (.finalizingResults, .finalizingResults, 1.00)
        ].enumerated() {
            let (stage, phase, expected) = value
            await probe.emit(stage: stage, fraction: 1)
            let candidate = await persistence.waitForCandidate(at: index)
            XCTAssertEqual(candidate.phase, phase)
            XCTAssertEqual(candidate.stageFraction, 1)
            XCTAssertEqual(candidate.overallFraction, expected, accuracy: 0.000_001)
            await persistence.release(at: index)
        }
        await probe.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.phase, .finalizingResults)
        XCTAssertEqual(visible.overallFraction, 1, accuracy: 0.000_001)
        XCTAssertEqual(persisted, visible)
    }

    func testCancelledAnalyzerRejectsCallbacksBeforeWorkerTermination() async throws {
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        let blocker = makeFailedBlocker()
        try await addPersistedSession(
            blocker,
            coordinator: fixture.coordinator,
            root: fixture.root
        )
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        fixture.coordinator.enterSession(blocker.id)
        await fixture.coordinator.waitForScheduling()
        await probe.emit(stage: .finalizingResults, fraction: 1)
        await probe.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.overallFraction, 0.20)
        XCTAssertEqual(persisted, visible)
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
    }

    func testPreemptionPersistsPausedCheckpointBeforeWorkerStops() async throws {
        let fileManager = OneShotPausedManifestPolicyFileManager()
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        let blocker = makeFailedBlocker()
        try await addPersistedSession(
            blocker,
            coordinator: fixture.coordinator,
            root: fixture.root
        )
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        fileManager.arm()
        fixture.coordinator.enterSession(blocker.id)
        await fixture.coordinator.waitForScheduling()
        await probe.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(persisted.state, .paused)
        XCTAssertEqual(persisted.stageFraction, 0)
        XCTAssertEqual(persisted.overallFraction, persisted.resolvedPhase.baseFraction)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testPreemptionRetainsWorkerUntilCurrentAttemptCleanupSucceeds() async throws {
        let fileManager = OneShotCurrentAttemptCleanupFileManager()
        var first = makeSession(owner: "user-a")
        first.phase = .creatingClips
        first.stageName = TennisVideoAnalysisStage.creatingClips.title
        first.overallFraction = AnalysisPhase.creatingClips.baseFraction
        let second = makeSession(owner: "user-a")
        let fixture = try await makePriorityFixture(
            sessions: [first, second],
            fileManager: fileManager
        )
        let paths = try await fixture.store.paths(id: first.id, ownerUserID: first.ownerUserID)
        let partialThumbnail = paths.thumbnails.appendingPathComponent("clip-partial.png")
        try Data([1]).write(to: partialThumbnail)

        fixture.coordinator.enterSession(first.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(second.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(first.id, with: .failure)
        await fileManager.waitForCleanupFailure()
        await fixture.runner.waitForInvocationCount(2)

        XCTAssertFalse(fileManager.fileExists(atPath: partialThumbnail.path))
        let invocationsAfterCleanup = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertEqual(invocationsAfterCleanup, [first.id, second.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(second.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: second.id)
    }

    func testPreemptionRetainsWorkerUntilCheckpointDecodingSucceeds() async throws {
        let fileManager = CheckpointReadProbeFileManager()
        var first = makeSession(owner: "user-a")
        first.phase = .creatingClips
        first.stageName = TennisVideoAnalysisStage.creatingClips.title
        first.overallFraction = AnalysisPhase.creatingClips.baseFraction
        let second = makeSession(owner: "user-a")
        let fixture = try await makePriorityFixture(
            sessions: [first, second],
            fileManager: fileManager
        )
        let paths = try await fixture.store.paths(id: first.id, ownerUserID: first.ownerUserID)
        let partialThumbnail = paths.thumbnails.appendingPathComponent("clip-partial.png")
        try Data([1]).write(to: partialThumbnail)
        try Data("invalid checkpoint".utf8).write(to: paths.checkpoint)
        fileManager.observeCheckpoint(at: paths.checkpoint)

        fixture.coordinator.enterSession(first.id)
        await fixture.runner.waitForInvocationCount(1)
        let activeLease = await fixture.scheduler.activeLease
        let firstLease = try XCTUnwrap(activeLease)
        fixture.coordinator.enterSession(second.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(first.id, with: .failure)
        await fileManager.waitForCheckpointProbe(2)

        let retainedLease = await fixture.scheduler.activeLease
        let invocationsWhileDecodingFails = await fixture.runner.invocationIDs
        XCTAssertEqual(retainedLease, firstLease)
        XCTAssertEqual(fixture.coordinator.analysisTaskToken(sessionID: first.id), firstLease.token)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: second.id))
        XCTAssertEqual(invocationsWhileDecodingFails, [first.id])

        try Data(#"{"lastCompletedStage":1}"#.utf8).write(
            to: paths.checkpoint,
            options: .atomic
        )
        await fixture.runner.waitForInvocationCount(2)

        let invocationsAfterCleanup = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertFalse(fileManager.fileExists(atPath: partialThumbnail.path))
        XCTAssertEqual(invocationsAfterCleanup, [first.id, second.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(second.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: second.id)
    }

    func testPreemptionRetainsWorkerUntilThumbnailEnumerationSucceeds() async throws {
        let fileManager = CurrentAttemptDirectoryFailureFileManager()
        var first = makeSession(owner: "user-a")
        first.phase = .creatingClips
        first.stageName = TennisVideoAnalysisStage.creatingClips.title
        first.overallFraction = AnalysisPhase.creatingClips.baseFraction
        let second = makeSession(owner: "user-a")
        let fixture = try await makePriorityFixture(
            sessions: [first, second],
            fileManager: fileManager
        )
        let paths = try await fixture.store.paths(id: first.id, ownerUserID: first.ownerUserID)
        let partialThumbnail = paths.thumbnails.appendingPathComponent("clip-partial.png")
        try Data([1]).write(to: partialThumbnail)
        fileManager.failEnumeration(at: paths.thumbnails)

        fixture.coordinator.enterSession(first.id)
        await fixture.runner.waitForInvocationCount(1)
        let activeLease = await fixture.scheduler.activeLease
        let firstLease = try XCTUnwrap(activeLease)
        fixture.coordinator.enterSession(second.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(first.id, with: .failure)
        await fileManager.waitForEnumerationFailure(2)

        let retainedLease = await fixture.scheduler.activeLease
        let invocationsWhileEnumerationFails = await fixture.runner.invocationIDs
        XCTAssertEqual(retainedLease, firstLease)
        XCTAssertEqual(fixture.coordinator.analysisTaskToken(sessionID: first.id), firstLease.token)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: second.id))
        XCTAssertEqual(invocationsWhileEnumerationFails, [first.id])

        fileManager.allowEnumeration()
        await fixture.runner.waitForInvocationCount(2)

        let invocationsAfterCleanup = await fixture.runner.invocationIDs
        let maximumConcurrentInvocations = await fixture.runner.maximumConcurrentInvocations
        XCTAssertFalse(fileManager.fileExists(atPath: partialThumbnail.path))
        XCTAssertEqual(invocationsAfterCleanup, [first.id, second.id])
        XCTAssertEqual(maximumConcurrentInvocations, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.runner.resolve(second.id, with: .failure)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: second.id)
    }

    func testInitialStatePersistenceFailureKeepsPriorVisibleAndDurableManifest() async throws {
        let fileManager = FailingManifestPolicyFileManager()
        let runner = AnalysisStartProbe()
        let fixture = try await makeFixture(fileManager: fileManager) { source, _, _, _ in
            try await runner.run(sourceURL: source)
        }
        fileManager.beginFailingManifestPolicy()

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible, fixture.session)
        XCTAssertEqual(persisted, visible)
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testAnalyzerProgressPersistenceFailureStillTerminalizesMissingCommit() async throws {
        let fileManager = FailingManifestPolicyFileManager()
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()
        fileManager.beginFailingManifestPolicy()

        await probe.emit(stage: .finalizingResults, fraction: 1)
        await fileManager.waitForManifestFailure(1)
        await probe.release()
        await fileManager.waitForManifestFailure(2)

        let active = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let activePersisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(active.state, .active)
        XCTAssertEqual(active.overallFraction, 0.20)
        XCTAssertEqual(activePersisted, active)
        XCTAssertNotNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))

        fileManager.allowManifestWrites()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let terminal = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let terminalPersisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(terminal.state, .failed)
        XCTAssertEqual(terminal.failureKind, .analysis)
        XCTAssertEqual(terminalPersisted, terminal)
    }

    func testPreparationProgressPersistenceFailureDoesNotInstallOrStartAnalyzer() async throws {
        let fileManager = FailingManifestPolicyFileManager()
        let source = GatedCoordinatorPhotoSource()
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            source: source,
            fileManager: fileManager,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )
        fixture.coordinator.enterSession(id)
        await source.waitUntilStarted()
        fileManager.beginFailingManifestPolicy()

        await source.release()
        await fileManager.waitForManifestFailure(2)

        let active = try XCTUnwrap(fixture.coordinator.session(id: id))
        XCTAssertEqual(active.state, .active)
        XCTAssertNotNil(fixture.coordinator.analysisTaskToken(sessionID: id))

        fileManager.allowManifestWrites()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: id))
        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.failureKind, .download)
        XCTAssertEqual(visible.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted, visible)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testStaleAnalyzerCallbackCannotCommitProgress() async throws {
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()
        await fixture.userCore.update(user: User(id: "user-b"))

        await probe.emit(stage: .finalizingResults, fraction: 1)
        await probe.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.overallFraction, 0.20)
        await probe.release()
    }

    func testStaleIdentityDoesNotMarkAnalysisFailed() async throws {
        let fixture = try await makeFixture { _, _, _, _ in
            throw AnalysisSessionCoordinatorError.staleUser
        }

        fixture.coordinator.startAnalysis(sessionID: fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.state, .active)
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(persisted.state, .active)
    }

    func testProgressBeforeCommitDrainsThenPersistsCompletion() async throws {
        let result = makeEmptyResult()
        let fixture = try await makeFixture { _, _, _, callbacks in
            callbacks.progress(
                TennisVideoAnalysisProgress(
                    stage: .generatingSummary,
                    stageFraction: 0.75,
                    detectedHitCount: 4,
                    clipCount: 2
                )
            )
            try await callbacks.commit(result)
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
    }

    func testLateProgressAfterCommitCannotOverwriteCompletion() async throws {
        let result = makeEmptyResult()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await callbacks.commit(result)
            callbacks.progress(
                TennisVideoAnalysisProgress(
                    stage: .detectingBallHits,
                    stageFraction: 0,
                    detectedHitCount: 99,
                    clipCount: 99
                )
            )
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
    }

    func testReorderedAcceptedProgressCannotRegressCompletedManifest() async throws {
        let result = makeEmptyResult()
        let fixture = try await makeFixture { _, _, _, callbacks in
            callbacks.progress(
                TennisVideoAnalysisProgress(
                    stage: .finalizingResults,
                    stageFraction: 1,
                    detectedHitCount: 8,
                    clipCount: 3
                )
            )
            callbacks.progress(
                TennisVideoAnalysisProgress(
                    stage: .detectingBallHits,
                    stageFraction: 0.1,
                    detectedHitCount: 1,
                    clipCount: 0
                )
            )
            try await callbacks.commit(result)
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
    }

    func testSequentialDuplicateCommitsPersistOnlyFirstResult() async throws {
        let first = makeResult(hitCount: 1)
        let duplicate = makeEmptyResult()
        let persistence = PersistenceGate(targetState: .completed)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            try await callbacks.commit(first)
            try await callbacks.commit(duplicate)
            callbacks.progress(Self.lateProgress)
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .completed)
        XCTAssertEqual(visible.detectedHitCount, 1)
        XCTAssertEqual(persisted, visible)
        let completedSaveCount = await persistence.invocationCount
        XCTAssertEqual(completedSaveCount, 1)
    }

    func testConcurrentDuplicateCommitsPersistOnlyFirstClaim() async throws {
        let first = makeResult(hitCount: 1)
        let duplicate = makeEmptyResult()
        let persistence = PersistenceGate(targetState: .completed, blocksFirst: true)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            let firstCommit = Task { try await callbacks.commit(first) }
            await persistence.waitUntilBlocked()
            let duplicateCommit = Task { try await callbacks.commit(duplicate) }
            await persistence.release()
            try await firstCommit.value
            try await duplicateCommit.value
            callbacks.progress(Self.lateProgress)
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .completed)
        XCTAssertEqual(visible.detectedHitCount, 1)
        XCTAssertEqual(persisted, visible)
        let completedSaveCount = await persistence.invocationCount
        XCTAssertEqual(completedSaveCount, 1)
    }

    func testRunnerReturnWithoutCommitPersistsMissingCommitFailure() async throws {
        let fixture = try await makeFixture { _, _, _, callbacks in
            callbacks.progress(Self.lateProgress)
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.failureKind, .analysis)
        XCTAssertEqual(visible.errorMessage, "Analysis finished without committing a result.")
        XCTAssertEqual(persisted, visible)
    }

    func testMissingCommitTerminalWriteFailureRetainsWorkerWhileManifestIsActive() async throws {
        let fileManager = TerminalManifestPolicyFailingFileManager()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)

        await fileManager.waitForTerminalAttempt(2)

        let active = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(active.state, .active)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id), active)
        let terminalizationToken = fixture.coordinator.analysisTaskToken(
            sessionID: fixture.session.id
        )
        XCTAssertNotNil(terminalizationToken)
        fixture.coordinator.retrySession(fixture.session.id)
        XCTAssertEqual(
            fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id),
            terminalizationToken
        )

        fileManager.allowTerminalWrites()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let terminal = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(terminal.state, .failed)
        XCTAssertEqual(terminal.failureKind, .analysis)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id), terminal)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testCancelledMissingCommitWorkerFinishesRetriedTerminalization() async throws {
        let fileManager = TerminalManifestPolicyFailingFileManager()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in }
        let blocker = makeFailedBlocker()
        try await addPersistedSession(
            blocker,
            coordinator: fixture.coordinator,
            root: fixture.root
        )
        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitForTerminalAttempt(1)

        fixture.coordinator.enterSession(blocker.id)
        await fixture.coordinator.waitForScheduling()
        fileManager.allowTerminalWrites()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let terminal = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(terminal.state, .failed)
        XCTAssertEqual(terminal.failureKind, .analysis)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id), terminal)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
    }

    func testIdentityChangeFencesTerminalRetryForCapturedOwner() async throws {
        let fileManager = TerminalManifestPolicyFailingFileManager(blocksFirstFailure: true)
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitForTerminalAttempt(1)

        await fixture.userCore.update(user: User(id: "user-b"))
        fileManager.allowTerminalWrites()
        fileManager.releaseFirstFailure()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        await fixture.coordinator.reload()

        let durable = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(durable.state, .active)
        XCTAssertNil(durable.failureKind)
        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testStaleWriteToNewerNonActiveManifestReleasesWithoutOverwrite() async throws {
        let persistence = PersistenceGate(targetState: .failed, blocksFirst: true)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()

        let active = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        var newer = active
        newer.state = .paused
        try await fixture.store.save(
            newer,
            replacing: active,
            expectedOwnerUserID: fixture.session.ownerUserID
        )
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let durable = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(durable, newer)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testCandidateRestorationStopsTerminalRetryAfterIdentityChange() async throws {
        let replacement = OneShotTerminalManifestReplacementGate()
        let fixture = try await makeFixture(
            manifestReplacement: { fileManager, final, staging, backup in
                try replacement.replace(
                    fileManager: fileManager,
                    final: final,
                    staging: staging,
                    backupName: backup
                )
            }
        ) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await replacement.waitUntilBlocked()

        await fixture.userCore.update(user: User(id: "user-b"))
        replacement.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        await fixture.coordinator.reload()

        let durable = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(durable.state, .active)
        XCTAssertNil(durable.failureKind)
        XCTAssertEqual(
            Array(replacement.observedStates().suffix(2)),
            [.failed, .active]
        )
        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testReplacementWorkerOwnsActiveManifestWithoutOldWorkerOverwrite() async throws {
        let fileManager = TerminalManifestHandoffFileManager()
        let replacementWorker = ControlledAnalysisWorker()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitUntilTerminalCandidateBlocked()

        let handoff = await fixture.coordinator.replaceAnalysisWorkerForTesting(
            sessionID: fixture.session.id,
            operation: { await replacementWorker.run() }
        )
        await replacementWorker.waitUntilStarted()
        fileManager.releaseTerminalCandidate()
        await handoff.previousTask.value

        let durable = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(durable.state, .active)
        XCTAssertEqual(
            fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id),
            handoff.token
        )

        await replacementWorker.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        XCTAssertNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
    }

    func testCommitArrivingAfterMissingCommitTerminalStateIsIgnored() async throws {
        let callbacksProbe = CapturedCallbacksProbe()
        let result = makeResult(hitCount: 1)
        let fixture = try await makeFixture { _, _, _, callbacks in
            await callbacksProbe.capture(callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await callbacksProbe.commit(result)
        await callbacksProbe.emit(Self.lateProgress)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.failureKind, .analysis)
        XCTAssertEqual(persisted, visible)
    }

    func testRunnerThrowBeforeCommitPersistsAnalysisFailure() async throws {
        let fixture = try await makeFixture { _, _, _, callbacks in
            callbacks.progress(Self.lateProgress)
            throw CoordinatorRunnerFailure.expected
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.failureKind, .analysis)
        XCTAssertEqual(persisted, visible)
    }

    func testAnalysisFailureRetainsWorkerUntilFailureIsDurable() async throws {
        let fileManager = TerminalManifestPolicyFailingFileManager()
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in
            throw CoordinatorRunnerFailure.expected
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitForTerminalAttempt(1)

        XCTAssertNotNil(fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id))
        let active = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(active.state, .active)

        fileManager.allowTerminalWrites()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let failed = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(failed.state, .failed)
        XCTAssertEqual(failed.failureKind, .analysis)
    }

    func testAnalysisFailureDiscardsOnlyCurrentStagePartialCounts() async throws {
        let fixture = try await makeFixture { _, _, _, callbacks in
            callbacks.progress(
                TennisVideoAnalysisProgress(
                    stage: .creatingClips,
                    stageFraction: 0.75,
                    detectedHitCount: 7,
                    clipCount: 3
                )
            )
            throw CoordinatorRunnerFailure.expected
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .failed)
        XCTAssertEqual(visible.phase, .creatingClips)
        XCTAssertEqual(visible.failureKind, .analysis)
        XCTAssertEqual(visible.detectedHitCount, 7)
        XCTAssertEqual(visible.detectedClipCount, 0)
        XCTAssertEqual(persisted, visible)
    }

    func testRunnerThrowWhileCommitInFlightAwaitsDurableCompletion() async throws {
        let result = makeResult(hitCount: 1)
        let persistence = PersistenceGate(targetState: .completed, blocksFirst: true)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            Task { try await callbacks.commit(result) }
            await persistence.waitUntilBlocked()
            throw CoordinatorRunnerFailure.expected
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.detectedHitCount, 1)
    }

    func testRunnerThrowAfterSuccessfulCommitCannotOverwriteCompletion() async throws {
        let result = makeResult(hitCount: 1)
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await callbacks.commit(result)
            callbacks.progress(Self.lateProgress)
            throw CoordinatorRunnerFailure.expected
        }

        fixture.coordinator.enterSession(fixture.session.id)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.detectedHitCount, 1)
    }

    func testRunnerCancellationWhileCommitInFlightAwaitsDurableCompletion() async throws {
        let result = makeResult(hitCount: 1)
        let persistence = PersistenceGate(targetState: .completed, blocksFirst: true)
        let terminal = SuspendedAnalysisProbe()
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, callbacks in
            Task { try await callbacks.commit(result) }
            try await terminal.run()
        }
        let blocker = makeFailedBlocker()
        try await addPersistedSession(
            blocker,
            coordinator: fixture.coordinator,
            root: fixture.root
        )
        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()
        await terminal.waitForInvocationCount(1)

        fixture.coordinator.enterSession(blocker.id)
        await fixture.coordinator.waitForScheduling()
        await terminal.release(index: 0)
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.detectedHitCount, 1)
        await fixture.coordinator.pauseForLogout()
        await fixture.coordinator.waitForScheduling()
    }

    func testSaveSessionWinsRaceWithBlockedWorkerPersistence() async throws {
        let persistence = PersistenceGate(targetState: .active, blocksFirst: true)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()
        var newer = fixture.session
        newer.state = .failed
        newer.failureKind = .analysis
        newer.errorMessage = "Newer user save"

        try await fixture.coordinator.saveSession(newer)
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible, newer)
        XCTAssertEqual(persisted, newer)
    }

    func testNewIdentityInvalidatesBlockedWorkerPersistence() async throws {
        let persistence = PersistenceGate(targetState: .active, blocksFirst: true)
        let fixture = try await makeFixture(
            persistencePreparation: { previous, candidate in
                await persistence.observe(previous: previous, candidate: candidate)
            }
        ) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()

        await fixture.userCore.update(user: User(id: "user-b"))
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible, fixture.session)
        XCTAssertEqual(persisted, fixture.session)
    }

    func testDeleteClipRemovesDerivedFilesBeforePersistingClipDeletion() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
            ),
            memberHitIDs: [],
            thumbnailFileName: "clip.png",
            cachedExportFileName: "clip.mov"
        )
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        await fixture.coordinator.reload()

        let paths = try await fixture.store.paths(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        let cachedExportURL = paths.exports.appendingPathComponent(clip.cachedExportFileName!)
        try Data([1]).write(to: thumbnailURL)
        try Data([2]).write(to: cachedExportURL)

        _ = try await fixture.coordinator.deleteClip(
            sessionID: session.id,
            clipID: clip.id
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: thumbnailURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cachedExportURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        let persisted = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        XCTAssertTrue(persisted.clips.isEmpty)
    }

    func testPlaybackSelectionMergeCannotRestoreADeletedClip() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let deleted = makeClip()
        let surviving = makeClip()
        var session = fixture.session
        session.clips = [deleted, surviving]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        await fixture.coordinator.reload()

        _ = try await fixture.coordinator.deleteClip(
            sessionID: session.id,
            clipID: deleted.id
        )
        try await fixture.coordinator.savePlaybackSelection(
            sessionID: session.id,
            selectedClipID: deleted.id,
            selectedPlaybackPosition: PersistedMediaTime(.zero)
        )

        let persisted = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        XCTAssertEqual(persisted.clips.map(\.id), [surviving.id])
        XCTAssertNil(persisted.selectedClipID)
        XCTAssertNil(persisted.selectedPlaybackPosition)
    }

    func testDeleteClipKeepsRecordAndDerivedFilesWhenIdentityIsStale() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = makeClip()
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        await fixture.coordinator.reload()
        let paths = try await fixture.store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        let cachedExportURL = paths.exports.appendingPathComponent(try XCTUnwrap(clip.cachedExportFileName))
        try Data([1]).write(to: thumbnailURL)
        try Data([2]).write(to: cachedExportURL)
        await fixture.userCore.clearSession()

        do {
            _ = try await fixture.coordinator.deleteClip(sessionID: session.id, clipID: clip.id)
            XCTFail("A stale identity must not delete clip media")
        } catch {
            XCTAssertTrue(FileManager.default.fileExists(atPath: thumbnailURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: cachedExportURL.path))
            let persisted = try await fixture.store.load(
                id: session.id,
                ownerUserID: session.ownerUserID
            )
            XCTAssertEqual(persisted.clips.map(\.id), [clip.id])
        }
    }

    func testReloadRecoversStagedMediaStillReferencedByManifest() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = makeClip()
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        let paths = try await fixture.store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        try Data([1]).write(to: thumbnailURL)
        let staging = paths.directory
            .appendingPathComponent(".clip-deletion-test", isDirectory: true)
            .appendingPathComponent("thumbnails", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stagedThumbnail = staging.appendingPathComponent(clip.thumbnailFileName)
        try FileManager.default.moveItem(at: thumbnailURL, to: stagedThumbnail)

        await fixture.coordinator.reload()

        XCTAssertTrue(FileManager.default.fileExists(atPath: thumbnailURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.deletingLastPathComponent().path))
    }

    func testReloadRemovesStagedMediaNoLongerReferencedByManifest() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let paths = try await fixture.store.paths(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        let staging = paths.directory
            .appendingPathComponent(".clip-deletion-test", isDirectory: true)
            .appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stagedExport = staging.appendingPathComponent("orphan.mov")
        try Data([2]).write(to: stagedExport)

        await fixture.coordinator.reload()

        XCTAssertFalse(FileManager.default.fileExists(atPath: stagedExport.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.deletingLastPathComponent().path))
    }

    func testSessionDeletionRequestCapturesExactIdentityAndRejectsStaleOrMissingRows() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let currentIdentity = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(currentIdentity)

        let request = await fixture.coordinator.deletionRequest(
            for: fixture.session.id,
            identity: identity
        )
        let missing = await fixture.coordinator.deletionRequest(
            for: UUID(),
            identity: identity
        )
        let replacement = UserSessionIdentity(
            userID: identity.userID,
            generation: identity.generation &+ 1
        )
        let stale = await fixture.coordinator.deletionRequest(
            for: fixture.session.id,
            identity: replacement
        )

        XCTAssertEqual(request?.id, fixture.session.id)
        XCTAssertEqual(request?.identity, identity)
        XCTAssertNil(missing)
        XCTAssertNil(stale)
    }

    func testPausedSessionDeletionRemovesPublishedAndPersistedSession() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let currentIdentity = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(currentIdentity)
        let deletionRequest = await fixture.coordinator.deletionRequest(
            for: fixture.session.id,
            identity: identity
        )
        let request = try XCTUnwrap(deletionRequest)

        try await fixture.coordinator.deleteSession(request)

        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
        XCTAssertNil(fixture.coordinator.pathsBySessionID[fixture.session.id])
        do {
            _ = try await fixture.store.load(
                id: fixture.session.id,
                ownerUserID: identity.userID
            )
            XCTFail("A committed deletion must hide persisted data")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }
    }

    func testReloadCannotRepublishSessionDeletedAfterPublicationSnapshot() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let publicationPreparation = ReloadPreparationGate()
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([1]).write(to: source)
        _ = try await store.create(session, sourceURL: source)
        let publicationSnapshotsPrepared = expectation(
            description: "initial and suspended reload reached publication preparation"
        )
        publicationSnapshotsPrepared.expectedFulfillmentCount = 2
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            reloadPublicationPreparation: {
                publicationSnapshotsPrepared.fulfill()
                await publicationPreparation.pauseIfNeeded()
            }
        )
        await coordinator.reload()
        XCTAssertEqual(coordinator.sessions.map(\.id), [session.id])
        let identity = try await currentIdentity(userCore)
        let request = try await deletionRequest(
            coordinator,
            sessionID: session.id,
            identity: identity
        )
        await publicationPreparation.beginBlocking()
        let reload = Task { await coordinator.reload() }
        let arrival = await XCTWaiter().fulfillment(
            of: [publicationSnapshotsPrepared],
            timeout: 1
        )
        guard arrival == .completed else {
            reload.cancel()
            await publicationPreparation.release()
            await reload.value
            XCTFail("Reload did not reach publication preparation")
            return
        }

        try await coordinator.deleteSession(request)

        XCTAssertNil(coordinator.session(id: session.id))
        do {
            _ = try await store.load(id: session.id, ownerUserID: identity.userID)
            XCTFail("Deletion must remain committed while reload is suspended")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }
        await publicationPreparation.release()
        await reload.value

        XCTAssertNil(coordinator.session(id: session.id))
        XCTAssertNil(coordinator.pathsBySessionID[session.id])
    }

    func testReloadCannotCapturePublicationFenceAfterAdmittedDeletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let schedulerCapture = ReloadPreparationGate()
        let deletionBarrier = DeletionBarrierProbe()
        let registry = RecordingFinalizationRegistry { _, _ in
            await deletionBarrier.reach()
        }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let identity = try await currentIdentity(userCore)
        let session = makeSession(owner: identity.userID, cardThumbnailFileName: "session.png")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([1]).write(to: source)
        let paths = try await store.create(session, sourceURL: source)
        try Data([2]).write(to: paths.thumbnails.appendingPathComponent("session.png"))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordingFinalizationRegistry: registry,
            reloadSchedulerTaskCapturePreparation: {
                await schedulerCapture.pauseIfNeeded()
            }
        )
        await coordinator.reload()
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        await registry.register(
            finalization.handle,
            sessionID: session.id,
            identity: identity
        )
        let request = try await deletionRequest(
            coordinator,
            sessionID: session.id,
            identity: identity
        )
        await schedulerCapture.beginBlocking()
        let reload = Task { await coordinator.reload() }
        await schedulerCapture.waitUntilBlocked()
        let deletion = Task { try await coordinator.deleteSession(request) }
        await deletionBarrier.waitUntilReached()

        await schedulerCapture.release()
        await reload.value
        XCTAssertEqual(coordinator.sessions.map(\.id), [session.id])
        await finalization.succeed()
        try await deletion.value
        XCTAssertNil(coordinator.session(id: session.id))

        XCTAssertNil(coordinator.session(id: session.id))
        XCTAssertNil(coordinator.pathsBySessionID[session.id])
    }

    func testRecordingFinalizationSettlementWaitsAcrossUserGenerationsAndTreatsFailureAsTerminal()
        async throws
    {
        let registry = RecordingFinalizationRegistry()
        let sessionID = UUID()
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        await registry.register(
            finalization.handle,
            sessionID: sessionID,
            identity: UserSessionIdentity(userID: "user-a", generation: 1)
        )
        let completion = CompletionProbe()
        let wait = Task {
            await registry.waitUntilSettled(sessionID: sessionID, ownerUserID: "user-a")
            await completion.markCompleted()
        }

        await Task.yield()
        let completedBeforeTerminalResult = await completion.isCompleted
        XCTAssertFalse(completedBeforeTerminalResult)
        await finalization.fail()
        await wait.value

        let completedAfterTerminalResult = await completion.isCompleted
        XCTAssertTrue(completedAfterTerminalResult)
    }

    func testThumbnailCacheRemovesOnlyExactKey() async throws {
        let cache = AnalysisSessionThumbnailCache()
        let url = URL(fileURLWithPath: "/tmp/session-thumbnail.png")
        let target = AnalysisSessionThumbnailKey(url: url, revision: 1)
        let other = AnalysisSessionThumbnailKey(url: url, revision: 2)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        let prepared = AnalysisSessionThumbnailPreparedImage(image: image)
        cache.store(prepared, for: target)
        cache.store(prepared, for: other)

        cache.remove(target)

        XCTAssertNil(cache.image(for: target))
        XCTAssertNotNil(cache.image(for: other))
    }

    func testDeletingActiveAnalysisIgnoresCallerCancellationAndDrainsWorkerBeforeMove()
        async throws
    {
        let runner = SuspendedAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, _ in try await runner.run() }
        fixture.coordinator.enterSession(fixture.session.id)
        await runner.waitForInvocationCount(1)
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: fixture.session.id,
            identity: identity
        )
        let completion = CompletionProbe()
        let deletion = Task {
            try await fixture.coordinator.deleteSession(request)
            await completion.markCompleted()
        }

        await Task.yield()
        deletion.cancel()
        let persistedWhileWorkerBlocked = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: identity.userID
        )
        XCTAssertEqual(persistedWhileWorkerBlocked.id, fixture.session.id)
        let completedWhileWorkerBlocked = await completion.value()
        XCTAssertFalse(completedWhileWorkerBlocked)

        await runner.release(index: 0)
        try await deletion.value

        let completedAfterWorkerDrain = await completion.value()
        XCTAssertTrue(completedAfterWorkerDrain)
        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
    }

    func testLateAnalyzerCallbacksCannotRewriteOrRepublishCommittedDeletion() async throws {
        let runner = SuspendedAnalysisProbe()
        let callbacks = CapturedCallbacksProbe()
        let fixture = try await makeFixture { _, _, _, captured in
            await callbacks.capture(captured)
            try await runner.run()
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await runner.waitForInvocationCount(1)
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: fixture.session.id,
            identity: identity
        )
        let deletion = Task { try await fixture.coordinator.deleteSession(request) }
        await runner.release(index: 0)
        try await deletion.value

        await callbacks.emit(Self.lateProgress)
        try? await callbacks.commit(makeEmptyResult())
        await Task.yield()

        XCTAssertNil(fixture.coordinator.session(id: fixture.session.id))
        do {
            _ = try await fixture.store.load(
                id: fixture.session.id,
                ownerUserID: identity.userID
            )
            XCTFail("Late callbacks must not recreate persisted state")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }
    }

    func testDeletingQueuedSessionNeverRunsItAndDoesNotDisturbCurrentSession() async throws {
        let fixture = try await makePriorityFixture(count: 2)
        let current = fixture.sessions[0]
        let queued = fixture.sessions[1]
        fixture.coordinator.enterSession(current.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(queued.id)
        await fixture.coordinator.waitForScheduling()
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: queued.id,
            identity: identity
        )

        try await fixture.coordinator.deleteSession(request)

        let invocationIDs = await fixture.runner.invocationIDs
        XCTAssertFalse(invocationIDs.contains(queued.id))
        XCTAssertNotNil(fixture.coordinator.session(id: current.id))
        XCTAssertNil(fixture.coordinator.session(id: queued.id))
    }

    func testDeletionCannotMoveAlreadyCancellingSessionDuringWorkerHandoff() async throws {
        let handoff = WorkerHandoffGate()
        let move = RecordedMoveObservationProbe()
        let moveStarted = expectation(description: "session directory move started")
        moveStarted.isInverted = true
        let fixture = try await makePriorityFixture(
            sessions: [makeSession(owner: "user-a"), makeSession(owner: "user-a")],
            sessionDirectoryMove: { fileManager, source, destination in
                moveStarted.fulfill()
                try move.move(fileManager: fileManager, input: source, source: destination)
            },
            workerHandoffPreparation: { lease in
                await handoff.wait(lease: lease)
            }
        )
        let target = fixture.sessions[0]
        let higherPriority = fixture.sessions[1]
        fixture.coordinator.enterSession(target.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(higherPriority.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(target.id, with: .failure)
        await handoff.waitUntilBlocked(sessionID: target.id)
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: target.id,
            identity: identity
        )
        let deletion = Task { try await fixture.coordinator.deleteSession(request) }

        await fulfillment(of: [moveStarted], timeout: 0.1)
        XCTAssertEqual(move.invocationCount, 0)

        await handoff.release()
        try await deletion.value
        await fixture.runner.waitForInvocationCount(2)

        XCTAssertEqual(move.invocationCount, 1)
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [target.id, higherPriority.id])
    }

    func testDeletingPendingHigherPrioritySessionWaitsForSuspendedStartValidation()
        async throws
    {
        let current = makeSession(owner: "user-a")
        let higherPriority = makeSession(owner: "user-a")
        let validation = WorkerStartValidationGate(sessionID: higherPriority.id)
        let move = RecordedMoveObservationProbe()
        let moveStarted = expectation(description: "session directory move started")
        moveStarted.isInverted = true
        let fixture = try await makePriorityFixture(
            sessions: [current, higherPriority],
            sessionDirectoryMove: { fileManager, source, destination in
                moveStarted.fulfill()
                try move.move(fileManager: fileManager, input: source, source: destination)
            },
            workerStartValidation: { scheduler, lease in
                await validation.validate(scheduler: scheduler, lease: lease)
            }
        )
        fixture.coordinator.enterSession(current.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(higherPriority.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(current.id, with: .failure)
        await validation.waitUntilBlocked()
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: higherPriority.id,
            identity: identity
        )
        let deletion = Task { try await fixture.coordinator.deleteSession(request) }

        await fulfillment(of: [moveStarted], timeout: 0.1)
        XCTAssertEqual(move.invocationCount, 0)

        await validation.release()
        try await deletion.value
        await fixture.runner.waitForInvocationCount(2)

        XCTAssertEqual(move.invocationCount, 1)
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [current.id, current.id])
    }

    func testDeletingDownloadingSessionDrainsPreparationAndNeverInvokesAnalyzer() async throws {
        let source = GatedCoordinatorPhotoSource()
        let runner = NonblockingAnalysisProbe()
        let fixture = try await makeProvisionalFixture(
            source: source,
            runner: { url, _, _, _ in await runner.run(sourceURL: url) }
        )
        let sessionID = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(
                id: "asset-a",
                creationDate: Date(timeIntervalSince1970: 1_000),
                duration: 10
            ),
            thumbnailData: nil
        )
        fixture.coordinator.enterSession(sessionID)
        await source.waitUntilStarted()
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: sessionID,
            identity: identity
        )
        let deletion = Task { try await fixture.coordinator.deleteSession(request) }

        await Task.yield()
        _ = try await fixture.store.load(id: sessionID, ownerUserID: identity.userID)
        await source.release()
        try await deletion.value

        let runnerInvocationCount = await runner.invocationCount
        XCTAssertEqual(runnerInvocationCount, 0)
        XCTAssertNil(fixture.coordinator.session(id: sessionID))
    }

    func testDeletingFailedPriorityAndCompletedSessions() async throws {
        for state in [AnalysisSessionState.failed, .completed] {
            let fixture = try await makeFixture { _, _, _, _ in }
            var target = fixture.session
            target.state = state
            target.failureKind = state == .failed ? .analysis : nil
            try await fixture.store.save(
                target,
                expectedOwnerUserID: target.ownerUserID
            )
            await fixture.coordinator.reload()
            if state == .failed {
                fixture.coordinator.enterSession(target.id)
                await fixture.coordinator.waitForScheduling()
            }
            let identity = try await currentIdentity(fixture.userCore)
            let request = try await deletionRequest(
                fixture.coordinator,
                sessionID: target.id,
                identity: identity
            )

            try await fixture.coordinator.deleteSession(request)

            XCTAssertNil(fixture.coordinator.session(id: target.id))
        }
    }

    func testDeletingCompletedSessionClearsCompletionWithoutAffectingRestoredWorker()
        async throws
    {
        let fixture = try await makePriorityFixture(count: 2)
        let restored = fixture.sessions[0]
        let completed = fixture.sessions[1]
        fixture.coordinator.enterSession(restored.id)
        await fixture.runner.waitForInvocationCount(1)
        fixture.coordinator.enterSession(completed.id)
        await fixture.coordinator.waitForScheduling()
        await fixture.runner.resolve(restored.id, with: .failure)
        await fixture.runner.waitForInvocationCount(2)
        await fixture.runner.resolve(completed.id, with: .completed(makeResultWithClip()))
        await fixture.runner.waitForInvocationCount(3)
        XCTAssertEqual(fixture.coordinator.completedSessionID, completed.id)
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: completed.id,
            identity: identity
        )

        try await fixture.coordinator.deleteSession(request)

        XCTAssertNil(fixture.coordinator.completedSessionID)
        XCTAssertNil(fixture.coordinator.session(id: completed.id))
        XCTAssertNotNil(fixture.coordinator.session(id: restored.id))
        let invocations = await fixture.runner.invocationIDs
        XCTAssertEqual(invocations, [restored.id, completed.id, restored.id])
    }

    func testDeletionWaitsForPriorGenerationRecordingFinalizerAndFailsClosedOnRelogin()
        async throws
    {
        let events = SessionDeletionDrainEventProbe()
        let completion = CompletionProbe()
        let registry = RecordingFinalizationRegistry(waitObservation: { _, _, event in
            switch event {
            case .handlesCaptured(let count):
                events.record(.writerHandlesCaptured(count))
            case .handleWaitRegistered:
                events.record(.writerHandleWaitRegistered)
            case .completed:
                events.record(.writerDrainCompleted)
            }
        })
        let fixture = try await makeFixture(
            sessionDirectoryMove: { fileManager, source, destination in
                events.record(.storeMove)
                try fileManager.moveItem(at: source, to: destination)
            },
            recordingFinalizationRegistry: registry,
            runner: { _, _, _, _ in }
        )
        let identity = try await currentIdentity(fixture.userCore)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        await registry.register(
            finalization.handle,
            sessionID: fixture.session.id,
            identity: UserSessionIdentity(
                userID: identity.userID,
                generation: identity.generation &- 1
            )
        )
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: fixture.session.id,
            identity: identity
        )
        let deletion = Task {
            do {
                try await fixture.coordinator.deleteSession(request)
                XCTFail("A replacement identity must fence the destructive commit")
            } catch {
                XCTAssertEqual(error as? AnalysisSessionCoordinatorError, .staleUser)
            }
            await completion.markCompleted()
        }

        var eventIterator = events.stream.makeAsyncIterator()
        let handlesCapturedEvent = await eventIterator.next()
        XCTAssertEqual(handlesCapturedEvent, .writerHandlesCaptured(1))
        let handleWaitRegisteredEvent = await eventIterator.next()
        XCTAssertEqual(handleWaitRegisteredEvent, .writerHandleWaitRegistered)

        XCTAssertEqual(
            events.values,
            [.writerHandlesCaptured(1), .writerHandleWaitRegistered]
        )
        let completedBeforeWriterRelease = await completion.value()
        XCTAssertFalse(completedBeforeWriterRelease)
        _ = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: identity.userID
        )
        await fixture.userCore.clearSession()
        await fixture.userCore.update(user: User(id: identity.userID))
        events.record(.writerTerminalReleased)
        await finalization.succeed()
        await deletion.value

        let completedAfterWriterRelease = await completion.value()
        XCTAssertTrue(completedAfterWriterRelease)
        XCTAssertEqual(
            events.values,
            [
                .writerHandlesCaptured(1),
                .writerHandleWaitRegistered,
                .writerTerminalReleased,
                .writerDrainCompleted,
            ]
        )
        XCTAssertNotNil(fixture.coordinator.session(id: fixture.session.id))
        _ = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: identity.userID
        )
    }

    func testDeletionCancelsAndDrainsThumbnailTaskBeforeMovingSession() async throws {
        let thumbnail = ThumbnailDataGate()
        let events = SessionDeletionDrainEventProbe()
        let completion = CompletionProbe()
        let fixture = try await makeProvisionalFixture(
            sessionDirectoryMove: { fileManager, source, destination in
                events.record(.storeMove)
                try fileManager.moveItem(at: source, to: destination)
            },
            thumbnailDataPreparation: { data in await thumbnail.prepare(data) },
            thumbnailTaskWaitObservation: { event in
                switch event {
                case .beforeAwait:
                    events.record(.thumbnailAwaitStarted)
                case .afterAwait:
                    events.record(.thumbnailAwaitCompleted)
                }
            }
        )
        let sessionID = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(
                id: "asset-a",
                creationDate: Date(timeIntervalSince1970: 1_000),
                duration: 10
            ),
            thumbnailData: Data([1, 2, 3])
        )
        await thumbnail.waitUntilStarted()
        let identity = try await currentIdentity(fixture.userCore)
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: sessionID,
            identity: identity
        )
        let deletion = Task {
            try await fixture.coordinator.deleteSession(request)
            await completion.markCompleted()
        }

        await thumbnail.waitUntilCancelled()
        var eventIterator = events.stream.makeAsyncIterator()
        let thumbnailAwaitStartedEvent = await eventIterator.next()
        XCTAssertEqual(thumbnailAwaitStartedEvent, .thumbnailAwaitStarted)

        XCTAssertEqual(events.values, [.thumbnailAwaitStarted])
        let completedBeforeThumbnailRelease = await completion.value()
        XCTAssertFalse(completedBeforeThumbnailRelease)
        _ = try await fixture.store.load(id: sessionID, ownerUserID: identity.userID)
        events.record(.thumbnailTerminalReleased)
        await thumbnail.release()
        try await deletion.value

        XCTAssertEqual(
            events.values,
            [
                .thumbnailAwaitStarted,
                .thumbnailTerminalReleased,
                .thumbnailAwaitCompleted,
                .storeMove,
            ]
        )
        let completedAfterThumbnailRelease = await completion.value()
        XCTAssertTrue(completedAfterThumbnailRelease)
        XCTAssertNil(fixture.coordinator.session(id: sessionID))
    }

    func testStoreMoveFailureKeepsPublishedPathAndPersistedSession() async throws {
        let runner = SuspendedAnalysisProbe()
        let fixture = try await makeFixture(
            sessionDirectoryMove: { _, _, _ in throw CoordinatorRunnerFailure.expected },
            runner: { _, _, _, _ in try await runner.run() }
        )
        let identity = try await currentIdentity(fixture.userCore)
        let originalPath = fixture.coordinator.pathsBySessionID[fixture.session.id]
        let request = try await deletionRequest(
            fixture.coordinator,
            sessionID: fixture.session.id,
            identity: identity
        )

        do {
            try await fixture.coordinator.deleteSession(request)
            XCTFail("A failed move must not publish deletion")
        } catch {
            XCTAssertNotNil(fixture.coordinator.session(id: fixture.session.id))
            XCTAssertEqual(
                fixture.coordinator.pathsBySessionID[fixture.session.id]?.directory,
                originalPath?.directory
            )
            _ = try await fixture.store.load(
                id: fixture.session.id,
                ownerUserID: identity.userID
            )
        }
        XCTAssertEqual(fixture.coordinator.pendingSessionDeletionFenceCount, 0)

        fixture.coordinator.enterSession(fixture.session.id)
        await runner.waitForInvocationCount(1)
        XCTAssertNotNil(
            fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id)
        )
        await runner.release(index: 0)
    }

    func testSuccessfulDeletionEvictsMatchingThumbnailCacheWithoutEvictingOtherRevision()
        async throws
    {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a", cardThumbnailFileName: "session.png")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([1]).write(to: source)
        let paths = try await store.create(session, sourceURL: source)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        try XCTUnwrap(image.pngData()).write(
            to: paths.thumbnails.appendingPathComponent("session.png")
        )
        let cache = AnalysisSessionThumbnailCache()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            thumbnailImageCache: cache
        )
        await coordinator.reload()
        let targetKey = AnalysisSessionThumbnailKey(
            url: paths.thumbnails.appendingPathComponent("session.png"),
            revision: 1
        )
        let otherKey = AnalysisSessionThumbnailKey(url: targetKey.url, revision: 2)
        let prepared = AnalysisSessionThumbnailPreparedImage(image: image)
        let preparedTarget = await cache.prepare(targetKey)
        cache.store(prepared, for: otherKey)
        XCTAssertNotNil(preparedTarget)
        XCTAssertNotNil(cache.image(for: targetKey))
        let identity = try await currentIdentity(userCore)
        let request = try await deletionRequest(
            coordinator,
            sessionID: session.id,
            identity: identity
        )

        try await coordinator.deleteSession(request)

        XCTAssertNil(cache.image(for: targetKey))
        XCTAssertNotNil(cache.image(for: otherKey))
    }

    private func currentIdentity(_ userCore: UserCore) async throws -> UserSessionIdentity {
        let identity = await userCore.currentIdentity()
        return try XCTUnwrap(identity)
    }

    private func deletionRequest(
        _ coordinator: AnalysisSessionCoordinator,
        sessionID: UUID,
        identity: UserSessionIdentity
    ) async throws -> AnalysisSessionDeletionRequest {
        let request = await coordinator.deletionRequest(for: sessionID, identity: identity)
        return try XCTUnwrap(request)
    }

    private func makeFixture(
        fileManager: FileManager = .default,
        manifestReplacement: AnalysisSessionStore.ManifestReplacement? = nil,
        sessionDirectoryMove: @escaping AnalysisSessionStore.SessionDirectoryMove = {
            fileManager, source, destination in
            try fileManager.moveItem(at: source, to: destination)
        },
        persistencePreparation: @escaping AnalysisSessionCoordinator.PersistencePreparation = {
            _, _ in
        },
        recordingFinalizationRegistry: RecordingFinalizationRegistry = RecordingFinalizationRegistry(),
        thumbnailImageCache: AnalysisSessionThumbnailCache = AnalysisSessionThumbnailCache(),
        guideStateClearing: @escaping AnalysisSessionCoordinator.GuideStateClearing = { _ in },
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        session: AnalysisSession,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store: AnalysisSessionStore
        if let manifestReplacement {
            store = AnalysisSessionStore(
                rootURL: root,
                fileManager: fileManager,
                manifestReplacement: manifestReplacement,
                sessionDirectoryMove: sessionDirectoryMove
            )
        } else {
            store = AnalysisSessionStore(
                rootURL: root,
                fileManager: fileManager,
                sessionDirectoryMove: sessionDirectoryMove
            )
        }
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: source)
        _ = try await store.create(session, sourceURL: source)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordingFinalizationRegistry: recordingFinalizationRegistry,
            persistencePreparation: persistencePreparation,
            guideStateClearing: guideStateClearing,
            fileManager: fileManager,
            thumbnailImageCache: thumbnailImageCache,
            analysisRunner: runner
        )
        await coordinator.reload()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, session, root, userCore)
    }

    private func makeRecordedPreparationFixture(
        inspection: RecordedSourceInspection = RecordedSourceInspection(
            videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(10))],
            audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(10))],
            byteCount: 3,
            modificationDate: Date(timeIntervalSince1970: 3_000)
        ),
        sourceInspection: RecordedSourcePreparationService.SourceInspection? = nil,
        fileManager: FileManager = .default,
        finalizationRegistry: RecordingFinalizationRegistry = RecordingFinalizationRegistry(),
        finalizationBackgroundTasks: RecordingFinalizationBackgroundTasks = .live,
        recordedAnalysisStartPreparation: @escaping
            AnalysisSessionCoordinator.RecordedAnalysisStartPreparation = {},
        thumbnailImageCache: AnalysisSessionThumbnailCache = AnalysisSessionThumbnailCache(),
        recordedSourceMove: @escaping AnalysisSessionStore.RecordedSourceMove = {
            fileManager, input, source in
            try fileManager.moveItem(at: input, to: source)
        },
        thumbnailGeneration: @escaping AnalysisSessionCoordinator.RecordedThumbnailGeneration = {
            _, _, _ in
        },
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner = { _, _, _, _ in }
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(
            rootURL: root,
            fileManager: fileManager,
            recordedSourceMove: recordedSourceMove
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            recordedSourcePreparationService: RecordedSourcePreparationService(
                inspectSource: sourceInspection ?? { _ in inspection }
            ),
            recordingFinalizationRegistry: finalizationRegistry,
            recordingFinalizationBackgroundTasks: finalizationBackgroundTasks,
            recordedAnalysisStartPreparation: recordedAnalysisStartPreparation,
            recordedThumbnailGeneration: thumbnailGeneration,
            fileManager: fileManager,
            thumbnailImageCache: thumbnailImageCache,
            analysisRunner: runner
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, root, userCore)
    }

    private func makeRecordedPreparation(
        fixture: (
            coordinator: AnalysisSessionCoordinator,
            store: AnalysisSessionStore,
            root: URL,
            userCore: UserCore
        ),
        finalization: RecordingFinalizationTestDriver,
        provisionalDuration: CMTime,
        bytes: Data = Data([1, 2, 3]),
        terminalEvent: RecordingTerminalEvent = RecordingTerminalEvent(reason: .userStop)
    ) async throws -> CameraUploadPreparation {
        let identityValue = await fixture.userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        let draft = try await fixture.coordinator.createRecordingDraft(
            startedAt: Date(timeIntervalSince1970: 2_000),
            identity: identity
        )
        try bytes.write(to: draft.output)
        let reservationValue = await fixture.coordinator.beginCameraReservation()
        let reservation = try XCTUnwrap(reservationValue)
        return CameraUploadPreparation(
            draftPaths: draft,
            finalizationHandle: finalization.handle,
            reservation: reservation,
            terminalEvent: terminalEvent,
            stopBoundary: recordedTime(20),
            provisionalDuration: provisionalDuration
        )
    }

    private func makePriorityFixture(
        count: Int
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        sessions: [AnalysisSession],
        runner: ControlledPriorityAnalysisRunner,
        scheduler: AnalysisExecutionScheduler,
        root: URL,
        userCore: UserCore
    ) {
        try await makePriorityFixture(
            sessions: (0..<count).map { _ in makeSession(owner: "user-a") }
        )
    }

    private func makePriorityFixture(
        sessions: [AnalysisSession],
        fileManager: FileManager = .default,
        sessionDirectoryMove: @escaping AnalysisSessionStore.SessionDirectoryMove = {
            fileManager, source, destination in
            try fileManager.moveItem(at: source, to: destination)
        },
        workerHandoffPreparation: @escaping
            AnalysisSessionCoordinator.WorkerHandoffPreparation = { _ in },
        workerStartValidation: @escaping
            AnalysisSessionCoordinator.WorkerStartValidation = { scheduler, lease in
                await scheduler.isCurrent(lease)
            }
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        sessions: [AnalysisSession],
        runner: ControlledPriorityAnalysisRunner,
        scheduler: AnalysisExecutionScheduler,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(
            rootURL: root,
            fileManager: fileManager,
            sessionDirectoryMove: sessionDirectoryMove
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (index, session) in sessions.enumerated() {
            let source = root.appendingPathComponent("source-\(index).mov")
            try Data([0, 1, UInt8(index)]).write(to: source)
            _ = try await store.create(session, sourceURL: source)
        }
        let runner = ControlledPriorityAnalysisRunner()
        let scheduler = AnalysisExecutionScheduler()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            workerHandoffPreparation: workerHandoffPreparation,
            workerStartValidation: workerStartValidation,
            fileManager: fileManager,
            scheduler: scheduler,
            analysisRunner: { source, _, _, callbacks in
                try await runner.run(sourceURL: source, callbacks: callbacks)
            }
        )
        await coordinator.reload()
        addTeardownBlock {
            await runner.releaseAll()
            try? FileManager.default.removeItem(at: root)
        }
        return (coordinator, store, sessions, runner, scheduler, root, userCore)
    }

    private func addPersistedSession(
        _ session: AnalysisSession,
        coordinator: AnalysisSessionCoordinator,
        root: URL
    ) async throws {
        let setupStore = AnalysisSessionStore(rootURL: root)
        if session.resolvedSourceAvailability == .photoAsset {
            _ = try await setupStore.createProvisional(session)
        } else {
            let source = root.appendingPathComponent("source-\(session.id.uuidString).mov")
            try Data([3, 2, 1]).write(to: source)
            _ = try await setupStore.create(session, sourceURL: source)
        }
        await coordinator.reload()
    }

    private func makeProvisionalFixture(
        source: any PhotoLibraryVideoServing = SuccessfulCoordinatorPhotoSource(),
        validator: any VideoValidating = CoordinatorVideoValidator(),
        fileManager: FileManager = .default,
        sessionDirectoryMove: @escaping AnalysisSessionStore.SessionDirectoryMove = {
            fileManager, source, destination in
            try fileManager.moveItem(at: source, to: destination)
        },
        thumbnailImageCache: AnalysisSessionThumbnailCache = AnalysisSessionThumbnailCache(),
        thumbnailDataPreparation: @escaping AnalysisSessionCoordinator.ThumbnailDataPreparation = { $0 },
        thumbnailTaskWaitObservation: @escaping
            AnalysisSessionCoordinator.ThumbnailTaskWaitObservation = { _ in },
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner = { _, _, _, _ in }
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(
            rootURL: root,
            fileManager: fileManager,
            sessionDirectoryMove: sessionDirectoryMove
        )
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            sourcePreparationService: VideoSourcePreparationService(
                source: source,
                validator: validator
            ),
            thumbnailDataPreparation: thumbnailDataPreparation,
            thumbnailTaskWaitObservation: thumbnailTaskWaitObservation,
            fileManager: fileManager,
            thumbnailImageCache: thumbnailImageCache,
            analysisRunner: runner
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, root, userCore)
    }

    private func makeClip() -> AnalysisSessionClip {
        AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
            ),
            memberHitIDs: [],
            thumbnailFileName: "clip.png",
            cachedExportFileName: "clip.mov"
        )
    }

    private func makeEmptyResult() -> TennisVideoAnalysisResult {
        TennisVideoAnalysisResult(
            originalDuration: CMTime(seconds: 10, preferredTimescale: 600),
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: .zero,
            deadDuration: CMTime(seconds: 10, preferredTimescale: 600),
            reviewReductionFraction: 1,
            detectionReport: .init(hits: [], lowConfidenceCandidates: [])
        )
    }

    private func makeResult(hitCount: Int) -> TennisVideoAnalysisResult {
        let hits = (0..<hitCount).map { index in
            TennisVideoAnalysisHit(
                timeRange: CMTimeRange(
                    start: CMTime(seconds: Double(index), preferredTimescale: 600),
                    duration: CMTime(seconds: 0.1, preferredTimescale: 600)
                ),
                confidence: 0.9,
                label: "Hit \(index)"
            )
        }
        return TennisVideoAnalysisResult(
            originalDuration: CMTime(seconds: 10, preferredTimescale: 600),
            hits: hits,
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: .zero,
            deadDuration: CMTime(seconds: 10, preferredTimescale: 600),
            reviewReductionFraction: 1,
            detectionReport: .init(hits: [], lowConfidenceCandidates: [])
        )
    }

    private func makeResultWithClip() -> TennisVideoAnalysisResult {
        let range = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 1, preferredTimescale: 600)
        )
        return TennisVideoAnalysisResult(
            originalDuration: CMTime(seconds: 10, preferredTimescale: 600),
            hits: [],
            clips: [
                TennisVideoAnalysisClip(
                    displayOrder: 1,
                    sourceRange: range,
                    memberHitIDs: [],
                    thumbnailURL: URL(fileURLWithPath: "/tmp/clip-0001.png")
                )
            ],
            keepRanges: [range],
            removedRanges: [],
            activeDuration: range.duration,
            deadDuration: CMTime(seconds: 9, preferredTimescale: 600),
            reviewReductionFraction: 0.9,
            detectionReport: .init(hits: [], lowConfidenceCandidates: [])
        )
    }

    nonisolated private static let lateProgress = TennisVideoAnalysisProgress(
        stage: .detectingBallHits,
        stageFraction: 0,
        detectedHitCount: 99,
        clipCount: 99
    )

    private func assertCompleted(
        _ fixture: (
            coordinator: AnalysisSessionCoordinator,
            store: AnalysisSessionStore,
            session: AnalysisSession,
            root: URL,
            userCore: UserCore
        )
    ) async throws {
        let visible = try XCTUnwrap(fixture.coordinator.session(id: fixture.session.id))
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(visible.state, .completed)
        XCTAssertEqual(visible.overallFraction, 1)
        XCTAssertEqual(persisted, visible)
    }

    private func makeSession(
        owner: String,
        cardThumbnailFileName: String? = nil
    ) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: owner,
            title: "Morning Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: cardThumbnailFileName,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Preparing video",
            stageFraction: 0,
            overallFraction: 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )
    }

    private func makeFailedBlocker() -> AnalysisSession {
        var blocker = makeSession(owner: "user-a")
        blocker.state = .failed
        blocker.failureKind = .analysis
        blocker.sourceAvailability = .photoAsset
        blocker.sourceAssetIdentifier = "blocker"
        return blocker
    }

    private func thumbnailSnapshot(of view: UIView, size: CGSize) throws -> Data {
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        return try XCTUnwrap(image.pngData())
    }

    private func waitForThumbnailSnapshot(
        of view: UIView,
        size: CGSize,
        differentFrom baseline: Data
    ) async throws -> Data {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        var snapshot = try thumbnailSnapshot(of: view, size: size)
        while snapshot == baseline, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
            snapshot = try thumbnailSnapshot(of: view, size: size)
        }
        XCTAssertNotEqual(snapshot, baseline)
        return snapshot
    }

}

private final class SessionThumbnailViewLoaderProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let images: [UIImage]
    private var count = 0
    private var didLoadOnMainThread = false

    init(images: [UIImage]) {
        precondition(!images.isEmpty)
        self.images = images
    }

    var invocationCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    var loadedOnMainThread: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didLoadOnMainThread
    }

    func load(_ _: URL) -> AnalysisSessionThumbnailPreparedImage? {
        lock.lock()
        count += 1
        didLoadOnMainThread = didLoadOnMainThread || Thread.isMainThread
        let invocation = count
        let image = images[min(invocation - 1, images.count - 1)]
        lock.unlock()
        return AnalysisSessionThumbnailPreparedImage(image: image)
    }

    func waitForInvocationCount(_ expected: Int) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while invocationCount < expected, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return invocationCount >= expected
    }
}

private actor ControlledPriorityAnalysisRunner {
    enum Outcome: Sendable {
        case completed(TennisVideoAnalysisResult)
        case failure
    }

    private(set) var invocationIDs: [UUID] = []
    private(set) var maximumConcurrentInvocations = 0
    private var concurrentInvocations = 0
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var outcomes: [Int: Outcome] = [:]
    private var callbacks: [Int: AnalysisSessionCoordinator.AnalysisCallbacks] = [:]
    private var invocationWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]

    func run(
        sourceURL: URL,
        callbacks: AnalysisSessionCoordinator.AnalysisCallbacks
    ) async throws {
        guard let sessionID = UUID(
            uuidString: sourceURL.deletingLastPathComponent().lastPathComponent
        ) else {
            throw CoordinatorRunnerFailure.invalidSessionPath
        }

        let index = invocationIDs.count
        invocationIDs.append(sessionID)
        self.callbacks[index] = callbacks
        concurrentInvocations += 1
        maximumConcurrentInvocations = max(maximumConcurrentInvocations, concurrentInvocations)
        invocationWaiters.removeValue(forKey: invocationIDs.count)?.forEach { $0.resume() }
        defer {
            concurrentInvocations -= 1
            self.callbacks[index] = nil
        }

        await withCheckedContinuation { continuations[index] = $0 }
        try Task.checkCancellation()
        switch outcomes.removeValue(forKey: index) ?? .failure {
        case .completed(let result):
            try await callbacks.commit(result)
        case .failure:
            throw CoordinatorRunnerFailure.expected
        }
    }

    func waitForInvocationCount(_ count: Int) async {
        if invocationIDs.count >= count { return }
        await withCheckedContinuation { invocationWaiters[count, default: []].append($0) }
    }

    func resolve(_ sessionID: UUID, with outcome: Outcome) {
        guard let index = invocationIDs.indices.first(where: {
            invocationIDs[$0] == sessionID && continuations[$0] != nil
        }) else { return }
        outcomes[index] = outcome
        continuations.removeValue(forKey: index)?.resume()
    }

    func commitIsRejected(
        _ sessionID: UUID,
        result: TennisVideoAnalysisResult
    ) async -> Bool {
        guard let index = invocationIDs.indices.last(where: {
            invocationIDs[$0] == sessionID && callbacks[$0] != nil
        }), let callbacks = callbacks[index] else { return false }
        do {
            try await callbacks.commit(result)
            return false
        } catch {
            return true
        }
    }

    func releaseAll() {
        for index in continuations.keys {
            outcomes[index] = .failure
        }
        let pending = continuations.values
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }
}

private actor SuspendedAnalysisProbe {
    private(set) var invocationCount = 0
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var invocationWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]

    func run() async throws {
        let index = invocationCount
        invocationCount += 1
        invocationWaiters.removeValue(forKey: invocationCount)?.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            continuations[index] = continuation
        }
        try Task.checkCancellation()
    }

    func release(index: Int) {
        continuations.removeValue(forKey: index)?.resume()
    }

    func releaseAll() {
        let pending = continuations.values
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func waitForInvocationCount(_ count: Int) async {
        if invocationCount >= count { return }
        await withCheckedContinuation { continuation in
            invocationWaiters[count, default: []].append(continuation)
        }
    }
}

private actor ProgressPersistenceBarrier {
    private var candidates: [AnalysisSession] = []
    private var candidateWaiters: [Int: CheckedContinuation<AnalysisSession, Never>] = [:]
    private var releaseContinuations: [Int: CheckedContinuation<Void, Never>] = [:]

    func observe(_ candidate: AnalysisSession) async {
        let index = candidates.count
        candidates.append(candidate)
        candidateWaiters.removeValue(forKey: index)?.resume(returning: candidate)
        await withCheckedContinuation { releaseContinuations[index] = $0 }
    }

    func waitForCandidate(at index: Int) async -> AnalysisSession {
        if candidates.indices.contains(index) { return candidates[index] }
        return await withCheckedContinuation { candidateWaiters[index] = $0 }
    }

    func release(at index: Int) {
        releaseContinuations.removeValue(forKey: index)?.resume()
    }
}

private actor PersistenceGate {
    private let targetState: AnalysisSessionState
    private let blocksFirst: Bool
    private(set) var invocationCount = 0
    private var blocked = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(targetState: AnalysisSessionState, blocksFirst: Bool = false) {
        self.targetState = targetState
        self.blocksFirst = blocksFirst
    }

    func observe(previous: AnalysisSession, candidate: AnalysisSession) async {
        _ = previous
        guard candidate.state == targetState else { return }
        invocationCount += 1
        guard blocksFirst, invocationCount == 1 else { return }
        blocked = true
        let waiters = blockedWaiters
        blockedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor RetiredLogoutPersistenceAttemptProbe {
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var invocationCount = 0

    func observe(previous: AnalysisSession, candidate: AnalysisSession) {
        _ = previous
        guard candidate.state == .paused else { return }
        invocationCount += 1
        let ready = waiters.filter { invocationCount >= $0.0 }
        waiters.removeAll { invocationCount >= $0.0 }
        ready.forEach { $0.1.resume() }
    }

    func waitForInvocationCount(_ count: Int) async {
        if invocationCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }
}

private actor DelayedRetiredTeardownGate {
    private var blocked = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func wait() async {
        blocked = true
        blockedWaiters.forEach { $0.resume() }
        blockedWaiters.removeAll()
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor RecordedPromotionGate {
    private var blocked = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func wait() async {
        blocked = true
        let waiters = blockedWaiters
        blockedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor WorkerHandoffGate {
    private var blockedSessionID: UUID?
    private var blockedWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func wait(lease: AnalysisExecutionLease) async {
        blockedSessionID = lease.sessionID
        blockedWaiters.removeValue(forKey: lease.sessionID)?.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked(sessionID: UUID) async {
        if blockedSessionID == sessionID { return }
        await withCheckedContinuation { blockedWaiters[sessionID, default: []].append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor WorkerStartValidationGate {
    private let sessionID: UUID
    private var didBlock = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(sessionID: UUID) {
        self.sessionID = sessionID
    }

    func validate(
        scheduler: AnalysisExecutionScheduler,
        lease: AnalysisExecutionLease
    ) async -> Bool {
        let isCurrent = await scheduler.isCurrent(lease)
        guard lease.sessionID == sessionID, !didBlock else { return isCurrent }
        didBlock = true
        blockedWaiters.forEach { $0.resume() }
        blockedWaiters.removeAll()
        await withCheckedContinuation { releaseContinuation = $0 }
        return isCurrent
    }

    func waitUntilBlocked() async {
        if didBlock { return }
        await withCheckedContinuation { blockedWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor CompletionProbe {
    private(set) var isCompleted = false

    func markCompleted() {
        isCompleted = true
    }

    func value() -> Bool {
        isCompleted
    }
}

private enum SessionDeletionDrainEvent: Equatable, Sendable {
    case writerHandlesCaptured(Int)
    case writerHandleWaitRegistered
    case writerTerminalReleased
    case writerDrainCompleted
    case thumbnailAwaitStarted
    case thumbnailTerminalReleased
    case thumbnailAwaitCompleted
    case storeMove
}

private final class SessionDeletionDrainEventProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let eventStream = AsyncStream<SessionDeletionDrainEvent>.makeStream()
    private var recordedEvents: [SessionDeletionDrainEvent] = []

    var stream: AsyncStream<SessionDeletionDrainEvent> {
        eventStream.stream
    }

    var values: [SessionDeletionDrainEvent] {
        lock.withLock { recordedEvents }
    }

    func record(_ event: SessionDeletionDrainEvent) {
        lock.withLock { recordedEvents.append(event) }
        eventStream.continuation.yield(event)
    }
}

private actor CapturedCallbacksProbe {
    private var callbacks: AnalysisSessionCoordinator.AnalysisCallbacks?

    func capture(_ callbacks: AnalysisSessionCoordinator.AnalysisCallbacks) {
        self.callbacks = callbacks
    }

    func commit(_ result: TennisVideoAnalysisResult) async throws {
        try await callbacks?.commit(result)
    }

    func emit(_ progress: TennisVideoAnalysisProgress) {
        callbacks?.progress(progress)
    }
}

private actor ThumbnailDataGate {
    private var started = false
    private var cancelled = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var cancellationWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func prepare(_ data: Data?) async -> Data? {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withTaskCancellationHandler {
            await withCheckedContinuation { releaseWaiter = $0 }
        } onCancel: {
            Task { await self.markCancelled() }
        }
        return data
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }

    func waitUntilCancelled() async {
        if cancelled { return }
        await withCheckedContinuation { cancellationWaiter = $0 }
    }

    private func markCancelled() {
        cancelled = true
        cancellationWaiter?.resume()
        cancellationWaiter = nil
    }
}

private actor DeletionBarrierProbe {
    private var reached = false
    private var waiter: CheckedContinuation<Void, Never>?

    func reach() {
        reached = true
        waiter?.resume()
        waiter = nil
    }

    func waitUntilReached() async {
        if reached { return }
        await withCheckedContinuation { waiter = $0 }
    }
}

private actor ReloadPreparationGate {
    private var shouldBlock = false
    private var blocked = false
    private var blockedWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func beginBlocking() {
        shouldBlock = true
    }

    func pauseIfNeeded() async {
        guard shouldBlock else { return }
        shouldBlock = false
        blocked = true
        blockedWaiter?.resume()
        blockedWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiter = $0 }
    }

    func release() {
        shouldBlock = false
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private final class RecordingDraftCreationGate: @unchecked Sendable {
    private let starts: AsyncStream<Void>
    private let startsContinuation: AsyncStream<Void>.Continuation
    private let releaseSemaphore = DispatchSemaphore(value: 0)

    init() {
        (starts, startsContinuation) = AsyncStream.makeStream()
    }

    func apply(
        fileManager: FileManager,
        url: URL,
        protection: FileProtectionType
    ) throws {
        startsContinuation.yield()
        releaseSemaphore.wait()
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        try fileManager.setAttributes(
            [.protectionKey: protection],
            ofItemAtPath: url.path
        )
    }

    func waitUntilStarted() async {
        for await _ in starts { return }
    }

    func release() {
        releaseSemaphore.signal()
    }
}

private struct SuccessfulCoordinatorPhotoSource: PhotoLibraryVideoServing {
    let data: Data

    init(data: Data = Data([1, 2, 3])) {
        self.data = data
    }

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        try data.write(to: destinationURL)
        await progress(1)
    }
}

private struct FailingCoordinatorPhotoSource: PhotoLibraryVideoServing {
    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .unknown }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        throw PhotoLibraryVideoServiceError.assetNotFound
    }
}

private struct NetworkFailingCoordinatorPhotoSource: PhotoLibraryVideoServing {
    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .networkRequired }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        throw CoordinatorRunnerFailure.expected
    }
}

private actor GatedCoordinatorPhotoSource: PhotoLibraryVideoServing {
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    nonisolated func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        try Data([1, 2, 3]).write(to: destinationURL)
        await progress(1)
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private struct CoordinatorVideoValidator: VideoValidating {
    let duration: CMTime
    let byteCount: Int64
    let modificationDate: Date

    init(
        duration: CMTime = CMTime(seconds: 10, preferredTimescale: 600),
        byteCount: Int64 = 3,
        modificationDate: Date = Date(timeIntervalSince1970: 1_000)
    ) {
        self.duration = duration
        self.byteCount = byteCount
        self.modificationDate = modificationDate
    }

    func validate(_ url: URL) async throws -> PreparedVideoSource {
        PreparedVideoSource(
            temporaryURL: url,
            duration: duration,
            byteCount: byteCount,
            modificationDate: modificationDate
        )
    }
}

private actor AnalysisStartProbe {
    private(set) var invocationCount = 0
    private var continuation: CheckedContinuation<Void, Never>?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []

    func run(sourceURL: URL) async throws {
        invocationCount += 1
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation = $0 }
        try Task.checkCancellation()
    }

    func waitUntilStarted() async {
        if invocationCount > 0 { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
private final class RecordingFinalizationBackgroundTaskProbe {
    private(set) var beginCount = 0
    private(set) var endCount = 0
    private var expiration: (@MainActor @Sendable () -> Void)?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var rejectsNextAcquisition = false

    var dependencies: RecordingFinalizationBackgroundTasks {
        RecordingFinalizationBackgroundTasks { [weak self] expiration in
            guard let self else { return nil }
            beginCount += 1
            self.expiration = expiration
            let waiters = startWaiters
            startWaiters.removeAll()
            waiters.forEach { $0.resume() }
            if rejectsNextAcquisition {
                rejectsNextAcquisition = false
                self.expiration = nil
                return nil
            }
            return { [weak self] in self?.endCount += 1 }
        }
    }

    func waitUntilStarted() async {
        if beginCount > 0 { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func expire() {
        expiration?()
        expiration = nil
    }

    func rejectNextAcquisition() {
        rejectsNextAcquisition = true
    }
}

private final class RecordingDraftWriteFailOnceProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFail = false
    private(set) var failureCount = 0

    func failNextWrite() {
        lock.withLock { shouldFail = true }
    }

    func write(_ data: Data, to url: URL) throws {
        let fails = lock.withLock { () -> Bool in
            guard shouldFail else { return false }
            shouldFail = false
            failureCount += 1
            return true
        }
        if fails { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }
}

private final class RecordingDraftPersistentWriteFailureProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var isFailing = false
    private(set) var failureCount = 0

    func startFailingWrites() {
        lock.withLock { isFailing = true }
    }

    func allowWrites() {
        lock.withLock { isFailing = false }
    }

    func write(_ data: Data, to url: URL) throws {
        let fails = lock.withLock { () -> Bool in
            guard isFailing else { return false }
            failureCount += 1
            return true
        }
        if fails { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }
}

private actor SuspendedRecordedInspectionProbe {
    private(set) var invocationCount = 0
    private var continuation: CheckedContinuation<Void, Never>?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []

    func inspect() async throws -> RecordedSourceInspection {
        invocationCount += 1
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation = $0 }
        try Task.checkCancellation()
        return RecordedSourceInspection(
            videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
            audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
            byteCount: 3,
            modificationDate: Date(timeIntervalSince1970: 3_000)
        )
    }

    func waitUntilStarted() async {
        if invocationCount > 0 { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private final class RecordedInspectionCountProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0

    var invocationCount: Int { lock.withLock { storedInvocationCount } }

    func inspect() -> RecordedSourceInspection {
        lock.withLock { storedInvocationCount += 1 }
        return RecordedSourceInspection(
            videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
            audioTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(3))],
            byteCount: 3,
            modificationDate: Date(timeIntervalSince1970: 3_000)
        )
    }
}

private actor NonblockingAnalysisProbe {
    private(set) var invocationCount = 0

    func run(sourceURL _: URL) {
        invocationCount += 1
    }
}

private actor RecordedThumbnailGenerationProbe {
    private let data: Data
    private(set) var requestedTimes: [CMTime] = []
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(data: Data) {
        self.data = data
    }

    func generate(sourceURL: URL, destinationURL: URL, requestedTime: CMTime) async throws {
        requestedTimes.append(requestedTime)
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
        try data.write(to: destinationURL, options: .atomic)
    }

    func waitUntilStarted() async {
        if !requestedTimes.isEmpty { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private enum RetryingRecordedMoveError: Error {
    case expected
}

private final class ColdRecordedMoveFailureProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0

    var invocationCount: Int { lock.withLock { storedInvocationCount } }

    func fail() throws -> Never {
        lock.withLock { storedInvocationCount += 1 }
        throw RetryingRecordedMoveError.expected
    }
}

private final class RecordedMoveObservationProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0

    var invocationCount: Int { lock.withLock { storedInvocationCount } }

    func move(fileManager: FileManager, input: URL, source: URL) throws {
        lock.withLock { storedInvocationCount += 1 }
        try fileManager.moveItem(at: input, to: source)
    }
}

private final class RecordedInspectionFailureProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0

    var invocationCount: Int { lock.withLock { storedInvocationCount } }

    func inspect() throws -> RecordedSourceInspection {
        lock.withLock { storedInvocationCount += 1 }
        throw RecordedSourceInspectionFailure.temporarilyUnavailable
    }
}

private final class RecordedProvisionalCreationGateFileManager: FileManager, @unchecked Sendable {
    private let lock = NSLock()
    private let release = DispatchSemaphore(value: 0)
    private let events: AsyncStream<Void>
    private let eventContinuation: AsyncStream<Void>.Continuation
    private var isGating = false
    private var hasCreatedManifest = false

    override init() {
        let pair = AsyncStream<Void>.makeStream()
        events = pair.stream
        eventContinuation = pair.continuation
        super.init()
    }

    func beginGatingProvisionalCreation() {
        lock.withLock { isGating = true }
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        let shouldGate = lock.withLock {
            isGating && dstURL.lastPathComponent == "analysis.json"
        }
        try super.moveItem(at: srcURL, to: dstURL)
        guard shouldGate else { return }
        lock.withLock { hasCreatedManifest = true }
        eventContinuation.yield()
        release.wait()
    }

    func waitUntilProvisionalManifestCreated() async {
        if lock.withLock({ hasCreatedManifest }) { return }
        for await _ in events { return }
    }

    func releaseProvisionalCreation() {
        release.signal()
    }
}

private final class CoordinatorRecordingJournalRemovalFailingFileManager: FileManager,
    @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFail = true

    override func removeItem(at URL: URL) throws {
        let fail = lock.withLock {
            guard URL.lastPathComponent == ".recording-draft.json", shouldFail else {
                return false
            }
            shouldFail = false
            return true
        }
        if fail { throw CocoaError(.fileWriteUnknown) }
        try super.removeItem(at: URL)
    }
}

private final class RecordedProvisionalFailureFileManager: FileManager, @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFailProvisionalCreation = false

    func failNextProvisionalCreation() {
        lock.withLock { shouldFailProvisionalCreation = true }
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        let shouldFail = lock.withLock { () -> Bool in
            guard shouldFailProvisionalCreation,
                  dstURL.lastPathComponent == "analysis.json" else {
                return false
            }
            shouldFailProvisionalCreation = false
            return true
        }
        if shouldFail { throw CocoaError(.fileWriteUnknown) }
        try super.moveItem(at: srcURL, to: dstURL)
    }
}

private final class RetryingRecordedMoveProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let invocations: AsyncStream<Int>
    private let invocationContinuation: AsyncStream<Int>.Continuation
    private let secondFailureRelease = DispatchSemaphore(value: 0)
    private var storedInvocationCount = 0

    init() {
        let pair = AsyncStream<Int>.makeStream()
        invocations = pair.stream
        invocationContinuation = pair.continuation
    }

    var invocationCount: Int {
        lock.withLock { storedInvocationCount }
    }

    func move(fileManager: FileManager, input: URL, source: URL) throws {
        let count = lock.withLock {
            storedInvocationCount += 1
            return storedInvocationCount
        }
        invocationContinuation.yield(count)
        if count == 2 { secondFailureRelease.wait() }
        throw RetryingRecordedMoveError.expected
    }

    func waitForInvocationCount(_ expected: Int) async {
        if invocationCount >= expected { return }
        for await count in invocations where count >= expected { return }
    }

    func releaseSecondFailure() {
        secondFailureRelease.signal()
    }
}

private actor ProgressAnalysisProbe {
    private var callbacks: AnalysisSessionCoordinator.AnalysisCallbacks?
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func run(callbacks: AnalysisSessionCoordinator.AnalysisCallbacks) async throws {
        self.callbacks = callbacks
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        try Task.checkCancellation()
    }

    func waitUntilStarted() async {
        if callbacks != nil { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func emit(stage: TennisVideoAnalysisStage, fraction: Double) {
        callbacks?.progress(
            TennisVideoAnalysisProgress(
                stage: stage,
                stageFraction: fraction,
                detectedHitCount: 0,
                clipCount: 0
            )
        )
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private actor ControlledAnalysisWorker {
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func run() async {
        started = true
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private final class OutOfSpacePartialFileManager: FileManager {
    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        if path.hasSuffix(".partial") {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private final class BlockingPartialFileManager: FileManager {
    private let installStarted: AsyncStream<Void>
    private let installStartedContinuation: AsyncStream<Void>.Continuation
    private let installRelease = DispatchSemaphore(value: 0)

    override init() {
        let pair = AsyncStream<Void>.makeStream()
        installStarted = pair.stream
        installStartedContinuation = pair.continuation
        super.init()
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        if path.hasSuffix(".partial") {
            installStartedContinuation.yield()
            installRelease.wait()
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }

    func waitUntilInstallBlocked() async {
        for await _ in installStarted { return }
    }

    func releaseInstall() {
        installRelease.signal()
    }
}

private final class OneShotPausedManifestPolicyFileManager: FileManager {
    private let lock = NSLock()
    private var isArmed = false
    private var didFail = false

    func arm() {
        lock.lock()
        isArmed = true
        lock.unlock()
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        let url = URL(fileURLWithPath: path)
        let isPausedManifest = path.contains(".analysis-manifest-")
            && path.hasSuffix(".staging")
            && (try? JSONDecoder().decode(
                AnalysisSession.self,
                from: Data(contentsOf: url)
            ).state) == .paused
        lock.lock()
        let shouldFail = isArmed && !didFail && isPausedManifest
        if shouldFail { didFail = true }
        lock.unlock()
        if shouldFail { throw ManifestPolicyFailure.expected }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private actor GuideStateClearingProbe {
    private(set) var clearedUserIDs: [String] = []

    func clear(userID: String) {
        clearedUserIDs.append(userID)
    }
}

private enum AccountDataDeletionFailure: Error {
    case expected
}

private final class AccountDataDeletionFailingFileManager: FileManager {
    private let lock = NSLock()
    private var failedRemovalURL: URL?

    func failRemoval(at URL: URL) {
        lock.lock()
        failedRemovalURL = URL.standardizedFileURL
        lock.unlock()
    }

    override func removeItem(at URL: URL) throws {
        lock.lock()
        let shouldFail = failedRemovalURL == URL.standardizedFileURL
        lock.unlock()
        if shouldFail { throw AccountDataDeletionFailure.expected }
        try super.removeItem(at: URL)
    }
}

private actor BlockingGuideStateClear {
    private let starts: AsyncStream<Void>
    private let startsContinuation: AsyncStream<Void>.Continuation
    private let releases: AsyncStream<Void>
    private let releasesContinuation: AsyncStream<Void>.Continuation

    init() {
        let startsPair = AsyncStream<Void>.makeStream()
        starts = startsPair.stream
        startsContinuation = startsPair.continuation
        let releasesPair = AsyncStream<Void>.makeStream()
        releases = releasesPair.stream
        releasesContinuation = releasesPair.continuation
    }

    func clear(userID: String) async {
        startsContinuation.yield()
        for await _ in releases { return }
    }

    func waitUntilStarted() async {
        for await _ in starts { return }
    }

    func release() {
        releasesContinuation.yield()
    }
}

private final class OneShotCurrentAttemptCleanupFileManager: FileManager {
    private let lock = NSLock()
    private let cleanupFailures: AsyncStream<Void>
    private let cleanupFailuresContinuation: AsyncStream<Void>.Continuation
    private var didFail = false

    override init() {
        let pair = AsyncStream<Void>.makeStream()
        cleanupFailures = pair.stream
        cleanupFailuresContinuation = pair.continuation
        super.init()
    }

    override func removeItem(at URL: URL) throws {
        lock.lock()
        let shouldFail = URL.lastPathComponent == "clip-partial.png" && !didFail
        if shouldFail { didFail = true }
        lock.unlock()
        if shouldFail {
            cleanupFailuresContinuation.yield()
            throw CurrentAttemptCleanupFailure.expected
        }
        try super.removeItem(at: URL)
    }

    func waitForCleanupFailure() async {
        if hasFailed { return }
        for await _ in cleanupFailures { return }
    }

    private var hasFailed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didFail
    }
}

private final class CheckpointReadProbeFileManager: FileManager {
    private let lock = NSLock()
    private let checkpointProbes: AsyncStream<Int>
    private let checkpointProbesContinuation: AsyncStream<Int>.Continuation
    private var checkpointPath: String?
    private var checkpointProbeCount = 0

    override init() {
        let pair = AsyncStream<Int>.makeStream()
        checkpointProbes = pair.stream
        checkpointProbesContinuation = pair.continuation
        super.init()
    }

    func observeCheckpoint(at URL: URL) {
        lock.lock()
        checkpointPath = URL.path
        lock.unlock()
    }

    override func fileExists(atPath path: String) -> Bool {
        let exists = super.fileExists(atPath: path)
        lock.lock()
        let isObservedCheckpoint = path == checkpointPath
        if isObservedCheckpoint { checkpointProbeCount += 1 }
        let count = checkpointProbeCount
        lock.unlock()
        if isObservedCheckpoint { checkpointProbesContinuation.yield(count) }
        return exists
    }

    func waitForCheckpointProbe(_ expectedCount: Int) async {
        if hasReachedCheckpointProbe(expectedCount) { return }
        for await count in checkpointProbes where count >= expectedCount {
            return
        }
    }

    private func hasReachedCheckpointProbe(_ expectedCount: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return checkpointProbeCount >= expectedCount
    }
}

private final class CurrentAttemptDirectoryFailureFileManager: FileManager {
    private let lock = NSLock()
    private let enumerationFailures: AsyncStream<Int>
    private let enumerationFailuresContinuation: AsyncStream<Int>.Continuation
    private var failingDirectoryPath: String?
    private var shouldFailEnumeration = true
    private var enumerationFailureCount = 0

    override init() {
        let pair = AsyncStream<Int>.makeStream()
        enumerationFailures = pair.stream
        enumerationFailuresContinuation = pair.continuation
        super.init()
    }

    func failEnumeration(at URL: URL) {
        lock.lock()
        failingDirectoryPath = URL.path
        lock.unlock()
    }

    func allowEnumeration() {
        lock.lock()
        shouldFailEnumeration = false
        lock.unlock()
    }

    override func contentsOfDirectory(
        at URL: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        lock.lock()
        let shouldFail = shouldFailEnumeration && URL.path == failingDirectoryPath
        if shouldFail { enumerationFailureCount += 1 }
        let count = enumerationFailureCount
        lock.unlock()
        if shouldFail {
            enumerationFailuresContinuation.yield(count)
            throw CurrentAttemptCleanupFailure.expected
        }
        return try super.contentsOfDirectory(
            at: URL,
            includingPropertiesForKeys: keys,
            options: mask
        )
    }

    func waitForEnumerationFailure(_ expectedCount: Int) async {
        if hasReachedEnumerationFailure(expectedCount) { return }
        for await count in enumerationFailures where count >= expectedCount {
            return
        }
    }

    private func hasReachedEnumerationFailure(_ expectedCount: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return enumerationFailureCount >= expectedCount
    }
}

private final class FailingManifestPolicyFileManager: FileManager {
    private let lock = NSLock()
    private let manifestFailures: AsyncStream<Int>
    private let manifestFailuresContinuation: AsyncStream<Int>.Continuation
    private var shouldFailManifestPolicy = false
    private var manifestFailureCount = 0

    override init() {
        let pair = AsyncStream<Int>.makeStream()
        manifestFailures = pair.stream
        manifestFailuresContinuation = pair.continuation
        super.init()
    }

    func beginFailingManifestPolicy() {
        lock.lock()
        shouldFailManifestPolicy = true
        lock.unlock()
    }

    func allowManifestWrites() {
        lock.lock()
        shouldFailManifestPolicy = false
        lock.unlock()
    }

    func waitForManifestFailure(_ expectedCount: Int) async {
        if hasReachedManifestFailure(expectedCount) { return }
        for await count in manifestFailures where count >= expectedCount {
            return
        }
    }

    private func hasReachedManifestFailure(_ expectedCount: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return manifestFailureCount >= expectedCount
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        lock.lock()
        let shouldFail = shouldFailManifestPolicy
            && path.contains(".analysis-manifest-")
            && path.hasSuffix(".staging")
        if shouldFail { manifestFailureCount += 1 }
        let failureCount = manifestFailureCount
        lock.unlock()
        if shouldFail {
            manifestFailuresContinuation.yield(failureCount)
            throw ManifestPolicyFailure.expected
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private final class TerminalManifestPolicyFailingFileManager: FileManager {
    private let lock = NSLock()
    private let terminalAttempts: AsyncStream<Int>
    private let terminalAttemptsContinuation: AsyncStream<Int>.Continuation
    private let blocksFirstFailure: Bool
    private let firstFailureRelease = DispatchSemaphore(value: 0)
    private var terminalAttemptCount = 0
    private var shouldFailTerminalWrites = true

    init(blocksFirstFailure: Bool = false) {
        let pair = AsyncStream<Int>.makeStream()
        terminalAttempts = pair.stream
        terminalAttemptsContinuation = pair.continuation
        self.blocksFirstFailure = blocksFirstFailure
        super.init()
    }

    func waitForTerminalAttempt(_ expectedCount: Int) async {
        if hasReachedTerminalAttempt(expectedCount) { return }
        for await count in terminalAttempts where count >= expectedCount {
            return
        }
    }

    private func hasReachedTerminalAttempt(_ expectedCount: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return terminalAttemptCount >= expectedCount
    }

    func allowTerminalWrites() {
        lock.lock()
        shouldFailTerminalWrites = false
        lock.unlock()
    }

    func releaseFirstFailure() {
        firstFailureRelease.signal()
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        let url = URL(fileURLWithPath: path)
        let isTerminalManifest = path.contains(".analysis-manifest-")
            && path.hasSuffix(".staging")
            && (try? JSONDecoder().decode(
                AnalysisSession.self,
                from: Data(contentsOf: url)
            ).state) == .failed
        if isTerminalManifest {
            lock.lock()
            terminalAttemptCount += 1
            let count = terminalAttemptCount
            let shouldFail = shouldFailTerminalWrites
            let shouldBlock = shouldFail && blocksFirstFailure && count == 1
            lock.unlock()
            terminalAttemptsContinuation.yield(count)
            if shouldBlock { firstFailureRelease.wait() }
            if shouldFail { throw TerminalManifestPolicyFailure.expected }
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private final class OneShotTerminalManifestReplacementGate: @unchecked Sendable {
    private let lock = NSLock()
    private let blockedEvents: AsyncStream<Void>
    private let blockedEventsContinuation: AsyncStream<Void>.Continuation
    private let replacementRelease = DispatchSemaphore(value: 0)
    private var didBlock = false
    private var states: [AnalysisSessionState] = []

    init() {
        let pair = AsyncStream<Void>.makeStream()
        blockedEvents = pair.stream
        blockedEventsContinuation = pair.continuation
    }

    func replace(
        fileManager: FileManager,
        final: URL,
        staging: URL,
        backupName: String
    ) throws {
        let state = try? JSONDecoder().decode(
            AnalysisSession.self,
            from: Data(contentsOf: staging)
        ).state
        lock.lock()
        if let state { states.append(state) }
        let shouldBlock = state == .failed && !didBlock
        if shouldBlock { didBlock = true }
        lock.unlock()
        if shouldBlock {
            blockedEventsContinuation.yield()
            replacementRelease.wait()
        }
        _ = try fileManager.replaceItemAt(
            final,
            withItemAt: staging,
            backupItemName: backupName,
            options: .withoutDeletingBackupItem
        )
    }

    func waitUntilBlocked() async {
        if hasBlocked { return }
        for await _ in blockedEvents { return }
    }

    private var hasBlocked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didBlock
    }

    func release() {
        replacementRelease.signal()
    }

    func observedStates() -> [AnalysisSessionState] {
        lock.lock()
        defer { lock.unlock() }
        return states
    }
}

private final class TerminalManifestHandoffFileManager: FileManager {
    private let lock = NSLock()
    private let candidateBlocked: AsyncStream<Void>
    private let candidateBlockedContinuation: AsyncStream<Void>.Continuation
    private let candidateRelease = DispatchSemaphore(value: 0)
    private var terminalAttemptCount = 0

    override init() {
        let pair = AsyncStream<Void>.makeStream()
        candidateBlocked = pair.stream
        candidateBlockedContinuation = pair.continuation
        super.init()
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        let url = URL(fileURLWithPath: path)
        let isTerminalManifest = path.contains(".analysis-manifest-")
            && path.hasSuffix(".staging")
            && (try? JSONDecoder().decode(
                AnalysisSession.self,
                from: Data(contentsOf: url)
            ).state) == .failed
        if isTerminalManifest {
            lock.lock()
            terminalAttemptCount += 1
            let attempt = terminalAttemptCount
            lock.unlock()
            if attempt == 1 { throw TerminalManifestPolicyFailure.expected }
            if attempt == 2 {
                candidateBlockedContinuation.yield()
                candidateRelease.wait()
            }
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }

    func waitUntilTerminalCandidateBlocked() async {
        if hasBlockedCandidate { return }
        for await _ in candidateBlocked { return }
    }

    private var hasBlockedCandidate: Bool {
        lock.lock()
        defer { lock.unlock() }
        return terminalAttemptCount >= 2
    }

    func releaseTerminalCandidate() {
        candidateRelease.signal()
    }
}

private enum ManifestPolicyFailure: Error {
    case expected
}

private enum TerminalManifestPolicyFailure: Error {
    case expected
}

private enum CurrentAttemptCleanupFailure: Error {
    case expected
}

private enum CoordinatorRunnerFailure: Error {
    case expected
    case invalidSessionPath
}
