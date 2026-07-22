import CoreGraphics
import CoreMedia
import XCTest
@testable import Mavio

@MainActor
final class ClipStopConfirmationTests: XCTestCase {
    func testStopCopyIsOperationSpecific() {
        XCTAssertEqual(ClipStopCopy.title(for: .download), "Stop downloading?")
        XCTAssertEqual(
            ClipStopCopy.message(for: .download),
            "Your download is still in progress. Are you sure you want to stop?"
        )
        XCTAssertEqual(ClipStopCopy.title(for: .delete), "Stop deleting?")
        XCTAssertEqual(
            ClipStopCopy.message(for: .delete),
            "Your deletion is still in progress. Are you sure you want to stop?"
        )
        XCTAssertEqual(ClipStopCopy.title(for: .stitch), "Stop creating video?")
        XCTAssertEqual(
            ClipStopCopy.message(for: .stitch),
            "Your video is still being created. Are you sure you want to stop?"
        )
    }

    func testStopConfirmationLayoutIsIndependentAndMatchesApprovedGeometry() {
        XCTAssertEqual(ClipStopConfirmationLayout.cardSize, CGSize(width: 283, height: 226))
        XCTAssertEqual(ClipStopConfirmationLayout.cardCornerRadius, 24)
        XCTAssertEqual(ClipStopConfirmationLayout.cardBorderWidth, 1)
        XCTAssertEqual(ClipStopConfirmationLayout.contentInset, 24)
        XCTAssertEqual(ClipStopConfirmationLayout.primaryButtonSize, CGSize(width: 235, height: 52))
        XCTAssertEqual(ClipStopConfirmationLayout.primaryButtonCornerRadius, 26)
        XCTAssertEqual(ClipStopConfirmationLayout.initialScale, 0.96)
        XCTAssertEqual(ClipStopConfirmationLayout.animationDuration, 0.2)
    }

    func testStopConfirmationPresentationMapsBackdropOpacityAndCardScale() {
        XCTAssertEqual(ClipStopConfirmationLayout.backdropOpacity(isPresented: false), 0)
        XCTAssertEqual(ClipStopConfirmationLayout.backdropOpacity(isPresented: true), 0.6)
        XCTAssertEqual(ClipStopConfirmationLayout.cardOpacity(isPresented: false), 0)
        XCTAssertEqual(ClipStopConfirmationLayout.cardOpacity(isPresented: true), 1)
        XCTAssertEqual(ClipStopConfirmationLayout.cardScale(isPresented: false), 0.96)
        XCTAssertEqual(ClipStopConfirmationLayout.cardScale(isPresented: true), 1)
    }

    func testStopConfirmationActionRoutesCallbacks() {
        let request = ClipStopRequest(
            batchID: UUID(),
            operation: .download,
            scope: .currentBatch
        )
        var continued = false
        var stopped = false

        ClipStopConfirmationAction.continueTask.perform(
            request: request,
            onContinue: { continued = $0.id == request.id },
            onStop: { stopped = $0.id == request.id }
        )
        ClipStopConfirmationAction.stop.perform(
            request: request,
            onContinue: { continued = $0.id == request.id },
            onStop: { stopped = $0.id == request.id }
        )

        XCTAssertTrue(continued)
        XCTAssertTrue(stopped)
    }

    func testRequestStopCurrentCreatesCurrentBatchRequest() async throws {
        let fixture = try await makeFixture()
        let batch = try await fixture.enqueueActive(operation: .download)

        fixture.model.requestStopCurrent()

        XCTAssertEqual(fixture.model.stopRequest?.batchID, batch.id)
        XCTAssertEqual(fixture.model.stopRequest?.operation, .download)
        XCTAssertEqual(fixture.model.stopRequest?.scope, .currentBatch)
    }

    func testAttemptLeaveUsesActiveBatch() async throws {
        let fixture = try await makeFixture()
        let batch = try await fixture.enqueueActive(operation: .delete)

        fixture.model.attemptLeave()

        XCTAssertEqual(fixture.model.stopRequest?.batchID, batch.id)
        XCTAssertEqual(fixture.model.stopRequest?.operation, .delete)
        XCTAssertEqual(fixture.model.stopRequest?.scope, .allAndLeave)
    }

