import AVFoundation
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

enum ClipDeletionRequest: Equatable, Identifiable {
    case single(UUID)
    case bulk([UUID])

    var id: String {
        switch self {
        case .single(let id):
            "single-\(id.uuidString)"
        case .bulk(let ids):
            "bulk-\(ids.map(\.uuidString).joined(separator: "-"))"
        }
    }

    var clipIDs: [UUID] {
        switch self {
        case .single(let id): [id]
        case .bulk(let ids): ids
        }
    }

    var title: String {
        clipIDs.count == 1 ? "Delete this clip?" : "Delete selected clips?"
    }

    var message: String {
        clipIDs.count == 1
            ? "This clip will be permanently removed from this session."
            : "These clips will be permanently removed from this session."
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
    var onEvent: ClipTaskQueue.EventHandler? { get set }

    @discardableResult
    func enqueue(_ batch: ClipTaskBatch) -> Bool
    func retryFailed()
    func abandonFailed()

    func stopCurrent(batchID: UUID) async -> Bool
    func stopAll() async
}

extension ClipTaskQueue: ClipStopTaskQueue {}

extension ClipStopTaskQueue {
    @discardableResult
    func enqueue(_ batch: ClipTaskBatch) -> Bool { false }
    func retryFailed() {}
    func abandonFailed() {}
}

@MainActor
@Observable
final class ClipsFeatureModel {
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
    private(set) var pendingDeletionRequest: ClipDeletionRequest?
    private(set) var isDeletionConfirmationDismissing = false
    private(set) var stopRequest: ClipStopRequest?
    var isSpeedMenuVisible = false
    var overlayRequest: ClipsOverlayRequest?
    var alert: ClipsAlertKind?
    let feedbackPresenter: ClipsTaskFeedbackPresenter

    private let sessionID: UUID
    private let coordinator: AnalysisSessionCoordinator
    private let sourceURL: URL
    private let paths: AnalysisSessionPaths
    private let taskQueue: any ClipStopTaskQueue
    private let previousQueueEventHandler: ClipTaskQueue.EventHandler?
    private let onLeaveAfterStoppingAll: @MainActor () -> Void
    private var didStart = false
    private var selectionGeneration = 0
    private var selectionSnapshot: PlaybackSnapshot?
    private var deletionConfirmationTask: Task<Void, Never>?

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
        feedbackPresenter = ClipsTaskFeedbackPresenter()
        let resolvedQueue = queue ?? ClipTaskQueue(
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
        taskQueue = resolvedQueue
        previousQueueEventHandler = resolvedQueue.onEvent
        self.onLeaveAfterStoppingAll = onLeaveAfterStoppingAll
        resolvedQueue.onEvent = { [weak self, previousQueueEventHandler] event in
            previousQueueEventHandler?(event)
            guard let self else { return }
            self.feedbackPresenter.consume(event)
            self.consumeTaskQueueEvent(event)
        }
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

    var isDeletionConfirmationBlocking: Bool {
        pendingDeletionRequest != nil || isDeletionConfirmationDismissing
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
        guard !isMultiSelect, !isDeletionConfirmationBlocking else { return }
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
        guard !isMultiSelect, !isDeletionConfirmationBlocking else { return }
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
        guard isMultiSelect, !isDeletionConfirmationBlocking else { return }
        let snapshot = selectionSnapshot
        selectedClipIDs.removeAll()
        withAnimation(.easeInOut(duration: 0.2)) {
            isMultiSelect = false
        }
        restore(snapshot: snapshot)
    }

    func toggleSelection(_ clip: AnalysisSessionClip) {
        guard isMultiSelect, !isDeletionConfirmationBlocking else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            if selectedClipIDs.contains(clip.id) {
                selectedClipIDs.remove(clip.id)
            } else {
                selectedClipIDs.insert(clip.id)
            }
        }
    }

    func toggleAllSelections() {
        guard isMultiSelect, !isDeletionConfirmationBlocking else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            if areAllClipsSelected {
                selectedClipIDs.removeAll()
            } else {
                selectedClipIDs = Set(sourceOrderedClips.map(\.id))
            }
        }
    }

    func presentOriginal() {
        guard overlayRequest == nil,
              !isDeletionConfirmationBlocking else { return }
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
        guard overlayRequest == nil,
              !isDeletionConfirmationBlocking else { return }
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
        deletionConfirmationTask?.cancel()
        deletionConfirmationTask = nil
        pendingDeletionRequest = nil
        isDeletionConfirmationDismissing = false
        stopRequest = nil
        feedbackPresenter.clear()
        taskQueue.onEvent = previousQueueEventHandler
    }

    func downloadCurrentClip() {
        guard let clipID = currentClip?.id else { return }
        mainPlayer.pause(showControls: true)
        taskQueue.enqueue(.init(operation: .download, clipIDs: [clipID]))
    }

    func retrySingleDownload() {
        taskQueue.retryFailed()
    }

