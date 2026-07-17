import Foundation
import XCTest
@testable import Mavio

@MainActor
final class ClipTaskQueueTests: XCTestCase {
    func testFIFOAndExactDuplicateSuppression() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = ClipTaskQueue(executor: executor)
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
        let queue = ClipTaskQueue(executor: executor)
        let ids = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: [], failed: ids)
        try await waitUntil { queue.failedBatch != nil }

        XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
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
        let queue = ClipTaskQueue(executor: executor) { _ in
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
        let queue = ClipTaskQueue(executor: executor, resolveItems: { _ in [] })

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    func testStitchWithFewerThanTwoRevalidatedItemsSkipsWithoutExecuting() async throws {
        let survivingID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = ClipTaskQueue(executor: executor) { _ in
            [Self.item(id: survivingID, displayOrder: 1)]
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: [survivingID, UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    private static func item(id: UUID, displayOrder: Int) -> ClipTaskItem {
        ClipTaskItem(
            clipID: id,
            displayOrder: displayOrder,
            title: "Clip \(displayOrder)",
            duration: 1,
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
private final class ControlledClipTaskExecutor: ClipTaskExecuting {
    private struct ActiveExecution {
        let batch: ClipTaskBatch
        let continuation: CheckedContinuation<ClipTaskExecutionResult, Never>
    }

    private var activeExecutions: [ActiveExecution] = []

    private(set) var startedBatches: [ClipTaskBatch] = []
    private(set) var startedItems: [[ClipTaskItem]] = []

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult {
        startedBatches.append(batch)
        startedItems.append(items)

        return await withCheckedContinuation { continuation in
            activeExecutions.append(.init(batch: batch, continuation: continuation))
        }
    }

    func cancelCurrent() async {
        guard !activeExecutions.isEmpty else { return }
        let active = activeExecutions.removeFirst()
        active.continuation.resume(
            returning: .init(succeededIDs: [], failedIDs: [])
        )
    }

    func finishActive(succeeded: [UUID]? = nil, failed: [UUID] = []) async {
        guard !activeExecutions.isEmpty else { return }
        let active = activeExecutions.removeFirst()
        let succeededIDs = succeeded ?? active.batch.clipIDs.filter { !failed.contains($0) }
        active.continuation.resume(
            returning: .init(succeededIDs: succeededIDs, failedIDs: failed)
        )
    }
}
