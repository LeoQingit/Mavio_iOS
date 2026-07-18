import CoreMedia
import XCTest
@testable import Mavio

@MainActor
final class ClipsTaskQueueIntegrationTests: XCTestCase {
    func testOperationButtonsQueueImmutableSnapshotsWhileWorkRuns() async throws {
        let fixture = try await makeFixture(clipCount: 3)
        let first = fixture.clips[0]
        let second = fixture.clips[1]
        let third = fixture.clips[2]
        fixture.model.enterMultiSelect()
        fixture.model.toggleSelection(first)
        fixture.model.toggleSelection(second)

        fixture.model.downloadSelectedClips()

        XCTAssertEqual(fixture.queue.enqueued.count, 1)
        guard let download = fixture.queue.enqueued.first else { return }
        XCTAssertEqual(download.operation, .download)
        XCTAssertEqual(download.clipIDs, [first.id, second.id])

        fixture.model.toggleSelection(third)
        fixture.model.deleteSelectedClips()
        XCTAssertEqual(
            fixture.model.pendingDeletionRequest,
            .bulk([first.id, second.id, third.id])
        )
        fixture.model.confirmPendingDeletion()
        try await waitUntil { fixture.queue.enqueued.count == 2 }

        XCTAssertEqual(fixture.queue.enqueued.map(\.operation), [.download, .delete])
        XCTAssertEqual(fixture.queue.enqueued[0].clipIDs, [first.id, second.id])
        XCTAssertEqual(fixture.queue.enqueued[1].clipIDs, [first.id, second.id, third.id])
    }

    func testActiveWorkKeepsSelectionCancelAndEveryOperationAvailable() async throws {
        let fixture = try await makeFixture(clipCount: 3)
        let allIDs = fixture.clips.map(\.id)

        fixture.model.downloadCurrentClip()
        XCTAssertEqual(fixture.queue.snapshot.active?.operation, .download)

        fixture.model.enterMultiSelect()
        fixture.model.toggleAllSelections()
        XCTAssertTrue(fixture.model.isMultiSelect)
        XCTAssertEqual(fixture.model.selectedClips.map(\.id), allIDs)

        fixture.model.stitchSelectedClips()
        XCTAssertEqual(fixture.queue.snapshot.pending.map(\.operation), [.stitch])

        fixture.model.cancelMultiSelect()
        XCTAssertFalse(fixture.model.isMultiSelect)

        fixture.model.enterMultiSelect()
        fixture.model.toggleAllSelections()
        fixture.model.downloadSelectedClips()
        fixture.model.deleteSelectedClips()
        XCTAssertEqual(fixture.model.pendingDeletionRequest, .bulk(allIDs))
        fixture.model.confirmPendingDeletion()
        try await waitUntil { fixture.queue.enqueued.count == 4 }

        XCTAssertEqual(
            fixture.queue.enqueued.map(\.operation),
            [.download, .stitch, .download, .delete]
        )
        XCTAssertEqual(fixture.queue.enqueued[1].clipIDs, allIDs)
        XCTAssertEqual(fixture.queue.enqueued[2].clipIDs, allIDs)
        XCTAssertEqual(fixture.queue.enqueued[3].clipIDs, allIDs)
    }

    func testDeleteConfirmationDoesNotPauseOrReplaceActiveDownload() async throws {
        let fixture = try await makeFixture()
        let target = fixture.clips[0]

        fixture.model.downloadCurrentClip()
        let active = try XCTUnwrap(fixture.queue.snapshot.active)
        fixture.model.deleteCurrentClip()

        XCTAssertEqual(active.operation, .download)
        XCTAssertEqual(fixture.queue.snapshot.active, active)
        XCTAssertEqual(fixture.model.pendingDeletionRequest, .single(target.id))
    }