    func testTaskWorkStateTracksQueueActivity() async throws {
        let fixture = try await makeFixture()
        XCTAssertFalse(fixture.model.hasTaskWork)

        _ = try await fixture.enqueueActive(operation: .download)
        XCTAssertTrue(fixture.model.hasTaskWork)

        await fixture.queue.stopAll()
        XCTAssertFalse(fixture.model.hasTaskWork)
    }

    func testAttemptLeaveUsesFailedOnlyAndPendingOnlyBatches() async throws {
        let failed = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let pending = ClipTaskBatch(operation: .stitch, clipIDs: [UUID(), UUID()])

        let failedQueue = StopQueue(snapshot: .init(active: nil, pending: [], failed: failed))
        let failedModel = try await makeModel(queue: failedQueue)
        XCTAssertTrue(failedModel.hasTaskWork)
        failedModel.attemptLeave()

        XCTAssertEqual(failedModel.stopRequest?.batchID, failed.id)
        XCTAssertEqual(failedModel.stopRequest?.scope, .allAndLeave)

        let pendingQueue = StopQueue(snapshot: .init(active: nil, pending: [pending], failed: nil))
        let pendingModel = try await makeModel(queue: pendingQueue)
        XCTAssertTrue(pendingModel.hasTaskWork)
        pendingModel.attemptLeave()

        XCTAssertEqual(pendingModel.stopRequest?.batchID, pending.id)
        XCTAssertEqual(pendingModel.stopRequest?.scope, .allAndLeave)
    }

    func testAttemptLeaveWithoutWorkLeavesImmediately() async throws {
        var leaveCount = 0
        let queue = StopQueue(snapshot: .init(active: nil, pending: [], failed: nil))
        let model = try await makeModel(queue: queue, onLeaveAfterStoppingAll: { leaveCount += 1 })

        model.attemptLeave()

        XCTAssertNil(model.stopRequest)
        XCTAssertEqual(leaveCount, 1)
    }

    func testContinueClearsModalWithoutChangingQueueAndExecutorContinues() async throws {
        let fixture = try await makeFixture()
        _ = try await fixture.enqueueActive(operation: .download)
        fixture.model.requestStopCurrent()
        let requestID = try XCTUnwrap(fixture.model.stopRequest?.id)
        let before = fixture.queue.snapshot

        fixture.model.continueCurrentTask(requestID: requestID)

        XCTAssertNil(fixture.model.stopRequest)
        XCTAssertEqual(fixture.queue.snapshot, before)
        XCTAssertEqual(fixture.executor.startedBatches.count, 1)
    }

    func testConfirmCurrentStopsOnlyCurrentBatchAndLeavesLaterBatchRunning() async throws {
        let fixture = try await makeFixture()
        _ = try await fixture.enqueueActive(operation: .download)
        let next = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        XCTAssertTrue(fixture.queue.enqueue(next))
        fixture.model.requestStopCurrent()
        let requestID = try XCTUnwrap(fixture.model.stopRequest?.id)

        await fixture.model.confirmStopRequest(requestID: requestID)
        try await waitUntil { fixture.executor.startedBatches.count == 2 }

        XCTAssertNil(fixture.model.stopRequest)
        XCTAssertEqual(fixture.executor.cancelCurrentCount, 1)
        XCTAssertEqual(fixture.executor.startedBatches.map(\.id), [fixture.executor.startedBatches[0].id, next.id])
        XCTAssertEqual(fixture.leaveCount.value, 0)
    }

    func testConfirmCurrentDoesNotStopReplacementBatchAfterRequestBecomesStale() async throws {
        let original = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let replacement = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        let queue = StopQueue(snapshot: .init(active: original, pending: [], failed: nil))
        let model = try await makeModel(queue: queue)
        model.requestStopCurrent()
        let requestID = try XCTUnwrap(model.stopRequest?.id)
        queue.snapshot = .init(active: replacement, pending: [], failed: nil)

        await model.confirmStopRequest(requestID: requestID)

        XCTAssertNil(model.stopRequest)
        XCTAssertEqual(queue.stopCurrentCount, 0)
        XCTAssertEqual(queue.snapshot.active?.id, replacement.id)
    }

