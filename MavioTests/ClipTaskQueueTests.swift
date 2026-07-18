import Foundation
import XCTest
@testable import Mavio

@MainActor
final class ClipTaskQueueTests: XCTestCase {
    func testFIFOAndExactDuplicateSuppression() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let ids = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
        XCTAssertFalse(queue.enqueue(.init(operation: .delete, clipIDs: ids)))

        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive()
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
        await executor.finishActive()
        try await waitUntil { !queue.hasWork }
    }

    func testExactDuplicateSuppressionIncludesFailedBatch() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let ids = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: [], failed: ids)
        try await waitUntil { queue.failedBatch != nil }

        XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
    }

    func testPhotosPermissionIssueEmitsDedicatedEventWithoutFailedBatch() async throws {
        let id = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [id])))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(issue: .photosAccessDenied)
        try await waitUntil { !queue.hasWork }

        XCTAssertNil(queue.failedBatch)
        XCTAssertTrue(events.contains { event in
            guard case let .photosPermissionDenied(batch) = event else { return false }
            return batch.clipIDs == [id]
        })
    }

    func testOriginalBatchDuplicateIsSuppressedWhileRevalidatedBatchIsActive() async throws {
        let first = UUID()
        let missing = UUID()
        let second = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [
                Self.item(id: first, displayOrder: 20),
                Self.item(id: second, displayOrder: 10)
            ]
        }
        let originalBatch = ClipTaskBatch(
            operation: .download,
            clipIDs: [first, missing, second]
        )

        XCTAssertTrue(queue.enqueue(originalBatch))
        try await waitUntil { executor.startedBatches.count == 1 }

        XCTAssertEqual(executor.startedBatches[0].clipIDs, [second, first])
        XCTAssertFalse(queue.enqueue(originalBatch))
    }

    func testOriginalBatchDuplicateIsSuppressedWhenOnlyASubsetFails() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let originalBatch = ClipTaskBatch(operation: .download, clipIDs: ids)
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)

        XCTAssertTrue(queue.enqueue(originalBatch))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(failed: [ids[1]])
        try await waitUntil { queue.failedBatch?.clipIDs == [ids[1]] }

        XCTAssertFalse(queue.enqueue(originalBatch))
    }

    func testSnapshotDoesNotChangeWhenSelectionChanges() {
        let ids = [UUID(), UUID()]
        let batch = ClipTaskBatch(operation: .download, clipIDs: ids)
        var selection = ids

        selection.removeAll()

        XCTAssertEqual(batch.clipIDs, ids)
    }

    func testRevalidationPrunesMissingItemsAndSortsCurrentDisplayOrder() async throws {
        let first = UUID()
        let missing = UUID()
        let second = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [
                Self.item(id: first, displayOrder: 20),
                Self.item(id: second, displayOrder: 10)
            ]
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [first, missing, second])))
        try await waitUntil { executor.startedBatches.count == 1 }

        XCTAssertEqual(executor.startedBatches[0].clipIDs, [second, first])
        XCTAssertEqual(executor.startedItems[0].map(\.clipID), [second, first])
    }

    func testEmptyRevalidatedBatchSkipsWithoutExecuting() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in [] }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    func testStitchWithFewerThanTwoRevalidatedItemsSkipsWithoutExecuting() async throws {
        let survivingID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [Self.item(id: survivingID, displayOrder: 1)]
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: [survivingID, UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    func testMultiClipNonStitchProgressChangesCurrentItemAtEqualShareBoundariesWithoutDroppingProgress() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }

        await executor.reportProgress(0.32)
        await executor.reportProgress(1.0 / 3.0)
        await executor.reportProgress(0.5)
        await executor.reportProgress(2.0 / 3.0)
        await executor.reportProgress(0.9)

        let itemChanges = events.compactMap { event -> (UUID, Double)? in
            guard case let .itemChanged(_, item, progress) = event else { return nil }
            return (item.clipID, progress)
        }
        let progressEvents = events.compactMap { event -> Double? in
            guard case let .progress(_, progress) = event else { return nil }
            return progress
        }

        XCTAssertEqual(itemChanges.map(\.0), [ids[1], ids[2]])
        XCTAssertEqual(itemChanges.map(\.1), [1.0 / 3.0, 2.0 / 3.0])
        XCTAssertEqual(progressEvents, [0.32, 1.0 / 3.0, 0.5, 2.0 / 3.0, 0.9])
    }

    func testMultiClipProgressJumpEmitsEveryCrossedItemAtItsBoundary() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }

        await executor.reportProgress(0.2)
        await executor.reportProgress(0.9)

        let itemChanges = events.compactMap { event -> (UUID, Double)? in
            guard case let .itemChanged(_, item, progress) = event else { return nil }
            return (item.clipID, progress)
        }
        let progressEvents = events.compactMap { event -> Double? in
            guard case let .progress(_, progress) = event else { return nil }
            return progress
        }

        XCTAssertEqual(itemChanges.map(\.0), [ids[1], ids[2]])
        XCTAssertEqual(itemChanges.map(\.1), [1.0 / 3.0, 2.0 / 3.0])
        XCTAssertEqual(progressEvents, [0.2, 0.9])
    }

    func testStopCurrentWhilePreExecutorGateIsBlockedSkipsStoppedBatchAndStartsNext() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let firstBatch = ClipTaskBatch(operation: .download, clipIDs: [firstID])
        let secondBatch = ClipTaskBatch(operation: .delete, clipIDs: [secondID])
        let gate = PreExecutorGate()
        let stopped = BatchStoppedGate()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor, beforeExecution: { batch in
            await gate.wait(for: batch.id)
        })
        queue.onEvent = { event in
            if case let .batchStopped(batchID) = event {
                stopped.signal(batchID)
            }
        }

        XCTAssertTrue(queue.enqueue(firstBatch))
        XCTAssertTrue(queue.enqueue(secondBatch))
        await gate.waitUntilEntered(firstBatch.id)

        let stopTask = Task { await queue.stopCurrent() }
        await stopped.waitUntilStopped(firstBatch.id)
        XCTAssertEqual(queue.activeBatch?.id, firstBatch.id)

        gate.release(firstBatch.id)
        await stopTask.value
        await gate.waitUntilEntered(secondBatch.id)
        XCTAssertTrue(executor.startedBatches.isEmpty)

        gate.release(secondBatch.id)
        try await waitUntil { executor.startedBatches.count == 1 }

        XCTAssertEqual(executor.startedBatches.map(\.clipIDs), [[secondID]])
    }

    func testStopAllWhilePreExecutorGateIsBlockedSkipsStoppedBatchAndClearsPending() async {
        let firstID = UUID()
        let secondID = UUID()
        let firstBatch = ClipTaskBatch(operation: .download, clipIDs: [firstID])
        let secondBatch = ClipTaskBatch(operation: .delete, clipIDs: [secondID])
        let gate = PreExecutorGate()
        let stopped = BatchStoppedGate()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor, beforeExecution: { batch in
            await gate.wait(for: batch.id)
        })
        queue.onEvent = { event in
            if case let .batchStopped(batchID) = event {
                stopped.signal(batchID)
            }
        }

        XCTAssertTrue(queue.enqueue(firstBatch))
        XCTAssertTrue(queue.enqueue(secondBatch))
        await gate.waitUntilEntered(firstBatch.id)

        let stopTask = Task { await queue.stopAll() }
        await stopped.waitUntilStopped(firstBatch.id)
        XCTAssertEqual(queue.activeBatch?.id, firstBatch.id)
        gate.release(firstBatch.id)
        await stopTask.value

        XCTAssertTrue(executor.startedBatches.isEmpty)
        XCTAssertFalse(queue.hasWork)
    }

    func testStopCurrentRetainsActiveReservationUntilCancellationCompletes() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let firstIDs = [UUID(), UUID()]
        let secondIDs = [UUID(), UUID()]
        let thirdIDs = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: firstIDs)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: secondIDs)))
        try await waitUntil { executor.startedBatches.count == 1 }

        let stopTask = Task { await queue.stopCurrent() }
        try await waitUntil { executor.isCancelling }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: thirdIDs)))
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertEqual(queue.activeBatch?.operation, .download)

        await executor.finishCancellation()
        await stopTask.value
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    func testStopAllRejectsNewBatchesUntilCancellationCompletes() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let firstIDs = [UUID(), UUID()]
        let nextIDs = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: firstIDs)))
        try await waitUntil { executor.startedBatches.count == 1 }

        let stopTask = Task { await queue.stopAll() }
        try await waitUntil { executor.isCancelling }

        XCTAssertFalse(queue.enqueue(.init(operation: .delete, clipIDs: nextIDs)))
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertEqual(queue.activeBatch?.operation, .download)

        await executor.finishCancellation()
        await stopTask.value
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertFalse(queue.hasWork)
    }

    func testStopCurrentByIDDoesNotCancelReplacementBatch() async throws {
        let first = ClipTaskBatch(operation: .download, clipIDs: [UUID()])
        let replacement = ClipTaskBatch(operation: .delete, clipIDs: [UUID()])
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)

        XCTAssertTrue(queue.enqueue(first))
        XCTAssertTrue(queue.enqueue(replacement))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: first.clipIDs, failed: [])
        try await waitUntil { queue.activeBatch?.id == replacement.id }

        let stopped = await queue.stopCurrent(batchID: first.id)

        XCTAssertFalse(stopped)
        XCTAssertEqual(queue.activeBatch?.id, replacement.id)
        XCTAssertFalse(executor.isCancelling)
    }

    func testPartialFailurePausesLaterBatchAndRetryUsesOnlyFailedIDs() async throws {
        let firstIDs = [UUID(), UUID(), UUID()]
        let nextID = UUID()
        let originalBatch = ClipTaskBatch(operation: .download, clipIDs: firstIDs)
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(originalBatch))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }

        await executor.finishActive(succeeded: [firstIDs[0], firstIDs[2]], failed: [firstIDs[1]])
        try await waitUntil { queue.failedBatch != nil }

        let failedBatch = try XCTUnwrap(queue.failedBatch)
        XCTAssertEqual(failedBatch.clipIDs, [firstIDs[1]])
        XCTAssertEqual(failedBatch.originalBatchID, originalBatch.originalBatchID)
        XCTAssertEqual(failedBatch.deduplicationKey, originalBatch.deduplicationKey)
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertTrue(events.contains(.batchFailed(failedBatch, failedIDs: [firstIDs[1]])))

        queue.retryFailed()
        try await waitUntil { executor.startedBatches.count == 2 }
        XCTAssertEqual(executor.startedBatches[1].clipIDs, [firstIDs[1]])
        XCTAssertFalse(queue.enqueue(originalBatch))

        await executor.finishActive()
        try await waitUntil { executor.startedBatches.count == 3 }
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .download, .delete])
    }

    func testCommittedItemsEventPrecedesPartialFailureTerminalEvent() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }
        let batch = ClipTaskBatch(operation: .delete, clipIDs: ids)

        XCTAssertTrue(queue.enqueue(batch))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: [ids[0], ids[2]], failed: [ids[1]])
        try await waitUntil { queue.failedBatch != nil }

        let committedIndex = try XCTUnwrap(events.firstIndex {
            $0 == .itemsCommitted(batch, succeededIDs: [ids[0], ids[2]])
        })
        let failedIndex = try XCTUnwrap(events.firstIndex {
            if case .batchFailed = $0 { return true }
            return false
        })
        XCTAssertLessThan(committedIndex, failedIndex)
    }

    func testCommittedDeleteStillEmitsAfterStopBegins() async throws {
        let ids = [UUID(), UUID()]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }
        let batch = ClipTaskBatch(operation: .delete, clipIDs: ids)

        XCTAssertTrue(queue.enqueue(batch))
        try await waitUntil { executor.startedBatches.count == 1 }
        let stopTask = Task { await queue.stopCurrent() }
        try await waitUntil { executor.isCancelling }
        await executor.reportCommittedFromActive([ids[0]])
        await executor.finishCancellation()
        await stopTask.value

        XCTAssertTrue(events.contains(.itemsCommitted(batch, succeededIDs: [ids[0]])))
    }

    func testQueueFailurePresentsFirstFailedClipAfterLaterItemsWereProcessed() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let items = ids.enumerated().map { index, id in
            Self.item(id: id, displayOrder: index)
        }
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in items }
        let presenter = ClipsTaskFeedbackPresenter()
        queue.onEvent = { presenter.consume($0) }
        defer { presenter.clear() }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.reportProgress(0.9)
        await executor.finishActive(succeeded: [ids[1], ids[2]], failed: [ids[0]])
        try await waitUntil { queue.failedBatch != nil }

        XCTAssertEqual(presenter.card?.phase, .failed)
        XCTAssertEqual(presenter.card?.item.clipID, ids[0])
        XCTAssertEqual(presenter.card?.batch.clipIDs, [ids[0]])
    }

    func testStitchStartPublishesFirstItemAndAggregateSelectionPresentation() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let items = [
            Self.item(id: ids[0], displayOrder: 0, duration: 11),
            Self.item(id: ids[1], displayOrder: 1, duration: 12),
            Self.item(id: ids[2], displayOrder: 2, duration: 13)
        ]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in items }
        var started: (ClipTaskBatch, ClipTaskItem)?
        queue.onEvent = { event in
            if case let .batchStarted(batch, item) = event {
                started = (batch, item)
            }
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: ids)))
        try await waitUntil { started != nil }

        XCTAssertEqual(started?.1, items[0])
        XCTAssertEqual(started?.0.aggregateDuration, 36)
        XCTAssertEqual(started?.0.clipIDs.count, 3)
        await executor.finishActive()
    }

    func testAbandonFailedClearsFailureAndStartsNextPendingBatch() async throws {
        let failedID = UUID()
        let nextID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [failedID])))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(failed: [failedID])
        try await waitUntil { queue.failedBatch != nil }

        queue.abandonFailed()
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertNil(queue.failedBatch)
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    func testRetryPrunesMissingFailedIDsAndResumesNextPendingBatch() async throws {
        let failedID = UUID()
        let nextID = UUID()
        var resolvableIDs: Set<UUID> = [failedID, nextID]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { requestedIDs in
            requestedIDs.enumerated().compactMap { index, id in
                guard resolvableIDs.contains(id) else { return nil }
                return Self.item(id: id, displayOrder: index)
            }
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [failedID])))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(failed: [failedID])
        try await waitUntil { queue.failedBatch != nil }

        resolvableIDs.remove(failedID)
        queue.retryFailed()
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertNil(queue.failedBatch)
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    func testStitchRetryPrunesToFewerThanTwoItemsAndResumesNextPendingBatch() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let nextID = UUID()
        var resolvableIDs: Set<UUID> = [firstID, secondID, nextID]
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { requestedIDs in
            requestedIDs.enumerated().compactMap { index, id in
                guard resolvableIDs.contains(id) else { return nil }
                return Self.item(id: id, displayOrder: index)
            }
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: [firstID, secondID])))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: [], failed: [firstID, secondID])
        try await waitUntil { queue.failedBatch != nil }
        XCTAssertEqual(queue.failedBatch?.clipIDs, [firstID, secondID])

        resolvableIDs.remove(secondID)
        queue.retryFailed()
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertNil(queue.failedBatch)
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.stitch, .delete])
    }

    func testStopCurrentEmitsOnlyStoppedOutcomeAndStartsNextBatch() async throws {
        let firstID = UUID()
        let nextID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [firstID])))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }
        let stoppedBatchID = try XCTUnwrap(queue.activeBatch?.id)

        let stopTask = Task { await queue.stopCurrent() }
        try await waitUntil { executor.isCancelling }
        await executor.finishCancellation()
        await stopTask.value
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertTrue(events.contains(.batchStopped(stoppedBatchID)))
        XCTAssertFalse(events.contains { event in
            if case .batchSucceeded = event { return true }
            if case .batchFailed = event { return true }
            return false
        })
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    func testStopAllCancelsActiveAndClearsPendingWithoutTerminalOutcome() async throws {
        let firstID = UUID()
        let nextID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        var events: [ClipTaskQueueEvent] = []
        queue.onEvent = { events.append($0) }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [firstID])))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: [nextID])))
        try await waitUntil { executor.startedBatches.count == 1 }
        let stoppedBatchID = try XCTUnwrap(queue.activeBatch?.id)

        let stopTask = Task { await queue.stopAll() }
        try await waitUntil { executor.isCancelling }
        await executor.finishCancellation()
        await stopTask.value
        try await waitUntil { !queue.hasWork }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertTrue(events.contains(.batchStopped(stoppedBatchID)))
        XCTAssertFalse(events.contains { event in
            if case .batchSucceeded = event { return true }
            if case .batchFailed = event { return true }
            return false
        })
    }

    private static func makeQueue(
        executor: ControlledClipTaskExecutor,
        resolveItems: @escaping ClipTaskQueue.ItemResolver = { ids in
            ids.enumerated().map { index, id in
                item(id: id, displayOrder: index)
            }
        },
        beforeExecution: @escaping ClipTaskQueue.ExecutionGate = { _ in }
    ) -> ClipTaskQueue {
        ClipTaskQueue(
            executor: executor,
            resolveItems: resolveItems,
            beforeExecution: beforeExecution
        )
    }

    private static func item(id: UUID, displayOrder: Int, duration: TimeInterval = 1) -> ClipTaskItem {
        ClipTaskItem(
            clipID: id,
            displayOrder: displayOrder,
            title: "Clip \(displayOrder)",
            duration: duration,
            thumbnailURL: nil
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
private final class PreExecutorGate {
    private var enteredBatchIDs: Set<UUID> = []
    private var entryContinuations: [UUID: CheckedContinuation<Void, Never>] = [:]
    private var releaseContinuations: [UUID: CheckedContinuation<Void, Never>] = [:]

    func wait(for batchID: UUID) async {
        enteredBatchIDs.insert(batchID)
        entryContinuations.removeValue(forKey: batchID)?.resume()

        await withCheckedContinuation { continuation in
            releaseContinuations[batchID] = continuation
        }
    }

    func waitUntilEntered(_ batchID: UUID) async {
        guard !enteredBatchIDs.contains(batchID) else { return }

        await withCheckedContinuation { continuation in
            entryContinuations[batchID] = continuation
        }
    }

    func release(_ batchID: UUID) {
        releaseContinuations.removeValue(forKey: batchID)?.resume()
    }
}

@MainActor
private final class BatchStoppedGate {
    private var stoppedBatchIDs: Set<UUID> = []
    private var continuations: [UUID: CheckedContinuation<Void, Never>] = [:]

    func signal(_ batchID: UUID) {
        stoppedBatchIDs.insert(batchID)
        continuations.removeValue(forKey: batchID)?.resume()
    }

    func waitUntilStopped(_ batchID: UUID) async {
        guard !stoppedBatchIDs.contains(batchID) else { return }

        await withCheckedContinuation { continuation in
            continuations[batchID] = continuation
        }
    }
}

@MainActor
private final class ControlledClipTaskExecutor: ClipTaskExecuting {
    private struct ActiveExecution {
        let batch: ClipTaskBatch
        let progress: @Sendable (Double) async -> Void
        let committed: @Sendable ([UUID]) async -> Void
        let continuation: CheckedContinuation<ClipTaskExecutionResult, Never>
    }

    private var activeExecutions: [ActiveExecution] = []
    private var cancellationContinuation: CheckedContinuation<Void, Never>?
    private(set) var startedBatches: [ClipTaskBatch] = []
    private(set) var startedItems: [[ClipTaskItem]] = []
    private(set) var isCancelling = false

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        startedBatches.append(batch)
        startedItems.append(items)

        return await withCheckedContinuation { continuation in
            activeExecutions.append(
                .init(
                    batch: batch,
                    progress: progress,
                    committed: committed,
                    continuation: continuation
                )
            )
        }
    }

    func reportProgress(_ progress: Double) async {
        guard let active = activeExecutions.first else { return }
        await active.progress(progress)
    }

    func cancelCurrent() async {
        guard !activeExecutions.isEmpty else { return }
        isCancelling = true
        await withCheckedContinuation { continuation in
            cancellationContinuation = continuation
        }
        isCancelling = false

        let active = activeExecutions.removeFirst()
        active.continuation.resume(
            returning: .init(succeededIDs: [], failedIDs: [])
        )
    }

    func finishCancellation() async {
        let continuation = cancellationContinuation
        cancellationContinuation = nil
        continuation?.resume()
    }

    func finishActive(
        succeeded: [UUID]? = nil,
        failed: [UUID] = [],
        issue: ClipTaskExecutionIssue? = nil
    ) async {
        guard !activeExecutions.isEmpty else { return }
        let active = activeExecutions.removeFirst()
        let succeededIDs = succeeded
            ?? (issue == nil ? active.batch.clipIDs.filter { !failed.contains($0) } : [])
        await active.committed(succeededIDs)
        active.continuation.resume(
            returning: .init(
                succeededIDs: succeededIDs,
                failedIDs: failed,
                issue: issue
            )
        )
    }

    func reportCommittedFromActive(_ ids: [UUID]) async {
        guard let active = activeExecutions.first else { return }
        await active.committed(ids)
    }
}