    func testCommittedDeleteRemovesOnlySucceededRowsAndSelectsNextClip() async throws {
        let fixture = try await makeFixture(clipCount: 3)
        let first = fixture.clips[0]
        let second = fixture.clips[1]
        let third = fixture.clips[2]
        fixture.model.enterMultiSelect()
        fixture.model.toggleSelection(first)
        fixture.model.toggleSelection(third)
        fixture.model.mainPlayer.setRate(2)
        let batch = ClipTaskBatch(operation: .delete, clipIDs: [first.id, third.id])

        _ = try await fixture.coordinator.deleteClip(
            sessionID: fixture.sessionID,
            clipID: first.id
        )
        fixture.model.consumeTaskQueueEvent(
            .itemsCommitted(batch, succeededIDs: [first.id])
        )

        XCTAssertEqual(fixture.model.renderedClips.map(\.id), [second.id, third.id])
        XCTAssertEqual(fixture.model.selectedClipIDs, [third.id])
        XCTAssertEqual(fixture.model.selectedClipID, second.id)
        try await waitUntil {
            fixture.model.mainPlayer.playbackRate == 1
                && CMTimeCompare(
                    fixture.model.mainPlayer.currentTime,
                    second.sourceRange.cmTimeRange.start
                ) == 0
        }
        XCTAssertEqual(fixture.model.mainPlayer.playbackRate, 1)
        XCTAssertFalse(fixture.model.mainPlayer.isPlaying)
    }

    func testDeletingLastClipLeavesNoResourceState() async throws {
        let fixture = try await makeFixture(clipCount: 1)
        let onlyClip = fixture.clips[0]
        let batch = ClipTaskBatch(operation: .delete, clipIDs: [onlyClip.id])

        _ = try await fixture.coordinator.deleteClip(
            sessionID: fixture.sessionID,
            clipID: onlyClip.id
        )
        fixture.model.consumeTaskQueueEvent(
            .itemsCommitted(batch, succeededIDs: [onlyClip.id])
        )

        XCTAssertTrue(fixture.model.renderedClips.isEmpty)
        XCTAssertNil(fixture.model.selectedClipID)
        XCTAssertFalse(fixture.model.isMultiSelect)
        XCTAssertFalse(fixture.model.mainPlayer.isPlaying)
    }

    func testConsecutiveCommittedDeletesCannotRestoreAnAlreadyDeletedClip() async throws {
        let fixture = try await makeFixture(clipCount: 3)
        let first = fixture.clips[0]
        let second = fixture.clips[1]
        let third = fixture.clips[2]
        let batch = ClipTaskBatch(operation: .delete, clipIDs: [first.id, third.id])

        _ = try await fixture.coordinator.deleteClip(
            sessionID: fixture.sessionID,
            clipID: first.id
        )
        fixture.model.consumeTaskQueueEvent(
            .itemsCommitted(batch, succeededIDs: [first.id])
        )
        _ = try await fixture.coordinator.deleteClip(
            sessionID: fixture.sessionID,
            clipID: third.id
        )
        fixture.model.consumeTaskQueueEvent(
            .itemsCommitted(batch, succeededIDs: [third.id])
        )

        try await waitUntil {
            fixture.model.selectedClipID == second.id
                && fixture.model.mainPlayer.playbackRate == 1
        }
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertEqual(
            fixture.coordinator.session(id: fixture.sessionID)?.clips.map(\.id),
            [second.id]
        )
    }

    func testQueueEventFanoutPreservesExistingObserverAndUpdatesPresenter() async throws {
        let queue = IntegrationQueue()
        var existingObserverCount = 0
        queue.onEvent = { _ in existingObserverCount += 1 }
        let fixture = try await makeFixture(queue: queue)
        let batch = ClipTaskBatch(operation: .download, clipIDs: [fixture.clips[0].id])
        let item = ClipTaskItem(
            clipID: fixture.clips[0].id,
            displayOrder: fixture.clips[0].displayOrder,
            title: "Clip 1",
            duration: 1,
            thumbnailURL: nil
        )

        queue.onEvent?(.batchStarted(batch, item))

        XCTAssertEqual(existingObserverCount, 1)
        XCTAssertEqual(fixture.model.feedbackPresenter.card?.batch.id, batch.id)
    }

    func testPreparingForDepartureCancelsDelayedDeleteEnqueue() async throws {
        let fixture = try await makeFixture()

        fixture.model.deleteCurrentClip()
        fixture.model.confirmPendingDeletion()
        fixture.model.prepareForDeparture()
        try await Task.sleep(for: .milliseconds(250))

        XCTAssertTrue(fixture.queue.enqueued.isEmpty)
    }