    func testDelayedOldModalActionsDoNotAffectNewRequest() async throws {
        let original = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let replacement = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        let queue = StopQueue(snapshot: .init(active: original, pending: [], failed: nil))
        let model = try await makeModel(queue: queue)
        model.requestStopCurrent()
        let oldRequestID = try XCTUnwrap(model.stopRequest?.id)

        model.consumeTaskQueueEvent(.batchSucceeded(original))
        queue.snapshot = .init(active: replacement, pending: [], failed: nil)
        model.requestStopCurrent()
        let newRequest = try XCTUnwrap(model.stopRequest)

        model.continueCurrentTask(requestID: oldRequestID)
        await model.confirmStopRequest(requestID: oldRequestID)

        XCTAssertEqual(model.stopRequest, newRequest)
        XCTAssertEqual(queue.stopCurrentCount, 0)
        XCTAssertEqual(queue.snapshot.active?.id, replacement.id)
    }

    func testConfirmAllStopsActiveQueueAndLeaves() async throws {
        let fixture = try await makeFixture()
        _ = try await fixture.enqueueActive(operation: .download)
        XCTAssertTrue(fixture.queue.enqueue(.init(operation: .delete, clipIDs: [UUID()])))
        fixture.model.attemptLeave()
        let requestID = try XCTUnwrap(fixture.model.stopRequest?.id)

        await fixture.model.confirmStopRequest(requestID: requestID)

        XCTAssertNil(fixture.model.stopRequest)
        XCTAssertFalse(fixture.queue.hasWork)
        XCTAssertEqual(fixture.executor.cancelCurrentCount, 1)
        XCTAssertEqual(fixture.leaveCount.value, 1)
    }

    func testConfirmAllClearsFailedOnlyAndPendingOnlyQueuesThenLeaves() async throws {
        let failed = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let failedQueue = StopQueue(snapshot: .init(active: nil, pending: [], failed: failed))
        let failedLeave = Counter()
        let failedModel = try await makeModel(queue: failedQueue, onLeaveAfterStoppingAll: {
            failedLeave.value += 1
        })
        failedModel.attemptLeave()
        let failedRequestID = try XCTUnwrap(failedModel.stopRequest?.id)

        await failedModel.confirmStopRequest(requestID: failedRequestID)

        XCTAssertEqual(failedQueue.stopAllCount, 1)
        XCTAssertFalse(failedQueue.hasWork)
        XCTAssertEqual(failedLeave.value, 1)

        let pending = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        let pendingQueue = StopQueue(snapshot: .init(active: nil, pending: [pending], failed: nil))
        let pendingLeave = Counter()
        let pendingModel = try await makeModel(queue: pendingQueue, onLeaveAfterStoppingAll: {
            pendingLeave.value += 1
        })
        pendingModel.attemptLeave()
        let pendingRequestID = try XCTUnwrap(pendingModel.stopRequest?.id)

        await pendingModel.confirmStopRequest(requestID: pendingRequestID)

        XCTAssertEqual(pendingQueue.stopAllCount, 1)
        XCTAssertFalse(pendingQueue.hasWork)
        XCTAssertEqual(pendingLeave.value, 1)
    }

    func testTerminalAndIdleEventsClearStaleStopRequest() async throws {
        let succeeded = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let queue = StopQueue(snapshot: .init(active: succeeded, pending: [], failed: nil))
        let model = try await makeModel(queue: queue)
        model.requestStopCurrent()

        model.consumeTaskQueueEvent(.batchSucceeded(succeeded))
        XCTAssertNil(model.stopRequest)

        let failed = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        queue.snapshot = .init(active: nil, pending: [], failed: failed)
        model.attemptLeave()
        model.consumeTaskQueueEvent(.batchFailed(failed, failedIDs: failed.clipIDs))
        XCTAssertNil(model.stopRequest)

        let stopped = ClipTaskBatch(operation: .stitch, clipIDs: [UUID(), UUID()])
        queue.snapshot = .init(active: stopped, pending: [], failed: nil)
        model.requestStopCurrent()
        model.consumeTaskQueueEvent(.batchStopped(stopped.id))
        XCTAssertNil(model.stopRequest)

        queue.snapshot = .init(active: succeeded, pending: [], failed: nil)
        model.attemptLeave()
        queue.snapshot = .init(active: nil, pending: [], failed: nil)
        model.consumeTaskQueueEvent(.idle)
        XCTAssertNil(model.stopRequest)
    }

