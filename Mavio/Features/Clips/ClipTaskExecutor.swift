import AVFoundation
import Foundation

struct ClipTaskExecutorAdapter {
    let sourceRange: @MainActor @Sendable (UUID) -> CMTimeRange?
    let requestPhotoAccess: @MainActor @Sendable () async throws -> Void
    let export: @MainActor @Sendable (
        [CMTimeRange],
        URL,
        @escaping @Sendable (Double) async -> Void
    ) async throws -> URL
    let saveToPhotos: @MainActor @Sendable (URL) async throws -> Void
    let deleteClip: @MainActor @Sendable (UUID) async throws -> Void
    let removeOutput: @MainActor @Sendable (URL) -> Void
}

@MainActor
final class ClipTaskExecutor: ClipTaskExecuting {
    private struct ActiveExecution {
        let id: UUID
        let task: Task<ClipTaskExecutionResult, Never>
    }

    private let adapter: ClipTaskExecutorAdapter
    private let outputDirectory: URL
    private var activeExecution: ActiveExecution?

    init(
        sessionID: UUID,
        sourceURL: URL,
        paths: AnalysisSessionPaths,
        coordinator: AnalysisSessionCoordinator,
        exportService: ClipExportService = .init()
    ) {
        self.outputDirectory = paths.exports
        adapter = .init(
            sourceRange: { clipID in
                coordinator.session(id: sessionID)?.clips.first { $0.id == clipID }?.sourceRange.cmTimeRange
            },
            requestPhotoAccess: {
                try await exportService.requestPhotoAccess()
            },
            export: { ranges, destinationURL, progress in
                try await exportService.export(
                    sourceURL: sourceURL,
                    ranges: ranges,
                    destinationURL: destinationURL,
                    progress: progress
                )
            },
            saveToPhotos: { videoURL in
                try await exportService.saveToPhotos(videoURL: videoURL)
            },
            deleteClip: { clipID in
                _ = try await coordinator.deleteClip(sessionID: sessionID, clipID: clipID)
            },
            removeOutput: { url in
                try? FileManager.default.removeItem(at: url)
            }
        )
    }

    init(
        adapter: ClipTaskExecutorAdapter,
        outputDirectory: URL = FileManager.default.temporaryDirectory
    ) {
        self.adapter = adapter
        self.outputDirectory = outputDirectory
    }

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        while let activeExecution {
            _ = await activeExecution.task.value
            clearActiveExecution(id: activeExecution.id)
        }
        guard !Task.isCancelled else {
            return ClipTaskExecutionResult(succeededIDs: [], failedIDs: [])
        }