    func deleteCurrentClip() {
        guard overlayRequest == nil,
              !isDeletionConfirmationBlocking,
              let clip = currentClip else { return }
        presentDeletionConfirmation(.single(clip.id))
    }

    func cancelPendingDeletion() {
        dismissDeletionConfirmation(confirmedRequest: nil)
    }

    func confirmPendingDeletion() {
        guard let pendingDeletionRequest else { return }
        dismissDeletionConfirmation(confirmedRequest: pendingDeletionRequest)
    }

    func retrySingleDelete() {
        taskQueue.retryFailed()
    }

    func downloadSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard !ids.isEmpty else { return }
        taskQueue.enqueue(.init(operation: .download, clipIDs: ids))
    }

    func retryFailedBulkDownload() {
        taskQueue.retryFailed()
    }

    func retryAllBulkDownload() {
        taskQueue.retryFailed()
    }

    func stitchSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard ids.count >= 2 else { return }
        taskQueue.enqueue(.init(operation: .stitch, clipIDs: ids))
    }

    func retryStitch() {
        taskQueue.retryFailed()
    }

    func retryLastSave() {
        taskQueue.retryFailed()
    }

    func deleteSelectedClips() {
        let ids = selectedClips.map(\.id)
        guard overlayRequest == nil,
              !isDeletionConfirmationBlocking,
              !ids.isEmpty else { return }
        presentDeletionConfirmation(.bulk(ids))
    }

    func retryFailedBulkDelete() {
        taskQueue.retryFailed()
    }

    func retryAllBulkDelete() {
        taskQueue.retryFailed()
    }

    func retryFailedTask() {
        taskQueue.retryFailed()
    }

    func abandonFailedTask() {
        taskQueue.abandonFailed()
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
        if case let .itemsCommitted(batch, succeededIDs) = event,
           batch.operation == .delete {
            applyCommittedDeletion(ids: succeededIDs)
        }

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
        case .batchStarted, .itemChanged, .progress, .itemsCommitted, .idle:
            break
        }
    }

    private func clearStopRequestIfMatching(_ batch: ClipTaskBatch) {
        guard let stopRequest,
              batch.id == stopRequest.batchID || batch.originalBatchID == stopRequest.batchID
        else { return }
        self.stopRequest = nil
    }

    private func presentDeletionConfirmation(_ request: ClipDeletionRequest) {
        deletionConfirmationTask?.cancel()
        deletionConfirmationTask = nil
        isSpeedMenuVisible = false
        mainPlayer.pause(showControls: true)
        withAnimation(.easeInOut(duration: 0.2)) {
            pendingDeletionRequest = request
        }
    }

    private func dismissDeletionConfirmation(confirmedRequest: ClipDeletionRequest?) {
        guard pendingDeletionRequest != nil, !isDeletionConfirmationDismissing else { return }
        isDeletionConfirmationDismissing = true
        withAnimation(.easeInOut(duration: 0.2)) {
            pendingDeletionRequest = nil
        }
        deletionConfirmationTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(200))
            } catch {
                return
            }
            guard let self else { return }
            self.deletionConfirmationTask = nil
            self.isDeletionConfirmationDismissing = false
            guard let confirmedRequest else { return }
            self.performDeletion(confirmedRequest)
        }
    }

    private func performDeletion(_ request: ClipDeletionRequest) {
        let ids = request.clipIDs
        guard !ids.isEmpty else { return }
        taskQueue.enqueue(.init(operation: .delete, clipIDs: ids))
    }

    private func applyCommittedDeletion(ids: [UUID]) {
        let committedIDs = Set(ids)
        guard !committedIDs.isEmpty, let updated = session else { return }
        let oldClips = sourceOrderedClips
        let deletedCurrentID = selectedClipID.flatMap { committedIDs.contains($0) ? $0 : nil }

        withAnimation(.easeInOut(duration: 0.2)) {
            renderedClips.removeAll { committedIDs.contains($0.id) }
            selectedClipIDs.subtract(committedIDs)
        }
        guard let deletedCurrentID else { return }

        let replacement = Self.replacement(
            afterDeleting: deletedCurrentID,
            oldClips: oldClips,
            surviving: updated.clips
        )
        selectedClipID = replacement?.id
        selectionGeneration += 1
        let generation = selectionGeneration

        guard let replacement else {
            isMultiSelect = false
            mainPlayer.pause(showControls: true)
            Task { [weak self] in
                guard let self else { return }
                try? await self.persistSelection(in: updated)
            }
            return
        }

        Task { [weak self] in
            guard let self else { return }
            await self.mainPlayer.configure(
                range: replacement.sourceRange.cmTimeRange,
                position: replacement.sourceRange.cmTimeRange.start,
                rate: 1,
                autoplay: false
            )
            guard generation == self.selectionGeneration else { return }
            try? await self.persistSelection(in: updated)
        }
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
