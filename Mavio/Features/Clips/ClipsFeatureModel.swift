import AVFoundation
import Photos
import SwiftUI
import UIKit

enum ClipsOverlayRequest: Identifiable {
    case original
    case clip(AnalysisSessionClip)

    var id: String {
        switch self {
        case .original: "original"
        case .clip(let clip): clip.id.uuidString
        }
    }
}

enum ClipsAlertKind: Identifiable {
    case photosPermission
    case unableToPlay
    case unableToSaveSingle
    case unableToDeleteSingle
    case partialDownload(saved: Int, total: Int)
    case unableToSaveBulk
    case partialDelete(deleted: Int, total: Int)
    case unableToDeleteBulk

    var id: String {
        switch self {
        case .photosPermission: "photos-permission"
        case .unableToPlay: "unable-play"
        case .unableToSaveSingle: "unable-save-single"
        case .unableToDeleteSingle: "unable-delete-single"
        case .partialDownload: "partial-download"
        case .unableToSaveBulk: "unable-save-bulk"
        case .partialDelete: "partial-delete"
        case .unableToDeleteBulk: "unable-delete-bulk"
        }
    }
}

@MainActor
protocol ClipStopTaskQueue: AnyObject {
    var snapshot: ClipTaskQueueSnapshot { get }
    var hasWork: Bool { get }

    func stopCurrent(batchID: UUID) async -> Bool
    func stopAll() async
}

extension ClipTaskQueue: ClipStopTaskQueue {}

@MainActor
@Observable
final class ClipsFeatureModel {
    private enum SaveRetryKind {
        case single
        case stitch
    }

    struct PlaybackSnapshot {
        let clipID: UUID?
        let sourceStart: CMTime
        let position: CMTime
        let rate: Float
        let controlsVisible: Bool
    }

    let mainPlayer: ClipPlaybackController
    private(set) var renderedClips: [AnalysisSessionClip]
    private(set) var selectedClipID: UUID?
    private(set) var isMainSwitching = true
    private(set) var isMultiSelect = false
    private(set) var selectedClipIDs: Set<UUID> = []
    private(set) var isInteractionLocked = false
    private(set) var operationProgress = 0.0
    private(set) var operationLabel = ""
    private(set) var stopRequest: ClipStopRequest?
    var isSpeedMenuVisible = false
    var overlayRequest: ClipsOverlayRequest?
    var alert: ClipsAlertKind?

    private let sessionID: UUID
    private let coordinator: AnalysisSessionCoordinator
    private let sourceURL: URL
    private let paths: AnalysisSessionPaths
    private let taskQueue: any ClipStopTaskQueue
    private let onLeaveAfterStoppingAll: @MainActor () -> Void
    private let exportService = ClipExportService()
    private var didStart = false
    private var selectionGeneration = 0
    private var selectionSnapshot: PlaybackSnapshot?
    private var operationTask: Task<Void, Never>?
    private var retrySingleClipID: UUID?
    private var retryDeleteClipID: UUID?
    private var retryStitchIDs: [UUID] = []
    private var saveRetryKind = SaveRetryKind.single
    private var bulkDownloadOriginalIDs: [UUID] = []
    private var bulkDownloadSucceededIDs: Set<UUID> = []
    private var bulkDownloadFailedIDs: [UUID] = []
    private var bulkDeleteOriginalIDs: [UUID] = []
    private var bulkDeleteSucceededIDs: Set<UUID> = []
    private var bulkDeleteFailedIDs: [UUID] = []

