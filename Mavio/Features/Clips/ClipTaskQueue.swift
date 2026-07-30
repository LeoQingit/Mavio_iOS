import Foundation
import Observation

enum ClipTaskOperation: String, Equatable, Sendable {
    case download
    case stitch
    case delete
}

struct ClipTaskBatch: Identifiable, Equatable, Sendable {
    let id: UUID
    let operation: ClipTaskOperation
    let clipIDs: [UUID]
    let originalBatchID: UUID
    let originalDeduplicationKey: String
    let aggregateDuration: TimeInterval?

    init(
        id: UUID = UUID(),
        operation: ClipTaskOperation,
        clipIDs: [UUID],
        originalBatchID: UUID? = nil,
        originalDeduplicationKey: String? = nil,
        aggregateDuration: TimeInterval? = nil
    ) {
        self.id = id
        self.operation = operation
        self.clipIDs = clipIDs
        self.originalBatchID = originalBatchID ?? id
        self.originalDeduplicationKey = originalDeduplicationKey
            ?? operation.rawValue + ":" + clipIDs.map(\.uuidString).joined(separator: ",")
        self.aggregateDuration = aggregateDuration
    }

    var deduplicationKey: String {
        originalDeduplicationKey
    }
}

struct ClipTaskItem: Equatable, Sendable {
    let clipID: UUID
    let displayOrder: Int
    let title: String
    let duration: TimeInterval
    let thumbnailURL: URL?
}

struct ClipTaskQueueSnapshot: Equatable, Sendable {
    let active: ClipTaskBatch?
    let pending: [ClipTaskBatch]
    let failed: ClipTaskBatch?
}

enum ClipTaskQueueEvent: Equatable, Sendable {
    case batchStarted(ClipTaskBatch, ClipTaskItem)
    case itemChanged(ClipTaskBatch, ClipTaskItem, Double)
    case progress(ClipTaskBatch.ID, Double)
    case itemsCommitted(ClipTaskBatch, succeededIDs: [UUID])
    case batchSucceeded(ClipTaskBatch)
    case batchFailed(ClipTaskBatch, failedIDs: [UUID])
    case photosPermissionDenied(ClipTaskBatch)
    case batchStopped(ClipTaskBatch.ID)
    case idle
}

enum ClipTaskExecutionIssue: Equatable, Sendable {
    case photosAccessDenied
}

struct ClipTaskExecutionResult: Equatable, Sendable {
    let succeededIDs: [UUID]
    let failedIDs: [UUID]
    let issue: ClipTaskExecutionIssue?

    init(
        succeededIDs: [UUID],
        failedIDs: [UUID],
        issue: ClipTaskExecutionIssue? = nil
    ) {
        self.succeededIDs = succeededIDs
        self.failedIDs = failedIDs
        self.issue = issue
    }
}

@MainActor
protocol ClipTaskExecuting: AnyObject {
    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult

    func cancelCurrent() async
}

extension ClipTaskExecuting {
    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult {
        await execute(batch: batch, items: items, progress: progress, committed: { _ in })
    }
}

@MainActor
@Observable
final class ClipTaskQueue {
    typealias ItemResolver = @MainActor ([UUID]) -> [ClipTaskItem]
    typealias EventHandler = @MainActor (ClipTaskQueueEvent) -> Void
    typealias ExecutionGate = @MainActor (ClipTaskBatch) async -> Void

    private let executor: any ClipTaskExecuting
    private let resolveItems: ItemResolver
    private let beforeExecution: ExecutionGate
    @ObservationIgnored private var executionTask: Task<Void, Never>?
    @ObservationIgnored private var executionID: UUID?
    @ObservationIgnored private var isCancellingActiveExecution = false
    @ObservationIgnored private var isStoppingAll = false
    @ObservationIgnored private var activeItemIndex = 0

    private(set) var activeBatch: ClipTaskBatch?
    private(set) var pendingBatches: [ClipTaskBatch] = []
    private(set) var failedBatch: ClipTaskBatch?
    var onEvent: EventHandler?