    func testModelDoesNotTakeExclusiveOwnershipOfQueueEvents() async throws {
        let queue = StopQueue(snapshot: .init(active: nil, pending: [], failed: nil))
        let eventCount = Counter()
        queue.onEvent = { _ in eventCount.value += 1 }

        _ = try await makeModel(queue: queue)
        queue.onEvent?(.idle)

        XCTAssertEqual(eventCount.value, 1)
    }

    private func makeFixture() async throws -> StopFixture {
        let executor = StopConfirmationExecutor()
        let queue = ClipTaskQueue(
            executor: executor,
            resolveItems: { ids in
                ids.enumerated().map { index, id in
                    ClipTaskItem(
                        clipID: id,
                        displayOrder: index,
                        title: "Clip \(index + 1)",
                        duration: 1,
                        thumbnailURL: nil
                    )
                }
            }
        )
        let leaveCount = Counter()
        let model = try await makeModel(queue: queue, onLeaveAfterStoppingAll: {
            leaveCount.value += 1
        })
        return .init(model: model, queue: queue, executor: executor, leaveCount: leaveCount)
    }

    private func makeModel(
        queue: some ClipStopTaskQueue,
        onLeaveAfterStoppingAll: @escaping @MainActor () -> Void = {}
    ) async throws -> ClipsFeatureModel {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("clip-stop-confirmation-\(UUID().uuidString)", isDirectory: true)
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "clip-stop-user"))
        let session = makeSession()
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
            queue: queue,
            onLeaveAfterStoppingAll: onLeaveAfterStoppingAll
        )
        addTeardownBlock {
            model.stop()
            try? FileManager.default.removeItem(at: root)
        }
        return model
    }

    private func makeSession() -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: "clip-stop-user",
            title: "Stop Confirmation Test",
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
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(CMTime(seconds: 0, preferredTimescale: 600)),
            deadDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            reviewReductionFraction: 1,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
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
private struct StopFixture {
    let model: ClipsFeatureModel
    let queue: ClipTaskQueue
    let executor: StopConfirmationExecutor
    let leaveCount: Counter

    func enqueueActive(operation: ClipTaskOperation) async throws -> ClipTaskBatch {
        let batch = ClipTaskBatch(operation: operation, clipIDs: operation == .stitch ? [UUID(), UUID()] : [UUID()])
        XCTAssertTrue(queue.enqueue(batch))
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(1))
        while executor.startedBatches.isEmpty {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for task execution")
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        return batch
    }
}

@MainActor
private final class StopQueue: ClipStopTaskQueue {
    var snapshot: ClipTaskQueueSnapshot
    var onEvent: ClipTaskQueue.EventHandler?
    private(set) var stopCurrentCount = 0
    private(set) var stopAllCount = 0

    init(snapshot: ClipTaskQueueSnapshot) {
        self.snapshot = snapshot
    }

    var hasWork: Bool {
        snapshot.active != nil || snapshot.failed != nil || !snapshot.pending.isEmpty
    }

    @discardableResult
    func enqueue(_ batch: ClipTaskBatch) -> Bool { false }

    func retryFailed() {}

    func abandonFailed() {}

    func stopCurrent(batchID: UUID) async -> Bool {
        guard snapshot.active?.id == batchID else { return false }
        stopCurrentCount += 1
        snapshot = .init(active: nil, pending: snapshot.pending, failed: snapshot.failed)
        return true
    }

    func stopAll() async {
        stopAllCount += 1
        snapshot = .init(active: nil, pending: [], failed: nil)
    }
}

@MainActor
private final class StopConfirmationExecutor: ClipTaskExecuting {
    private struct ActiveExecution {
        let batch: ClipTaskBatch
        let continuation: CheckedContinuation<ClipTaskExecutionResult, Never>
    }

    private var activeExecutions: [ActiveExecution] = []
    private(set) var startedBatches: [ClipTaskBatch] = []
    private(set) var cancelCurrentCount = 0

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        startedBatches.append(batch)
        return await withCheckedContinuation { continuation in
            activeExecutions.append(.init(batch: batch, continuation: continuation))
        }
    }

    func cancelCurrent() async {
        cancelCurrentCount += 1
        guard !activeExecutions.isEmpty else { return }
        let active = activeExecutions.removeFirst()
        active.continuation.resume(returning: .init(succeededIDs: [], failedIDs: []))
    }
}

@MainActor
private final class Counter {
    var value = 0
}
