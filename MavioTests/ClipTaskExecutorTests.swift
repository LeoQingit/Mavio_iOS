import AVFoundation
import XCTest
@testable import Mavio

@MainActor
final class ClipTaskExecutorTests: XCTestCase {
    func testPhotosAccessDeniedIsReportedAsPermissionIssue() async {
        let clipID = UUID()
        let range = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 1, preferredTimescale: 600)
        )
        let adapter = ClipTaskExecutorAdapter(
            sourceRange: { _ in range },
            requestPhotoAccess: { throw ClipExportError.photosAccessDenied },
            export: { _, _, _ in throw CocoaError(.fileWriteUnknown) },
            saveToPhotos: { _ in },
            deleteClip: { _ in },
            removeOutput: { _ in }
        )
        let executor = ClipTaskExecutor(adapter: adapter)

        let result = await executor.execute(
            batch: .init(operation: .download, clipIDs: [clipID]),
            items: [
                ClipTaskItem(
                    clipID: clipID,
                    displayOrder: 1,
                    title: "Clip 1",
                    duration: 1,
                    thumbnailURL: nil
                )
            ],
            progress: { _ in }
        )

        XCTAssertEqual(result.issue, .photosAccessDenied)
        XCTAssertTrue(result.succeededIDs.isEmpty)
        XCTAssertTrue(result.failedIDs.isEmpty)
    }

    func testPhotosAccessRevokedDuringWriteIsReportedAsPermissionIssue() async {
        let clipID = UUID()
        let range = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 1, preferredTimescale: 600)
        )
        let adapter = ClipTaskExecutorAdapter(
            sourceRange: { _ in range },
            requestPhotoAccess: {},
            export: { _, destination, progress in
                await progress(1)
                return destination
            },
            saveToPhotos: { _ in throw ClipExportError.photosAccessDenied },
            deleteClip: { _ in },
            removeOutput: { _ in }
        )
        let executor = ClipTaskExecutor(adapter: adapter)

        let result = await executor.execute(
            batch: .init(operation: .download, clipIDs: [clipID]),
            items: [
                ClipTaskItem(
                    clipID: clipID,
                    displayOrder: 1,
                    title: "Clip 1",
                    duration: 1,
                    thumbnailURL: nil
                )
            ],
            progress: { _ in }
        )

        XCTAssertEqual(result.issue, .photosAccessDenied)
        XCTAssertTrue(result.failedIDs.isEmpty)
    }

    func testDownloadMapsExportToNinetyFiveAndPhotosWriteToOneHundred() async {
        let adapter = RecordingClipTaskAdapter(exportProgress: [0, 0.5, 1])
        let progress = ProgressRecorder()
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let result = await executor.execute(
            batch: .init(operation: .download, clipIDs: [adapter.firstID]),
            items: [adapter.item(id: adapter.firstID, displayOrder: 0)],
            progress: { await progress.append($0) }
        )

        let values = await progress.values
        XCTAssertEqual(values, [0, 0.475, 0.95, 1])
        XCTAssertEqual(result.succeededIDs, [adapter.firstID])
        XCTAssertTrue(result.failedIDs.isEmpty)
    }

    func testDownloadContinuesSeriallyAfterItemFailure() async {
        let adapter = RecordingClipTaskAdapter(failingExportIDs: [UUID()])
        let firstID = adapter.firstID
        let secondID = Array(adapter.failingExportIDs).first!
        let thirdID = adapter.thirdID
        adapter.addClip(id: secondID, start: 2)
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let result = await executor.execute(
            batch: .init(operation: .download, clipIDs: [firstID, secondID, thirdID]),
            items: [
                adapter.item(id: firstID, displayOrder: 0),
                adapter.item(id: secondID, displayOrder: 1),
                adapter.item(id: thirdID, displayOrder: 2)
            ],
            progress: { _ in }
        )

        XCTAssertEqual(adapter.exportedIDs, [firstID, secondID, thirdID])
        XCTAssertEqual(adapter.savedIDs, [firstID, thirdID])
        XCTAssertEqual(result.succeededIDs, [firstID, thirdID])
        XCTAssertEqual(result.failedIDs, [secondID])
    }

    func testDownloadPhotosFailureHoldsAtNinetyFiveAndContinues() async {
        let firstID = UUID()
        let secondID = UUID()
        let adapter = RecordingClipTaskAdapter(
            clipIDs: [firstID, secondID],
            failingPhotoIDs: [firstID],
            exportProgress: [0, 0.5, 1]
        )
        let progress = ProgressRecorder()
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let result = await executor.execute(
            batch: .init(operation: .download, clipIDs: [firstID, secondID]),
            items: [adapter.item(id: firstID, displayOrder: 0), adapter.item(id: secondID, displayOrder: 1)],
            progress: { await progress.append($0) }
        )

        let values = await progress.values
        XCTAssertEqual(values, [0, 0.2375, 0.475, 0.5, 0.7375, 0.975, 1])
        XCTAssertEqual(result.succeededIDs, [secondID])
        XCTAssertEqual(result.failedIDs, [firstID])
    }

    func testStitchSortsSourceRangesAndRemovesTemporaryOutputAfterSave() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let adapter = RecordingClipTaskAdapter(
            clipIDs: [firstID, secondID],
            exportProgress: [0, 0.5, 1],
            pausesPhotos: true
        )
        let progress = ProgressRecorder()
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let task = Task {
            await executor.execute(
                batch: .init(operation: .stitch, clipIDs: [firstID, secondID]),
                items: [adapter.item(id: secondID, displayOrder: 0), adapter.item(id: firstID, displayOrder: 1)],
                progress: { await progress.append($0) }
            )
        }

        try await waitUntil { adapter.isSavingToPhotos }
        let pendingValues = await progress.values
        XCTAssertEqual(pendingValues, [0, 0.475, 0.95])
        adapter.completePhotosWrite()
        let result = await task.value

        XCTAssertEqual(adapter.exportedRanges, [[adapter.range(for: firstID), adapter.range(for: secondID)]])
        let completedValues = await progress.values
        XCTAssertEqual(completedValues, [0, 0.475, 0.95, 1])
        XCTAssertEqual(result.succeededIDs, [firstID, secondID])
        XCTAssertTrue(result.failedIDs.isEmpty)
        XCTAssertEqual(adapter.removedURLs.count, 3)
    }

    func testStitchRemovesAllExporterOutputCandidatesAfterExportFailure() async {
        let firstID = UUID()
        let secondID = UUID()
        let adapter = RecordingClipTaskAdapter(clipIDs: [firstID, secondID], failsExport: true)
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let result = await executor.execute(
            batch: .init(operation: .stitch, clipIDs: [firstID, secondID]),
            items: [adapter.item(id: firstID, displayOrder: 0), adapter.item(id: secondID, displayOrder: 1)],
            progress: { _ in }
        )

        XCTAssertTrue(result.succeededIDs.isEmpty)
        XCTAssertEqual(result.failedIDs, [firstID, secondID])
        XCTAssertEqual(adapter.removedURLs.count, 3)
        XCTAssertEqual(Set(adapter.removedURLs.map(\.pathExtension)), Set(["mov", "mp4", "m4v"]))
        XCTAssertEqual(Set(adapter.removedURLs.map { $0.deletingPathExtension().lastPathComponent }).count, 1)
    }

    func testStitchCancellationRemovesTemporaryOutputWithoutSaving() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let adapter = RecordingClipTaskAdapter(
            clipIDs: [firstID, secondID],
            pausesExport: true
        )
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let task = Task {
            await executor.execute(
                batch: .init(operation: .stitch, clipIDs: [firstID, secondID]),
                items: [adapter.item(id: firstID, displayOrder: 0), adapter.item(id: secondID, displayOrder: 1)],
                progress: { _ in }
            )
        }

        try await waitUntil { adapter.isExportPaused }
        await executor.cancelCurrent()
        let result = await task.value

        XCTAssertTrue(result.succeededIDs.isEmpty)
        XCTAssertTrue(result.failedIDs.isEmpty)
        XCTAssertTrue(adapter.savedIDs.isEmpty)
        XCTAssertEqual(adapter.removedURLs.count, 3)
    }

    func testDeleteAdvancesProgressOnlyAfterEachTerminalResultAndContinues() async {
        let firstID = UUID()
        let secondID = UUID()
        let thirdID = UUID()
        let adapter = RecordingClipTaskAdapter(
            clipIDs: [firstID, secondID, thirdID],
            failingDeleteIDs: [secondID]
        )
        let progress = ProgressRecorder()
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let result = await executor.execute(
            batch: .init(operation: .delete, clipIDs: [firstID, secondID, thirdID]),
            items: [
                adapter.item(id: firstID, displayOrder: 0),
                adapter.item(id: secondID, displayOrder: 1),
                adapter.item(id: thirdID, displayOrder: 2)
            ],
            progress: { await progress.append($0) }
        )

        XCTAssertEqual(adapter.deletedIDs, [firstID, secondID, thirdID])
        let values = await progress.values
        XCTAssertEqual(values, [1.0 / 3.0, 2.0 / 3.0, 1])
        XCTAssertEqual(result.succeededIDs, [firstID, thirdID])
        XCTAssertEqual(result.failedIDs, [secondID])
    }

    func testCancellationStopsUnfinishedDownloadAndCleansTemporaryOutput() async throws {
        let adapter = RecordingClipTaskAdapter(pausesExport: true)
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())
        let progress = ProgressRecorder()

        let task = Task {
            await executor.execute(
                batch: .init(operation: .download, clipIDs: [adapter.firstID]),
                items: [adapter.item(id: adapter.firstID, displayOrder: 0)],
                progress: { await progress.append($0) }
            )
        }

        try await waitUntil { adapter.isExportPaused }
        await executor.cancelCurrent()
        let result = await task.value
        let progressCount = await progress.values.count
        try await Task.sleep(for: .milliseconds(20))

        XCTAssertTrue(result.succeededIDs.isEmpty)
        XCTAssertTrue(result.failedIDs.isEmpty)
        XCTAssertEqual(adapter.savedIDs, [])
        XCTAssertEqual(adapter.removedURLs.count, 3)
        let finalProgressCount = await progress.values.count
        XCTAssertEqual(finalProgressCount, progressCount)
    }

    func testConcurrentExecutionsSerializeAndCancellationTargetsRunningBatch() async throws {
        let firstID = UUID()
        let secondID = UUID()
        let adapter = RecordingClipTaskAdapter(
            clipIDs: [firstID, secondID],
            pausingExportIDs: [firstID]
        )
        let executor = ClipTaskExecutor(adapter: adapter.makeAdapter())

        let firstTask = Task {
            await executor.execute(
                batch: .init(operation: .download, clipIDs: [firstID]),
                items: [adapter.item(id: firstID, displayOrder: 0)],
                progress: { _ in }
            )
        }
        try await waitUntil { adapter.isExportPaused }

        let secondTask = Task {
            await executor.execute(
                batch: .init(operation: .download, clipIDs: [secondID]),
                items: [adapter.item(id: secondID, displayOrder: 1)],
                progress: { _ in }
            )
        }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(adapter.exportedIDs, [firstID])

        await executor.cancelCurrent()
        adapter.completeExport()
        let firstResult = await firstTask.value
        let secondResult = await secondTask.value

        XCTAssertTrue(firstResult.succeededIDs.isEmpty)
        XCTAssertTrue(firstResult.failedIDs.isEmpty)
        XCTAssertEqual(secondResult.succeededIDs, [secondID])
        XCTAssertTrue(secondResult.failedIDs.isEmpty)
    }

    func testExportProgressDeliveryDrainsThenRejectsLateCallbacks() async throws {
        let progress = ProgressRecorder()
        let delivery = ExportProgressDelivery { value in
            await progress.append(value)
        }

        delivery.append(0.25)
        await delivery.finish()
        delivery.append(0.75)
        try await Task.sleep(for: .milliseconds(20))

        let values = await progress.values
        XCTAssertEqual(values, [0.25])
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

private actor ProgressRecorder {
    private(set) var values: [Double] = []

    func append(_ value: Double) {
        values.append(value)
    }
}

@MainActor
private final class RecordingClipTaskAdapter {
    let firstID: UUID
    let thirdID: UUID
    let exportProgress: [Double]
    let failingExportIDs: Set<UUID>
    let failingPhotoIDs: Set<UUID>
    let failingDeleteIDs: Set<UUID>
    private let failsExport: Bool
    private let pausesExport: Bool
    private let pausingExportIDs: Set<UUID>
    private let pausesPhotos: Bool
    private var rangesByID: [UUID: CMTimeRange] = [:]
    private var outputIDs: [URL: UUID] = [:]
    private var exportContinuation: CheckedContinuation<Void, Error>?
    private var photosContinuation: CheckedContinuation<Void, Error>?

    private(set) var exportedIDs: [UUID] = []
    private(set) var exportedRanges: [[CMTimeRange]] = []
    private(set) var savedIDs: [UUID] = []
    private(set) var deletedIDs: [UUID] = []
    private(set) var removedURLs: [URL] = []
    private(set) var isExportPaused = false
    private(set) var isSavingToPhotos = false

    init(
        clipIDs: [UUID] = [],
        failingExportIDs: Set<UUID> = [],
        failingPhotoIDs: Set<UUID> = [],
        failingDeleteIDs: Set<UUID> = [],
        exportProgress: [Double] = [0, 0.5, 1],
        failsExport: Bool = false,
        pausesExport: Bool = false,
        pausingExportIDs: Set<UUID> = [],
        pausesPhotos: Bool = false
    ) {
        firstID = clipIDs.first ?? UUID()
        thirdID = clipIDs.dropFirst(2).first ?? UUID()
        self.exportProgress = exportProgress
        self.failingExportIDs = failingExportIDs
        self.failingPhotoIDs = failingPhotoIDs
        self.failingDeleteIDs = failingDeleteIDs
        self.failsExport = failsExport
        self.pausesExport = pausesExport
        self.pausingExportIDs = pausingExportIDs
        self.pausesPhotos = pausesPhotos

        if clipIDs.isEmpty {
            addClip(id: firstID, start: 0)
            addClip(id: thirdID, start: 4)
        } else {
            for (index, id) in clipIDs.enumerated() {
                addClip(id: id, start: Double(index * 2))
            }
        }
    }

    func addClip(id: UUID, start: Double) {
        rangesByID[id] = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            duration: CMTime(seconds: 1, preferredTimescale: 600)
        )
    }

    func item(id: UUID, displayOrder: Int) -> ClipTaskItem {
        .init(
            clipID: id,
            displayOrder: displayOrder,
            title: "Clip \(displayOrder)",
            duration: 1,
            thumbnailURL: nil
        )
    }

    func range(for id: UUID) -> CMTimeRange {
        rangesByID[id]!
    }

    func makeAdapter() -> ClipTaskExecutorAdapter {
        .init(
            sourceRange: { [weak self] id in
                self?.rangesByID[id]
            },
            requestPhotoAccess: {},
            export: { [weak self] ranges, destination, progress in
                guard let self else { throw CancellationError() }
                self.exportedRanges.append(ranges)
                if self.failsExport { throw CocoaError(.fileWriteUnknown) }
                let ids = self.rangesByID.compactMap { id, range in
                    ranges.contains(where: { CMTimeRangeEqual($0, range) }) ? id : nil
                }.sorted { self.range(for: $0).start < self.range(for: $1).start }
                if ranges.count == 1, let id = ids.first {
                    self.exportedIDs.append(id)
                    if self.failingExportIDs.contains(id) { throw CocoaError(.fileWriteUnknown) }
                    self.outputIDs[destination] = id
                }
                for value in self.exportProgress {
                    await progress(value)
                }
                if self.pausesExport || ids.contains(where: self.pausingExportIDs.contains) {
                    self.isExportPaused = true
                    try await self.waitForExportRelease()
                }
                return destination
            },
            saveToPhotos: { [weak self] url in
                guard let self else { throw CancellationError() }
                if let id = self.outputIDs[url], self.failingPhotoIDs.contains(id) {
                    throw CocoaError(.fileWriteUnknown)
                }
                self.isSavingToPhotos = true
                if self.pausesPhotos {
                    try await self.waitForPhotosCompletion()
                }
                self.isSavingToPhotos = false
                if let id = self.outputIDs[url] {
                    self.savedIDs.append(id)
                }
            },
            deleteClip: { [weak self] id in
                guard let self else { throw CancellationError() }
                self.deletedIDs.append(id)
                if self.failingDeleteIDs.contains(id) { throw CocoaError(.fileWriteUnknown) }
            },
            removeOutput: { [weak self] url in
                self?.removedURLs.append(url)
            }
        )
    }

    func completePhotosWrite() {
        let continuation = photosContinuation
        photosContinuation = nil
        continuation?.resume()
    }

    func completeExport() {
        isExportPaused = false
        let continuation = exportContinuation
        exportContinuation = nil
        continuation?.resume()
    }

    private func waitForExportRelease() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                exportContinuation = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExportPaused = false
                let continuation = self.exportContinuation
                self.exportContinuation = nil
                continuation?.resume(throwing: CancellationError())
            }
        }
    }

    private func waitForPhotosCompletion() async throws {
        try await withCheckedThrowingContinuation { continuation in
            photosContinuation = continuation
        }
    }
}