    init(
        executor: some ClipTaskExecuting,
        resolveItems: @escaping ItemResolver,
        beforeExecution: @escaping ExecutionGate = { _ in }
    ) {
        self.executor = executor
        self.resolveItems = resolveItems
        self.beforeExecution = beforeExecution
    }

    var snapshot: ClipTaskQueueSnapshot {
        .init(active: activeBatch, pending: pendingBatches, failed: failedBatch)
    }

    var hasWork: Bool {
        activeBatch != nil || !pendingBatches.isEmpty || failedBatch != nil
    }

    @discardableResult
    func enqueue(_ batch: ClipTaskBatch) -> Bool {
        guard !isStoppingAll, !containsDuplicate(of: batch) else { return false }
        pendingBatches.append(batch)
        startNextIfPossible()
        return true
    }

    func retryFailed() {
        guard let failedBatch else { return }
        self.failedBatch = nil
        pendingBatches.insert(failedBatch, at: 0)
        startNextIfPossible()
    }

    func abandonFailed() {
        guard failedBatch != nil else { return }
        failedBatch = nil
        startNextIfPossible()
    }

    func stopCurrent() async {
        guard let activeBatch else { return }
        await stop(activeBatch)
    }

    @discardableResult
    func stopCurrent(batchID: UUID) async -> Bool {
        guard let activeBatch, activeBatch.id == batchID else { return false }
        await stop(activeBatch)
        return true
    }

    func stopAll() async {
        guard !isStoppingAll else { return }
        isStoppingAll = true
        pendingBatches.removeAll()
        failedBatch = nil

        guard let activeBatch else {
            isStoppingAll = false
            startNextIfPossible()
            return
        }
        await stop(activeBatch)
        pendingBatches.removeAll()
        failedBatch = nil
        isStoppingAll = false
        startNextIfPossible()
    }

    private func containsDuplicate(of batch: ClipTaskBatch) -> Bool {
        let key = batch.deduplicationKey
        return activeBatch?.deduplicationKey == key
            || failedBatch?.deduplicationKey == key
            || pendingBatches.contains { $0.deduplicationKey == key }
    }

    private func startNextIfPossible() {
        guard activeBatch == nil,
              failedBatch == nil,
              !isCancellingActiveExecution,
              !isStoppingAll else { return }

        while !pendingBatches.isEmpty {
            let queuedBatch = pendingBatches.removeFirst()
            let items = revalidatedItems(for: queuedBatch)
            guard !items.isEmpty else { continue }
            guard queuedBatch.operation != .stitch || items.count >= 2 else { continue }

            let batch = ClipTaskBatch(
                id: queuedBatch.id,
                operation: queuedBatch.operation,
                clipIDs: items.map(\.clipID),
                originalBatchID: queuedBatch.originalBatchID,
                originalDeduplicationKey: queuedBatch.deduplicationKey,
                aggregateDuration: queuedBatch.operation == .stitch
                    ? items.reduce(0) { $0 + $1.duration }
                    : nil
            )
            let executionID = UUID()
            activeBatch = batch
            self.executionID = executionID
            activeItemIndex = 0
            emit(.batchStarted(batch, items[0]))

            executionTask = Task { @MainActor [weak self, executor] in
                guard let self,
                      !Task.isCancelled,
                      self.isCurrentExecution(batch, executionID: executionID)
                else { return }

                await self.beforeExecution(batch)

                guard !Task.isCancelled,
                      self.isCurrentExecution(batch, executionID: executionID)
                else { return }

                let result = await executor.execute(
                    batch: batch,
                    items: items,
                    progress: { [weak self] progress in
                        await self?.report(
                            progress: progress,
                            for: batch,
                            items: items,
                            executionID: executionID
                        )
                    },
                    committed: { [weak self] succeededIDs in
                        await self?.reportCommitted(
                            succeededIDs,
                            for: batch,
                            executionID: executionID
                        )
                    }
                )
                self.finish(result, for: batch, executionID: executionID)
            }
            return
        }

        emit(.idle)
    }

    private func isCurrentExecution(_ batch: ClipTaskBatch, executionID: UUID) -> Bool {
        activeBatch?.id == batch.id && self.executionID == executionID
    }

