import CoreMedia
import Foundation
import MavioVideoClipper
import XCTest
@testable import Mavio

@MainActor
final class AnalysisSessionCoordinatorTests: XCTestCase {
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
        let fixture = try await makeProvisionalFixture(
            thumbnailDataPreparation: { data in await gate.prepare(data) }
        )

        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: Data([7, 8, 9])
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        await gate.waitUntilStarted()

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.id, id)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )

        await gate.release()
        try await waitUntil {
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        }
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
        try await waitUntil { await runner.invocationCount == 1 }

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
        try await waitUntil { await fixture.coordinator.session(id: id)?.state == .failed }

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.state, .failed)
        XCTAssertEqual(persisted.phase, .preparingVideo)
        XCTAssertEqual(persisted.failureKind, .preparing)
        XCTAssertEqual(persisted.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted.sourceAssetIdentifier, "missing")
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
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
        fixture.coordinator.enterSession(id)
        await fileManager.waitUntilInstallBlocked()
        let workerToken = fixture.coordinator.analysisTaskToken(sessionID: id)

        fixture.coordinator.pauseForBackground()
        fixture.coordinator.retrySession(id)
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
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        await probe.emit(stage: .preparingVideo, fraction: 1)
        try await waitUntil {
            await fixture.coordinator.session(id: fixture.session.id)?.overallFraction == 0.20
        }
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.phase, .detectingBallHits)

        for (stage, phase, expected) in [
            (TennisVideoAnalysisStage.detectingBallHits, AnalysisPhase.detectingBallHits, 0.40),
            (.creatingClips, .creatingClips, 0.60),
            (.generatingSummary, .generatingSummary, 0.80),
            (.finalizingResults, .finalizingResults, 1.00)
        ] {
            await probe.emit(stage: stage, fraction: 1)
            try await waitUntil {
                guard let actual = await fixture.coordinator.session(
                    id: fixture.session.id
                )?.overallFraction else { return false }
                return abs(actual - expected) < 0.000_001
            }
            let current = fixture.coordinator.session(id: fixture.session.id)
            XCTAssertEqual(current?.phase, phase)
            XCTAssertEqual(current?.stageFraction, 1)
            let persisted = try await fixture.store.load(
                id: fixture.session.id,
                ownerUserID: fixture.session.ownerUserID
            )
            XCTAssertEqual(persisted, current)
        }
        await probe.release()
    }

    func testCancelledAnalyzerRejectsCallbacksBeforeWorkerTermination() async throws {
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        fixture.coordinator.pauseForBackground()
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
        await fixture.coordinator.waitForAnalysisWorker(sessionID: id)

        let visible = try XCTUnwrap(fixture.coordinator.session(id: id))
        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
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

    func testCancelAndImmediateRetryCannotReplaceOrOverlapWorker() async throws {
        let probe = SuspendedAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, _ in
            try await probe.run()
        }

        fixture.coordinator.startAnalysis(sessionID: fixture.session.id)
        await probe.waitForInvocationCount(1)
        let firstToken = fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id)

        fixture.coordinator.pauseForBackground()
        fixture.coordinator.resumeAnalysis(sessionID: fixture.session.id)
        XCTAssertEqual(
            fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id),
            firstToken
        )
        let countBeforeTermination = await probe.invocationCount
        XCTAssertEqual(countBeforeTermination, 1)

        await probe.release(index: 0)
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        fixture.coordinator.resumeAnalysis(sessionID: fixture.session.id)
        await probe.waitForInvocationCount(2)

        let invocationCount = await probe.invocationCount
        XCTAssertEqual(invocationCount, 2)
        XCTAssertNotEqual(
            fixture.coordinator.analysisTaskToken(sessionID: fixture.session.id),
            firstToken
        )
        fixture.coordinator.pauseForBackground()
        await probe.releaseAll()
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
        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitForTerminalAttempt(1)

        fixture.coordinator.pauseForBackground()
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

    func testIdentityChangeDoesNotAbandonCapturedOwnersActiveManifest() async throws {
        let fileManager = TerminalManifestPolicyFailingFileManager(blocksFirstFailure: true)
        let fixture = try await makeFixture(fileManager: fileManager) { _, _, _, _ in }
        fixture.coordinator.enterSession(fixture.session.id)
        await fileManager.waitForTerminalAttempt(1)

        await fixture.userCore.update(user: User(id: "user-b"))
        fileManager.allowTerminalWrites()
        fileManager.releaseFirstFailure()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        await fixture.coordinator.reload()

        let terminal = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(terminal.state, .failed)
        XCTAssertEqual(terminal.failureKind, .analysis)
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

    func testCandidateRestorationStillTerminalizesRestoredActiveManifest() async throws {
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

        let terminal = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(terminal.state, .failed)
        XCTAssertEqual(terminal.failureKind, .analysis)
        XCTAssertEqual(
            Array(replacement.observedStates().suffix(3)),
            [.failed, .active, .failed]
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

        let handoff = fixture.coordinator.replaceAnalysisWorkerForTesting(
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
        fixture.coordinator.enterSession(fixture.session.id)
        await persistence.waitUntilBlocked()
        await terminal.waitForInvocationCount(1)

        fixture.coordinator.pauseForBackground()
        await terminal.release(index: 0)
        await persistence.release()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)

        try await assertCompleted(fixture)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.detectedHitCount, 1)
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

    private func makeFixture(
        fileManager: FileManager = .default,
        manifestReplacement: AnalysisSessionStore.ManifestReplacement? = nil,
        persistencePreparation: @escaping AnalysisSessionCoordinator.PersistencePreparation = {
            _, _ in
        },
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
                manifestReplacement: manifestReplacement
            )
        } else {
            store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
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
            persistencePreparation: persistencePreparation,
            analysisRunner: runner
        )
        await coordinator.reload()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, session, root, userCore)
    }

    private func makeProvisionalFixture(
        source: any PhotoLibraryVideoServing = SuccessfulCoordinatorPhotoSource(),
        validator: any VideoValidating = CoordinatorVideoValidator(),
        fileManager: FileManager = .default,
        thumbnailDataPreparation: @escaping AnalysisSessionCoordinator.ThumbnailDataPreparation = { $0 },
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner = { _, _, _, _ in }
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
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

    private func makeSession(owner: String) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: owner,
            title: "Morning Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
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

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @Sendable () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !(await condition()) {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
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
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func prepare(_ data: Data?) async -> Data? {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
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

    func run(sourceURL: URL) async throws {
        invocationCount += 1
        await withCheckedContinuation { continuation = $0 }
        try Task.checkCancellation()
    }

    func release() {
        continuation?.resume()
        continuation = nil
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

private enum CoordinatorRunnerFailure: Error {
    case expected
}