    init(
        sessionID: UUID,
        coordinator: AnalysisSessionCoordinator,
        paths: AnalysisSessionPaths,
        queue: (any ClipStopTaskQueue)? = nil,
        onLeaveAfterStoppingAll: @escaping @MainActor () -> Void = {}
    ) {
        self.sessionID = sessionID
        self.coordinator = coordinator
        self.paths = paths
        sourceURL = paths.source
        let clips = coordinator.session(id: sessionID)?.clips ?? []
        renderedClips = Self.sourceOrdered(clips)
        selectedClipID = coordinator.session(id: sessionID)?.selectedClipID
        mainPlayer = ClipPlaybackController(sourceURL: paths.source)
        taskQueue = queue ?? ClipTaskQueue(
            executor: ClipTaskExecutor(
                sessionID: sessionID,
                sourceURL: paths.source,
                paths: paths,
                coordinator: coordinator
            ),
            resolveItems: { clipIDs in
                let clipsByID = Dictionary(
                    uniqueKeysWithValues: (coordinator.session(id: sessionID)?.clips ?? []).map {
                        ($0.id, $0)
                    }
                )
                return clipIDs.compactMap { clipID in
                    guard let clip = clipsByID[clipID] else { return nil }
                    return ClipTaskItem(
                        clipID: clip.id,
                        displayOrder: clip.displayOrder,
                        title: "Clip \(clip.displayOrder)",
                        duration: CMTimeGetSeconds(clip.sourceRange.cmTimeRange.duration),
                        thumbnailURL: paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
                    )
                }
            }
        )
        self.onLeaveAfterStoppingAll = onLeaveAfterStoppingAll
    }

    var session: AnalysisSession? {
        coordinator.session(id: sessionID)
    }

    var originalVideoURL: URL { sourceURL }

    var currentClip: AnalysisSessionClip? {
        guard let selectedClipID else { return session?.clips.first }
        return session?.clips.first { $0.id == selectedClipID }
    }

    var sourceOrderedClips: [AnalysisSessionClip] {
        Self.sourceOrdered(renderedClips)
    }

    var selectedClips: [AnalysisSessionClip] {
        sourceOrderedClips.filter { selectedClipIDs.contains($0.id) }
    }

    var areAllClipsSelected: Bool {
        !sourceOrderedClips.isEmpty && selectedClipIDs.count == sourceOrderedClips.count
    }

    var isExporting: Bool {
        isInteractionLocked && !operationLabel.isEmpty
    }

    func start() async {
        guard !didStart, let session else { return }
        didStart = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let clip = restoredClip(in: session) else {
            isMainSwitching = false
            return
        }
        selectedClipID = clip.id
        let saved = session.selectedPlaybackPosition?.cmTime ?? clip.sourceRange.cmTimeRange.start
        await mainPlayer.configure(
            range: clip.sourceRange.cmTimeRange,
            position: saved,
            rate: 1,
            autoplay: false
        )
        isMainSwitching = false
    }

    func selectClip(_ clip: AnalysisSessionClip) {
        guard !isInteractionLocked, !isMultiSelect else { return }
        isSpeedMenuVisible = false
        let isReselection = clip.id == selectedClipID
        let rate = isReselection ? mainPlayer.playbackRate : 1
        selectedClipID = clip.id
        isMainSwitching = true
        selectionGeneration += 1
        let generation = selectionGeneration
        Task { [weak self] in
            guard let self else { return }
            await self.mainPlayer.configure(
                range: clip.sourceRange.cmTimeRange,
                position: clip.sourceRange.cmTimeRange.start,
                rate: rate,
                autoplay: true
            )
            guard generation == self.selectionGeneration else { return }
            self.isMainSwitching = false
        }
    }

    func setPlaybackRate(_ rate: Float) {
        mainPlayer.setRate(rate)
        withAnimation(.easeInOut(duration: 0.2)) {
            isSpeedMenuVisible = false
        }
    }

    func enterMultiSelect() {
        guard !isInteractionLocked, !isMultiSelect else { return }
        let sourceStart = currentClip?.sourceRange.cmTimeRange.start ?? .zero
        selectionSnapshot = PlaybackSnapshot(
            clipID: selectedClipID,
            sourceStart: sourceStart,
            position: mainPlayer.currentTime,
            rate: mainPlayer.playbackRate,
            controlsVisible: mainPlayer.controlsVisible
        )
        mainPlayer.pause()
        isSpeedMenuVisible = false
        selectedClipIDs.removeAll()
        withAnimation(.easeInOut(duration: 0.2)) {
            isMultiSelect = true
        }
    }

    func cancelMultiSelect() {
        guard !isInteractionLocked, isMultiSelect else { return }
        let snapshot = selectionSnapshot
        selectedClipIDs.removeAll()
        withAnimation(.easeInOut(duration: 0.2)) {
            isMultiSelect = false
        }
        restore(snapshot: snapshot)
    }