        let id = UUID()
        let task = Task { @MainActor [weak self] in
            guard let self else {
                return ClipTaskExecutionResult(succeededIDs: [], failedIDs: [])
            }
            return await self.run(
                batch: batch,
                items: items,
                executionID: id,
                progress: progress,
                committed: committed
            )
        }
        activeExecution = .init(id: id, task: task)
        let result = await task.value
        clearActiveExecution(id: id)
        return result
    }

    func cancelCurrent() async {
        guard let activeExecution else { return }
        activeExecution.task.cancel()
        _ = await activeExecution.task.value
        clearActiveExecution(id: activeExecution.id)
    }

    private func run(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        executionID: UUID,
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        switch batch.operation {
        case .download:
            return await download(items: items, executionID: executionID, progress: progress)
        case .stitch:
            return await stitch(batch: batch, items: items, executionID: executionID, progress: progress)
        case .delete:
            return await delete(
                items: items,
                executionID: executionID,
                progress: progress,
                committed: committed
            )
        }
    }

    private func download(
        items: [ClipTaskItem],
        executionID: UUID,
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult {
        do {
            try await requestPhotoAccess()
        } catch ClipExportError.photosAccessDenied {
            return .init(
                succeededIDs: [],
                failedIDs: [],
                issue: .photosAccessDenied
            )
        } catch is CancellationError {
            return .init(succeededIDs: [], failedIDs: [])
        } catch {
            return .init(succeededIDs: [], failedIDs: items.map(\.clipID))
        }

        var succeeded: [UUID] = []
        var failed: [UUID] = []
        let count = Double(items.count)

        for (index, item) in items.enumerated() {
            do {
                try Task.checkCancellation()
                guard let range = adapter.sourceRange(item.clipID) else {
                    failed.append(item.clipID)
                    continue
                }

                let destination = temporaryOutputURL(prefix: "download")
                defer { removeTemporaryOutputs(for: destination) }

                let outputURL = try await adapter.export([range], destination) { [weak self] fraction in
                    guard let self else { return }
                    let mapped = (Double(index) + 0.95 * Self.clamped(fraction)) / count
                    await self.report(mapped, executionID: executionID, progress: progress)
                }
                try Task.checkCancellation()
                try await adapter.saveToPhotos(outputURL)
                try Task.checkCancellation()
                succeeded.append(item.clipID)
                await report(Double(index + 1) / count, executionID: executionID, progress: progress)
            } catch ClipExportError.photosAccessDenied {
                return .init(
                    succeededIDs: succeeded,
                    failedIDs: [],
                    issue: .photosAccessDenied
                )
            } catch is CancellationError {
                return .init(succeededIDs: [], failedIDs: [])
            } catch {
                failed.append(item.clipID)
            }
        }

        return .init(succeededIDs: succeeded, failedIDs: failed)
    }

    private func stitch(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        executionID: UUID,
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult {
        do {
            try await requestPhotoAccess()
        } catch ClipExportError.photosAccessDenied {
            return .init(
                succeededIDs: [],
                failedIDs: [],
                issue: .photosAccessDenied
            )
        } catch is CancellationError {
            return .init(succeededIDs: [], failedIDs: [])
        } catch {
            return .init(succeededIDs: [], failedIDs: batch.clipIDs)
        }

        do {
            try Task.checkCancellation()
            let ranges = try items.map { item -> CMTimeRange in
                guard let range = adapter.sourceRange(item.clipID) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return range
            }.sorted { CMTimeCompare($0.start, $1.start) < 0 }
            let destination = temporaryOutputURL(prefix: "stitched")
            defer { removeTemporaryOutputs(for: destination) }

            let outputURL = try await adapter.export(ranges, destination) { [weak self] fraction in
                guard let self else { return }
                await self.report(0.95 * Self.clamped(fraction), executionID: executionID, progress: progress)
            }
            try Task.checkCancellation()
            try await adapter.saveToPhotos(outputURL)
            try Task.checkCancellation()
            await report(1, executionID: executionID, progress: progress)
            return .init(succeededIDs: batch.clipIDs, failedIDs: [])
        } catch ClipExportError.photosAccessDenied {
            return .init(
                succeededIDs: [],
                failedIDs: [],
                issue: .photosAccessDenied
            )
        } catch is CancellationError {
            return .init(succeededIDs: [], failedIDs: [])
        } catch {
            return .init(succeededIDs: [], failedIDs: batch.clipIDs)
        }
    }

    private func delete(
        items: [ClipTaskItem],
        executionID: UUID,
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        var succeeded: [UUID] = []
        var failed: [UUID] = []
        let count = Double(items.count)

        for (index, item) in items.enumerated() {
            do {
                try Task.checkCancellation()
                try await adapter.deleteClip(item.clipID)
                succeeded.append(item.clipID)
                await committed([item.clipID])
                try Task.checkCancellation()
            } catch is CancellationError {
                return .init(succeededIDs: [], failedIDs: [])
            } catch {
                failed.append(item.clipID)
            }
            await report(Double(index + 1) / count, executionID: executionID, progress: progress)
        }

        return .init(succeededIDs: succeeded, failedIDs: failed)
    }

    private func requestPhotoAccess() async throws {
        try await adapter.requestPhotoAccess()
        try Task.checkCancellation()
    }

    private func temporaryOutputURL(prefix: String) -> URL {
        outputDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString).mov")
    }

    private func clearActiveExecution(id: UUID) {
        guard activeExecution?.id == id else { return }
        activeExecution = nil
    }

    private func removeTemporaryOutputs(for requestedURL: URL) {
        let baseURL = requestedURL.deletingPathExtension()
        for pathExtension in ["mov", "mp4", "m4v"] {
            adapter.removeOutput(baseURL.appendingPathExtension(pathExtension))
        }
    }

    private func report(
        _ value: Double,
        executionID: UUID,
        progress: @escaping @Sendable (Double) async -> Void
    ) async {
        guard activeExecution?.id == executionID, !Task.isCancelled else { return }
        await progress(Self.clamped(value))
    }

    nonisolated private static func clamped(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}