    func testStoppedModelDoesNotOverwriteLaterQueueListener() async throws {
        let queue = IntegrationQueue()
        let fixture = try await makeFixture(queue: queue)
        var laterListenerCount = 0
        queue.onEvent = { _ in laterListenerCount += 1 }

        fixture.model.stop()
        queue.onEvent?(.idle)

        XCTAssertEqual(laterListenerCount, 1)
    }

    func testPhotosPermissionEventUsesTheRetainedSettingsAlert() async throws {
        let fixture = try await makeFixture()
        let batch = ClipTaskBatch(
            operation: .download,
            clipIDs: [fixture.clips[0].id]
        )

        fixture.queue.onEvent?(.photosPermissionDenied(batch))

        XCTAssertEqual(fixture.model.alert?.id, "photos-permission")
    }

    private func makeFixture(
        clipCount: Int = 2,
        queue inputQueue: IntegrationQueue? = nil
    ) async throws -> IntegrationFixture {
        let queue = inputQueue ?? IntegrationQueue()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("clips-queue-integration-\(UUID().uuidString)", isDirectory: true)
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "clips-queue-user"))
        let clips = (0..<clipCount).map { index in
            AnalysisSessionClip(
                id: UUID(),
                displayOrder: index + 1,
                sourceRange: PersistedMediaTimeRange(
                    CMTimeRange(
                        start: CMTime(seconds: Double(index * 2), preferredTimescale: 600),
                        duration: CMTime(seconds: 1, preferredTimescale: 600)
                    )
                ),
                memberHitIDs: [],
                thumbnailFileName: "clip-\(index + 1).png",
                cachedExportFileName: nil
            )
        }
        let session = makeSession(clips: clips)
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: source)
        _ = try await store.create(session, sourceURL: source)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { _, _, _, _ in }
        )
        await coordinator.reload()
        let paths = try await store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let model = ClipsFeatureModel(
            sessionID: session.id,
            coordinator: coordinator,
            paths: paths,
            queue: queue
        )
        addTeardownBlock {
            model.stop()
            try? FileManager.default.removeItem(at: root)
        }
        return .init(
            coordinator: coordinator,
            model: model,
            queue: queue,
            clips: clips,
            sessionID: session.id
        )
    }

    private func makeSession(clips: [AnalysisSessionClip]) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: "clips-queue-user",
            title: "Queue Integration",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .completed,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: 0,
            detectedClipCount: clips.count,
            hits: [],
            clips: clips,
            keepRanges: clips.map(\.sourceRange),
            removedRanges: [],
            activeDuration: PersistedMediaTime(CMTime(seconds: 2, preferredTimescale: 600)),
            deadDuration: PersistedMediaTime(CMTime(seconds: 8, preferredTimescale: 600)),
            reviewReductionFraction: 0.8,
            errorMessage: nil,
            selectedClipID: clips.first?.id,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: clips.count
        )
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition() {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

@MainActor
private struct IntegrationFixture {
    let coordinator: AnalysisSessionCoordinator
    let model: ClipsFeatureModel
    let queue: IntegrationQueue
    let clips: [AnalysisSessionClip]
    let sessionID: UUID
}

@MainActor
private final class IntegrationQueue: ClipStopTaskQueue {
    var snapshot = ClipTaskQueueSnapshot(active: nil, pending: [], failed: nil)
    var onEvent: ClipTaskQueue.EventHandler?
    private(set) var enqueued: [ClipTaskBatch] = []

    var hasWork: Bool {
        snapshot.active != nil || snapshot.failed != nil || !snapshot.pending.isEmpty
    }

    @discardableResult
    func enqueue(_ batch: ClipTaskBatch) -> Bool {
        enqueued.append(batch)
        if snapshot.active == nil {
            snapshot = .init(active: batch, pending: snapshot.pending, failed: snapshot.failed)
        } else {
            snapshot = .init(
                active: snapshot.active,
                pending: snapshot.pending + [batch],
                failed: snapshot.failed
            )
        }
        return true
    }

    func retryFailed() {}
    func abandonFailed() {}

    func stopCurrent(batchID: UUID) async -> Bool {
        guard snapshot.active?.id == batchID else { return false }
        snapshot = .init(active: nil, pending: snapshot.pending, failed: snapshot.failed)
        return true
    }

    func stopAll() async {
        snapshot = .init(active: nil, pending: [], failed: nil)
    }
}