    func toggleSelection(_ clip: AnalysisSessionClip) {
        guard isMultiSelect, !isInteractionLocked else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            if selectedClipIDs.contains(clip.id) {
                selectedClipIDs.remove(clip.id)
            } else {
                selectedClipIDs.insert(clip.id)
            }
        }
    }

    func toggleAllSelections() {
        guard isMultiSelect, !isInteractionLocked else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            if areAllClipsSelected {
                selectedClipIDs.removeAll()
            } else {
                selectedClipIDs = Set(sourceOrderedClips.map(\.id))
            }
        }
    }

    func presentOriginal() {
        guard !isInteractionLocked, overlayRequest == nil else { return }
        mainPlayer.pause()
        guard FileManager.default.fileExists(atPath: originalVideoURL.path) else {
            alert = .unableToPlay
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            overlayRequest = .original
        }
    }

    func presentClip(_ clip: AnalysisSessionClip) {
        guard !isInteractionLocked, overlayRequest == nil else { return }
        guard FileManager.default.fileExists(atPath: originalVideoURL.path) else {
            alert = .unableToPlay
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            overlayRequest = .clip(clip)
        }
    }

    func dismissOverlay() {
        withAnimation(.easeInOut(duration: 0.2)) {
            overlayRequest = nil
        }
    }

    func persistAndPause() async {
        mainPlayer.pause()
        guard var session else { return }
        session.selectedClipID = selectedClipID
        session.selectedPlaybackPosition = selectedClipID == nil
            ? nil
            : PersistedMediaTime(mainPlayer.currentTime)
        try? await coordinator.saveSession(session)
    }

    func stop() {
        mainPlayer.invalidate()
        operationTask?.cancel()
        stopRequest = nil
    }

    func downloadCurrentClip() {
        guard let clip = currentClip else { return }
        saveRetryKind = .single
        retrySingleClipID = clip.id
        mainPlayer.pause(showControls: true)
        runSingleDownload(clipID: clip.id)
    }

    func retrySingleDownload() {
        guard let retrySingleClipID else { return }
        runSingleDownload(clipID: retrySingleClipID)
    }

    func deleteCurrentClip() {
        guard let clip = currentClip else { return }
        retryDeleteClipID = clip.id
        runSingleDelete(clipID: clip.id)
    }

    func retrySingleDelete() {
        guard let retryDeleteClipID else { return }
        runSingleDelete(clipID: retryDeleteClipID)
    }

    func downloadSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard !ids.isEmpty else { return }
        bulkDownloadOriginalIDs = ids
        bulkDownloadSucceededIDs = []
        bulkDownloadFailedIDs = ids
        runBulkDownload(ids: ids)
    }

    func retryFailedBulkDownload() {
        runBulkDownload(ids: bulkDownloadFailedIDs)
    }

    func retryAllBulkDownload() {
        bulkDownloadSucceededIDs = []
        runBulkDownload(ids: bulkDownloadOriginalIDs)
    }

    func stitchSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard ids.count >= 2 else { return }
        saveRetryKind = .stitch
        retryStitchIDs = ids
        runStitch(ids: ids)
    }

    func retryStitch() {
        runStitch(ids: retryStitchIDs)
    }

    func retryLastSave() {
        switch saveRetryKind {
        case .single: retrySingleDownload()
        case .stitch: retryStitch()
        }
    }

    func deleteSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard !ids.isEmpty else { return }
        bulkDeleteOriginalIDs = ids
        bulkDeleteSucceededIDs = []
        bulkDeleteFailedIDs = ids
        runBulkDelete(ids: ids)
    }

    func retryFailedBulkDelete() {
        runBulkDelete(ids: bulkDeleteFailedIDs)
    }

    func retryAllBulkDelete() {
        bulkDeleteSucceededIDs = []
        runBulkDelete(ids: bulkDeleteOriginalIDs)
    }

    func cancelOperation() {
        operationTask?.cancel()
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func handlePlaybackFailure() {
        dismissOverlay()
        alert = .unableToPlay
    }

    func thumbnailURL(for clip: AnalysisSessionClip) -> URL {
        paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
    }

    func requestStopCurrent() {
        guard let activeBatch = taskQueue.snapshot.active else { return }
        stopRequest = .init(
            batchID: activeBatch.id,
            operation: activeBatch.operation,
            scope: .currentBatch
        )
    }

    func attemptLeave() {
        guard taskQueue.hasWork else {
            stopRequest = nil
            onLeaveAfterStoppingAll()
            return
        }
        guard let batch = taskQueue.snapshot.active
            ?? taskQueue.snapshot.failed
            ?? taskQueue.snapshot.pending.first
        else {
            return
        }
        stopRequest = .init(
            batchID: batch.id,
            operation: batch.operation,
            scope: .allAndLeave
        )
    }

    func continueCurrentTask(requestID: UUID) {
        guard stopRequest?.id == requestID else { return }
        stopRequest = nil
    }

    func confirmStopRequest(requestID: UUID) async {
        guard let stopRequest, stopRequest.id == requestID else { return }
        self.stopRequest = nil
        guard isCurrent(stopRequest) else { return }

        switch stopRequest.scope {
        case .currentBatch:
            _ = await taskQueue.stopCurrent(batchID: stopRequest.batchID)
        case .allAndLeave:
            await taskQueue.stopAll()
            onLeaveAfterStoppingAll()
        }
    }

    private func isCurrent(_ request: ClipStopRequest) -> Bool {
        let snapshot = taskQueue.snapshot
        switch request.scope {
        case .currentBatch:
            return snapshot.active?.id == request.batchID
        case .allAndLeave:
            return snapshot.active?.id == request.batchID
                || snapshot.failed?.id == request.batchID
                || snapshot.pending.contains { $0.id == request.batchID }
        }
    }

    func consumeTaskQueueEvent(_ event: ClipTaskQueueEvent) {
        guard let stopRequest else { return }

        switch event {
        case let .batchSucceeded(batch):
            clearStopRequestIfMatching(batch)
        case let .batchFailed(batch, _):
            clearStopRequestIfMatching(batch)
        case let .batchStopped(batchID):
            if batchID == stopRequest.batchID {
                self.stopRequest = nil
            }
        case .idle where !taskQueue.hasWork:
            self.stopRequest = nil
        case .batchStarted, .itemChanged, .progress, .idle:
            break
        }
    }

    private func clearStopRequestIfMatching(_ batch: ClipTaskBatch) {
        guard let stopRequest,
              batch.id == stopRequest.batchID || batch.originalBatchID == stopRequest.batchID
        else { return }
        self.stopRequest = nil
    }

    private func runSingleDownload(clipID: UUID) {
        guard !isInteractionLocked else { return }
        isInteractionLocked = true
        operationTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.exportService.requestPhotoAccess()
                try Task.checkCancellation()
                self.beginExport(label: "Saving clip")
                guard let clip = self.session?.clips.first(where: { $0.id == clipID }) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let url = try await self.exportedURL(for: clip) { progress in
                    Task { @MainActor in self.operationProgress = progress }
                }
                try Task.checkCancellation()
                try await self.exportService.saveToPhotos(videoURL: url)
                try Task.checkCancellation()
                self.finishOperation()
            } catch is CancellationError {
                self.finishOperation()
            } catch ClipExportError.photosAccessDenied {
                self.finishOperation()
                self.alert = .photosPermission
            } catch {
                self.finishOperation()
                self.alert = .unableToSaveSingle
            }
        }
    }

    private func runSingleDelete(clipID: UUID) {
        guard !isInteractionLocked else { return }
        mainPlayer.pause(showControls: true)
        isInteractionLocked = true
        let oldClips = sourceOrderedClips
        let oldPosition = mainPlayer.currentTime
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.coordinator.deleteClip(
                    sessionID: self.sessionID,
                    clipID: clipID
                )
                self.removeRenderedClip(id: clipID)
                let replacement = Self.replacement(
                    afterDeleting: clipID,
                    oldClips: oldClips,
                    surviving: updated.clips
                )
                self.selectedClipID = replacement?.id
                if let replacement {
                    await self.mainPlayer.configure(
                        range: replacement.sourceRange.cmTimeRange,
                        position: replacement.sourceRange.cmTimeRange.start,
                        rate: 1,
                        autoplay: false
                    )
                } else {
                    self.mainPlayer.pause(showControls: true)
                }
                try? await self.persistSelection(in: updated)
                self.isInteractionLocked = false
            } catch {
                self.isInteractionLocked = false
                await self.mainPlayer.seekPaused(to: oldPosition)
                self.alert = .unableToDeleteSingle
            }
        }
    }

    private func runBulkDownload(ids: [UUID]) {
        guard !ids.isEmpty, !isInteractionLocked else { return }
        isInteractionLocked = true
        operationTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.exportService.requestPhotoAccess()
                try Task.checkCancellation()
                self.beginExport(label: "Saving clips")
                var failed: [UUID] = []
                for (index, id) in ids.enumerated() {
                    try Task.checkCancellation()
                    do {
                        guard let clip = self.session?.clips.first(where: { $0.id == id }) else {
                            throw CocoaError(.fileNoSuchFile)
                        }
                        let url = try await self.exportedURL(for: clip, progress: { _ in })
                        try Task.checkCancellation()
                        try await self.exportService.saveToPhotos(videoURL: url)
                        self.bulkDownloadSucceededIDs.insert(id)
                        try Task.checkCancellation()
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        failed.append(id)
                    }
                    self.operationProgress = Double(index + 1) / Double(ids.count)
                }
                self.bulkDownloadFailedIDs = failed
                self.finishOperation()
                self.presentBulkDownloadResult()
            } catch is CancellationError {
                self.finishOperation()
            } catch ClipExportError.photosAccessDenied {
                self.finishOperation()
                self.alert = .photosPermission
            } catch {
                self.finishOperation()
                self.alert = .unableToSaveBulk
            }
        }
    }

    private func runStitch(ids: [UUID]) {
        guard ids.count >= 2, !isInteractionLocked else { return }
        isInteractionLocked = true
        operationTask = Task { [weak self] in
            guard let self else { return }
            var outputURL: URL?
            do {
                try await self.exportService.requestPhotoAccess()
                try Task.checkCancellation()
                self.beginExport(label: "Creating video")
                let clipsByID = Dictionary(uniqueKeysWithValues: (self.session?.clips ?? []).map { ($0.id, $0) })
                let ranges = ids.compactMap { clipsByID[$0]?.sourceRange.cmTimeRange }
                guard ranges.count == ids.count else { throw CocoaError(.fileNoSuchFile) }
                let destination = self.paths.exports
                    .appendingPathComponent("stitched-\(UUID().uuidString).mov")
                outputURL = try await self.exportService.export(
                    sourceURL: self.sourceURL,
                    ranges: ranges,
                    destinationURL: destination
                ) { progress in
                    Task { @MainActor in self.operationProgress = progress }
                }
                try Task.checkCancellation()
                try await self.exportService.saveToPhotos(videoURL: outputURL!)
                try Task.checkCancellation()
                outputURL.map { try? FileManager.default.removeItem(at: $0) }
                self.finishOperation()
            } catch is CancellationError {
                outputURL.map { try? FileManager.default.removeItem(at: $0) }
                self.finishOperation()
            } catch ClipExportError.photosAccessDenied {
                outputURL.map { try? FileManager.default.removeItem(at: $0) }
                self.finishOperation()
                self.alert = .photosPermission
            } catch {
                outputURL.map { try? FileManager.default.removeItem(at: $0) }
                self.finishOperation()
                self.alert = .unableToSaveSingle
            }
        }
    }

    private func runBulkDelete(ids: [UUID]) {
        guard !ids.isEmpty, !isInteractionLocked else { return }
        isInteractionLocked = true
        operationTask = Task { [weak self] in
            guard let self else { return }
            var failed: [UUID] = []
            for id in ids {
                do {
                    _ = try await self.coordinator.deleteClip(sessionID: self.sessionID, clipID: id)
                    self.bulkDeleteSucceededIDs.insert(id)
                    self.selectedClipIDs.remove(id)
                    self.removeRenderedClip(id: id)
                    try? await Task.sleep(for: .milliseconds(200))
                } catch {
                    failed.append(id)
                }
            }
            self.bulkDeleteFailedIDs = failed
            self.isInteractionLocked = false
            if self.session?.clips.isEmpty == true {
                self.isMultiSelect = false
                self.selectedClipID = nil
                self.mainPlayer.pause(showControls: true)
            }
            self.presentBulkDeleteResult()
        }
    }

    private func exportedURL(
        for clip: AnalysisSessionClip,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        if let cached = clip.cachedExportFileName {
            let url = paths.exports.appendingPathComponent(cached)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        let destination = paths.exports.appendingPathComponent("clip-\(clip.id.uuidString).mov")
        try? FileManager.default.removeItem(at: destination)
        let url = try await exportService.export(
            sourceURL: sourceURL,
            ranges: [clip.sourceRange.cmTimeRange],
            destinationURL: destination,
            progress: progress
        )
        guard var updated = session,
              let index = updated.clips.firstIndex(where: { $0.id == clip.id }) else {
            return url
        }
        updated.clips[index].cachedExportFileName = url.lastPathComponent
        try await coordinator.saveSession(updated)
        return url
    }

    private func beginExport(label: String) {
        operationLabel = label
        operationProgress = 0
        isInteractionLocked = true
    }

    private func finishOperation() {
        operationTask = nil
        operationLabel = ""
        operationProgress = 0
        isInteractionLocked = false
    }

    private func presentBulkDownloadResult() {
        let total = bulkDownloadOriginalIDs.count
        let saved = bulkDownloadSucceededIDs.count
        if saved == total { return }
        alert = saved > 0
            ? .partialDownload(saved: saved, total: total)
            : .unableToSaveBulk
    }

    private func presentBulkDeleteResult() {
        let total = bulkDeleteOriginalIDs.count
        let deleted = bulkDeleteSucceededIDs.count
        if deleted == total { return }
        alert = deleted > 0
            ? .partialDelete(deleted: deleted, total: total)
            : .unableToDeleteBulk
    }

    private func restore(snapshot: PlaybackSnapshot?) {
        guard let snapshot, let session else { return }
        let clips = Self.sourceOrdered(session.clips)
        let clip = clips.first { $0.id == snapshot.clipID }
            ?? clips.first { CMTimeCompare($0.sourceRange.cmTimeRange.start, snapshot.sourceStart) > 0 }
            ?? clips.last
        selectedClipID = clip?.id
        guard let clip else { return }
        let position = snapshot.clipID == clip.id
            ? snapshot.position
            : clip.sourceRange.cmTimeRange.start
        let rate = snapshot.clipID == clip.id ? snapshot.rate : 1
        Task { [weak self] in
            guard let self else { return }
            await self.mainPlayer.configure(
                range: clip.sourceRange.cmTimeRange,
                position: position,
                rate: rate,
                autoplay: false
            )
            self.mainPlayer.controlsVisible = snapshot.clipID == clip.id
                ? snapshot.controlsVisible
                : true
        }
    }

    private func persistSelection(in input: AnalysisSession) async throws {
        var updated = input
        updated.selectedClipID = selectedClipID
        updated.selectedPlaybackPosition = currentClip.map {
            PersistedMediaTime($0.sourceRange.cmTimeRange.start)
        }
        try await coordinator.saveSession(updated)
    }

    private func removeRenderedClip(id: UUID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            renderedClips.removeAll { $0.id == id }
        }
    }

    private func restoredClip(in session: AnalysisSession) -> AnalysisSessionClip? {
        session.clips.first { $0.id == session.selectedClipID }
            ?? Self.sourceOrdered(session.clips).first
    }

    private static func sourceOrdered(_ clips: [AnalysisSessionClip]) -> [AnalysisSessionClip] {
        clips.sorted {
            CMTimeCompare($0.sourceRange.cmTimeRange.start, $1.sourceRange.cmTimeRange.start) < 0
        }
    }

    private static func replacement(
        afterDeleting id: UUID,
        oldClips: [AnalysisSessionClip],
        surviving: [AnalysisSessionClip]
    ) -> AnalysisSessionClip? {
        guard let index = oldClips.firstIndex(where: { $0.id == id }) else {
            return sourceOrdered(surviving).first
        }
        let survivingIDs = Set(surviving.map(\.id))
        return oldClips.dropFirst(index + 1).first { survivingIDs.contains($0.id) }
            ?? oldClips[..<index].last { survivingIDs.contains($0.id) }
    }
}