    private func revalidatedItems(for batch: ClipTaskBatch) -> [ClipTaskItem] {
        let resolvedItems = resolveItems(batch.clipIDs)
        let itemsByID = Dictionary(uniqueKeysWithValues: resolvedItems.map { ($0.clipID, $0) })

        return batch.clipIDs.compactMap { itemsByID[$0] }
            .sorted { $0.displayOrder < $1.displayOrder }
    }

    private func report(
        progress: Double,
        for batch: ClipTaskBatch,
        items: [ClipTaskItem],
        executionID: UUID
    ) {
        guard activeBatch?.id == batch.id, self.executionID == executionID else { return }
        let normalizedProgress = min(max(progress, 0), 1)
        if batch.operation != .stitch, items.count > 1 {
            let currentItemIndex = min(Int(normalizedProgress * Double(items.count)), items.count - 1)
            if currentItemIndex > activeItemIndex {
                for itemIndex in (activeItemIndex + 1)...currentItemIndex {
                    activeItemIndex = itemIndex
                    let boundaryProgress = Double(itemIndex) / Double(items.count)
                    emit(.itemChanged(batch, items[itemIndex], boundaryProgress))
                }
            }
        }
        emit(.progress(batch.id, normalizedProgress))
    }

    private func finish(
        _ result: ClipTaskExecutionResult,
        for batch: ClipTaskBatch,
        executionID: UUID
    ) {
        guard activeBatch?.id == batch.id, self.executionID == executionID else { return }

        activeBatch = nil
        self.executionID = nil
        activeItemIndex = 0
        executionTask = nil

        if result.issue == .photosAccessDenied {
            emit(.photosPermissionDenied(batch))
            startNextIfPossible()
            return
        }

        let failedIDs = orderedIDs(result.failedIDs, in: batch)
        guard failedIDs.isEmpty else {
            let failureBatch = ClipTaskBatch(
                operation: batch.operation,
                clipIDs: failedIDs,
                originalBatchID: batch.originalBatchID,
                originalDeduplicationKey: batch.deduplicationKey,
                aggregateDuration: batch.aggregateDuration
            )
            failedBatch = failureBatch
            emit(.batchFailed(failureBatch, failedIDs: failedIDs))
            return
        }

        emit(.batchSucceeded(batch))
        startNextIfPossible()
    }

    private func orderedIDs(_ ids: [UUID], in batch: ClipTaskBatch) -> [UUID] {
        let idSet = Set(ids)
        return batch.clipIDs.filter { idSet.contains($0) }
    }

    private func reportCommitted(
        _ succeededIDs: [UUID],
        for batch: ClipTaskBatch,
        executionID: UUID
    ) {
        guard activeBatch?.id == batch.id,
              self.executionID == executionID || isCancellingActiveExecution else { return }
        let orderedSucceededIDs = orderedIDs(succeededIDs, in: batch)
        guard !orderedSucceededIDs.isEmpty else { return }
        emit(.itemsCommitted(batch, succeededIDs: orderedSucceededIDs))
    }

    private func stop(_ batch: ClipTaskBatch) async {
        guard activeBatch?.id == batch.id, !isCancellingActiveExecution else { return }

        isCancellingActiveExecution = true
        let stoppedExecutionTask = invalidateActiveCompletion()
        emit(.batchStopped(batch.id))
        await executor.cancelCurrent()
        await stoppedExecutionTask?.value
        completeActiveCancellation(for: batch)
        startNextIfPossible()
    }

    private func invalidateActiveCompletion() -> Task<Void, Never>? {
        let stoppedExecutionTask = executionTask
        stoppedExecutionTask?.cancel()
        executionID = nil
        activeItemIndex = 0
        return stoppedExecutionTask
    }

    private func completeActiveCancellation(for batch: ClipTaskBatch) {
        guard activeBatch?.id == batch.id else { return }

        activeBatch = nil
        executionTask = nil
        isCancellingActiveExecution = false
    }

    private func emit(_ event: ClipTaskQueueEvent) {
        onEvent?(event)
    }
}
