import CoreGraphics
import Foundation
import Observation

enum AlbumPickerNavigationResult: Equatable {
    case stay
    case home
}

struct AlbumGridMetrics: Equatable, Sendable {
    let cellPointSide: CGFloat
    let viewportHeight: CGFloat
    let columnCount: Int
    let displayScale: CGFloat

    var targetPixelSize: CGSize? {
        AlbumThumbnailTarget.pixelSize(
            cellPointSide: cellPointSide,
            displayScale: displayScale
        )
    }

    var itemsPerViewport: Int? {
        guard
            cellPointSide.isFinite,
            viewportHeight.isFinite,
            cellPointSide > 0,
            viewportHeight > 0,
            columnCount > 0
        else {
            return nil
        }
        let rows = ceil(viewportHeight / cellPointSide)
        guard
            rows.isFinite,
            rows > 0,
            let rowCount = Int(exactly: rows)
        else {
            return nil
        }
        let (itemCount, overflow) = rowCount.multipliedReportingOverflow(
            by: columnCount
        )
        return overflow ? nil : itemCount
    }
}

private actor AlbumRefreshCommitGate {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Bool, Never>
    }

    private var isHeld = false
    private var waiters: [Waiter] = []

    func acquire() async -> Bool {
        guard !Task.isCancelled else { return false }
        guard isHeld else {
            isHeld = true
            return true
        }

        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: false)
                    return
                }
                waiters.append(Waiter(id: id, continuation: continuation))
            }
        } onCancel: {
            Task { await self.cancelWaiter(id: id) }
        }
    }

    func acquireForTeardown() async {
        guard isHeld else {
            isHeld = true
            return
        }

        _ = await withCheckedContinuation { continuation in
            waiters.append(Waiter(id: UUID(), continuation: continuation))
        }
    }

    func release() {
        guard !waiters.isEmpty else {
            isHeld = false
            return
        }
        waiters.removeFirst().continuation.resume(returning: true)
    }

    private func cancelWaiter(id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(returning: false)
    }
}

@MainActor
@Observable
final class AlbumPickerModel {
    private struct PendingViewportUpdate {
        let lifecycleEpoch: Int
        let viewport: AlbumThumbnailViewport?
    }

    private struct TeardownWork {
        let lifecycleEpoch: Int
        let observationTask: Task<Void, Never>?
        let viewportTask: Task<Void, Never>?
        let viewportTaskToken: UUID?
    }

    private(set) var videos: [PhotoLibraryVideo] = []
    private(set) var selectedID: String?
    private(set) var targetPixelSize: CGSize?
    private(set) var showsPermissionAlert = false
    private(set) var isSubmitting = false
    private(set) var openedSettings = false
    let service: any PhotoLibraryVideoServing
    let thumbnailLoader: any AlbumThumbnailLoading

    @ObservationIgnored private var authorizationWasRequested = false
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var gridMetrics: AlbumGridMetrics?
    @ObservationIgnored private var activeCells: [UUID: String] = [:]
    @ObservationIgnored private var orderedIdentifiers: [String] = []
    @ObservationIgnored private var indexByID: [String: Int] = [:]
    @ObservationIgnored private var pendingViewportUpdate: PendingViewportUpdate?
    @ObservationIgnored private var viewportTask: Task<Void, Never>?
    @ObservationIgnored private var viewportTaskToken: UUID?
    @ObservationIgnored private var lifecycleEpoch = 0
    @ObservationIgnored private var lifecycleIsActive = true
    @ObservationIgnored private var isTearingDown = false
    @ObservationIgnored private var teardownIsFinishing = false
    @ObservationIgnored private var teardownWork: TeardownWork?
    @ObservationIgnored private var teardownWaiters: [UUID: CheckedContinuation<Bool, Never>] = [:]
    @ObservationIgnored private let refreshCommitGate = AlbumRefreshCommitGate()

    init(
        service: any PhotoLibraryVideoServing,
        thumbnailLoader: any AlbumThumbnailLoading = AlbumThumbnailLoader()
    ) {
        self.service = service
        self.thumbnailLoader = thumbnailLoader
    }

    deinit {
        changeTask?.cancel()
        viewportTask?.cancel()
    }

    var selectedVideo: PhotoLibraryVideo? {
        videos.first { $0.id == selectedID }
    }

    func select(_ video: PhotoLibraryVideo) {
        selectedID = selectedID == video.id ? nil : video.id
    }

    func updateGridMetrics(_ metrics: AlbumGridMetrics) {
        guard lifecycleIsActive, !isTearingDown else { return }
        gridMetrics = metrics
        targetPixelSize = metrics.targetPixelSize
        scheduleViewportUpdate()
    }

    func cellDidAppear(token: UUID, identifier: String) {
        guard lifecycleIsActive, !isTearingDown else { return }
        guard activeCells[token] != identifier else { return }
        activeCells[token] = identifier
        scheduleViewportUpdate()
    }

    func cellDidDisappear(token: UUID) {
        guard lifecycleIsActive, !isTearingDown else { return }
        guard activeCells.removeValue(forKey: token) != nil else { return }
        scheduleViewportUpdate()
    }

    func handleMemoryWarning() async {
        guard lifecycleIsActive, !isTearingDown else { return }
        let epoch = lifecycleEpoch
        await thumbnailLoader.handleMemoryWarning()
        guard
            !Task.isCancelled,
            isCurrentLifecycle(epoch)
        else {
            return
        }
        let replayTask = scheduleViewportUpdate()
        await replayTask?.value
    }

    func beginAlbumTeardown() -> Int? {
        guard !isTearingDown else { return nil }
        isTearingDown = true
        lifecycleIsActive = false
        lifecycleEpoch &+= 1
        refreshGeneration &+= 1
        let observationTask = cancelObservation()
        activeCells.removeAll()
        gridMetrics = nil
        targetPixelSize = nil
        pendingViewportUpdate = nil
        let endingViewportToken = viewportTaskToken
        let pendingViewportTask = viewportTask
        pendingViewportTask?.cancel()
        teardownWork = TeardownWork(
            lifecycleEpoch: lifecycleEpoch,
            observationTask: observationTask,
            viewportTask: pendingViewportTask,
            viewportTaskToken: endingViewportToken
        )
        return lifecycleEpoch
    }

    func finishAlbumTeardown(_ lifecycleEpoch: Int?) async {
        guard
            let lifecycleEpoch,
            let work = teardownWork,
            work.lifecycleEpoch == lifecycleEpoch,
            !teardownIsFinishing
        else {
            return
        }
        teardownIsFinishing = true

        await work.viewportTask?.value
        if viewportTaskToken == work.viewportTaskToken {
            viewportTask = nil
            viewportTaskToken = nil
        }
        await work.observationTask?.value

        await refreshCommitGate.acquireForTeardown()
        videos.removeAll()
        orderedIdentifiers.removeAll()
        indexByID.removeAll()
        selectedID = nil
        await thumbnailLoader.reset()
        await refreshCommitGate.release()
        teardownWork = nil
        teardownIsFinishing = false
        isTearingDown = false
        let waiters = Array(teardownWaiters.values)
        teardownWaiters.removeAll()
        waiters.forEach { $0.resume(returning: true) }
    }

    func endAlbum() async {
        guard let lifecycleEpoch = beginAlbumTeardown() else {
            _ = await waitForAlbumTeardown()
            return
        }
        await finishAlbumTeardown(lifecycleEpoch)
    }

    func load() async {
        await load(retryingAfterTeardown: false)
    }

    func loadForAlbumPresentation() async {
        await load(retryingAfterTeardown: true)
    }

    private func load(retryingAfterTeardown: Bool) async {
        while !Task.isCancelled {
            guard await waitForAlbumTeardown() else { return }
            guard let epoch = beginAlbumLifecycleIfNeeded() else { continue }
            if await loadForLifecycle(epoch: epoch) {
                return
            }
            guard retryingAfterTeardown else { return }
        }
    }

    private func loadForLifecycle(epoch: Int) async -> Bool {
        let service = service
        let initialAuthorization = await service.authorization()
        guard !Task.isCancelled else { return true }
        guard isCurrentLifecycle(epoch) else { return false }

        let authorization: PhotoLibraryAuthorization
        if initialAuthorization == .notDetermined {
            guard !authorizationWasRequested else { return true }
            authorizationWasRequested = true
            let requestedAuthorization = await service.requestAuthorization()
            guard !Task.isCancelled else { return true }
            guard isCurrentLifecycle(epoch) else { return false }
            authorization = requestedAuthorization
        } else {
            authorization = initialAuthorization
        }

        switch authorization {
        case .authorized, .limited:
            await refreshForLifecycle(epoch: epoch)
            guard !Task.isCancelled else { return true }
            return isCurrentLifecycle(epoch)
        case .denied:
            showsPermissionAlert = !openedSettings
            return true
        case .notDetermined:
            return true
        }
    }

    func cancelPermissionAlert() -> AlbumPickerNavigationResult {
        showsPermissionAlert = false
        return .home
    }

    func openSettings() {
        showsPermissionAlert = false
        openedSettings = true
    }

    func handleSettingsReturn() async -> AlbumPickerNavigationResult {
        guard
            openedSettings,
            lifecycleIsActive,
            !isTearingDown
        else {
            return .stay
        }
        let epoch = lifecycleEpoch

        let service = service
        let authorization = await service.authorization()
        guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return .stay }

        switch authorization {
        case .authorized, .limited:
            guard let generation = beginRefresh(epoch: epoch) else { return .stay }
            guard let fetchedVideos = await Self.fetchVideos(from: service) else {
                guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return .stay }
                openedSettings = false
                return .stay
            }
            guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return .stay }
            openedSettings = false
            await applyRefresh(
                fetchedVideos,
                generation: generation,
                lifecycleEpoch: epoch
            )
            guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return .stay }
            startObservationIfNeeded(epoch: epoch)
            return .stay
        case .notDetermined, .denied:
            guard !Task.isCancelled else { return .stay }
            openedSettings = false
            showsPermissionAlert = false
            videos.removeAll()
            orderedIdentifiers.removeAll()
            indexByID.removeAll()
            selectedID = nil
            await endAlbum()
            return .home
        }
    }

    func submit(
        _ action: @escaping @MainActor (PhotoLibraryVideo, Data?) async throws -> UUID
    ) async -> UUID? {
        guard !isSubmitting, let video = selectedVideo else { return nil }
        isSubmitting = true
        defer { isSubmitting = false }
        let thumbnail: Data?
        if let targetPixelSize {
            thumbnail = await thumbnailLoader.bestAvailableData(
                for: video.id,
                targetPixelSize: targetPixelSize
            )
        } else {
            thumbnail = nil
        }
        return try? await action(video, thumbnail)
    }

    private func refreshForLifecycle(epoch: Int) async {
        guard let generation = beginRefresh(epoch: epoch) else { return }
        let service = service
        guard let fetchedVideos = await Self.fetchVideos(from: service) else { return }
        guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return }
        await applyRefresh(
            fetchedVideos,
            generation: generation,
            lifecycleEpoch: epoch
        )
        guard !Task.isCancelled, isCurrentLifecycle(epoch) else { return }
        startObservationIfNeeded(epoch: epoch)
    }

    private func startObservationIfNeeded(epoch: Int) {
        guard
            changeTask == nil,
            isCurrentLifecycle(epoch)
        else {
            return
        }
        let service = service
        changeTask = Task { @MainActor [weak self, service] in
            for await _ in service.changes() {
                guard
                    !Task.isCancelled,
                    let generation = self?.beginRefresh(epoch: epoch)
                else {
                    return
                }
                guard let fetchedVideos = await Self.fetchVideos(from: service) else { continue }
                guard
                    !Task.isCancelled,
                    let self,
                    self.isCurrentLifecycle(epoch)
                else {
                    return
                }
                await self.applyRefresh(
                    fetchedVideos,
                    generation: generation,
                    lifecycleEpoch: epoch
                )
            }
        }
    }

    private func cancelObservation() -> Task<Void, Never>? {
        let task = changeTask
        task?.cancel()
        changeTask = nil
        return task
    }

    private func beginAlbumLifecycleIfNeeded() -> Int? {
        guard !isTearingDown else { return nil }
        if !lifecycleIsActive {
            lifecycleEpoch &+= 1
            lifecycleIsActive = true
        }
        return lifecycleEpoch
    }

    private func waitForAlbumTeardown() async -> Bool {
        guard isTearingDown else { return !Task.isCancelled }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: false)
                    return
                }
                guard isTearingDown else {
                    continuation.resume(returning: true)
                    return
                }
                teardownWaiters[id] = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelTeardownWaiter(id: id)
            }
        }
    }

    private func cancelTeardownWaiter(id: UUID) {
        teardownWaiters.removeValue(forKey: id)?.resume(returning: false)
    }

    private func isCurrentLifecycle(_ epoch: Int) -> Bool {
        lifecycleIsActive
            && !isTearingDown
            && lifecycleEpoch == epoch
    }

    private func beginRefresh(epoch: Int) -> Int? {
        guard isCurrentLifecycle(epoch) else { return nil }
        refreshGeneration &+= 1
        return refreshGeneration
    }

    private func applyRefresh(
        _ fetchedVideos: [PhotoLibraryVideo],
        generation: Int,
        lifecycleEpoch epoch: Int
    ) async {
        guard await refreshCommitGate.acquire() else { return }

        guard
            generation == refreshGeneration,
            !Task.isCancelled,
            isCurrentLifecycle(epoch)
        else {
            await refreshCommitGate.release()
            return
        }

        let sortedVideos = PhotoLibraryVideo.sorted(fetchedVideos)
        let visibleIDs = Set(sortedVideos.map(\.id))
        let removedIDs = Set(videos.map(\.id)).subtracting(visibleIDs)
        if !removedIDs.isEmpty {
            await thumbnailLoader.invalidate(removedIDs)
        }

        videos = sortedVideos
        orderedIdentifiers = sortedVideos.map(\.id)
        var rebuiltIndexByID: [String: Int] = [:]
        rebuiltIndexByID.reserveCapacity(orderedIdentifiers.count)
        for (index, identifier) in orderedIdentifiers.enumerated()
            where rebuiltIndexByID[identifier] == nil {
            rebuiltIndexByID[identifier] = index
        }
        indexByID = rebuiltIndexByID
        activeCells = activeCells.filter { visibleIDs.contains($0.value) }
        if let selectedID, !visibleIDs.contains(selectedID) {
            self.selectedID = nil
        }
        scheduleViewportUpdate()
        await refreshCommitGate.release()
    }

    private func makeViewport() -> AlbumThumbnailViewport? {
        guard
            let metrics = gridMetrics,
            let targetPixelSize = metrics.targetPixelSize,
            let itemsPerViewport = metrics.itemsPerViewport
        else {
            return nil
        }
        let indices = activeCells.values.compactMap { indexByID[$0] }
        guard
            let lower = indices.min(),
            let upper = indices.max(),
            lower >= 0,
            upper < orderedIdentifiers.count
        else {
            return nil
        }
        let (upperBound, overflow) = upper.addingReportingOverflow(1)
        guard !overflow else { return nil }
        return AlbumThumbnailViewport(
            orderedIdentifiers: orderedIdentifiers,
            visibleRange: lower..<upperBound,
            itemsPerViewport: itemsPerViewport,
            targetPixelSize: targetPixelSize
        )
    }

    @discardableResult
    private func scheduleViewportUpdate() -> Task<Void, Never>? {
        guard lifecycleIsActive, !isTearingDown else { return nil }
        pendingViewportUpdate = PendingViewportUpdate(
            lifecycleEpoch: lifecycleEpoch,
            viewport: makeViewport()
        )
        if let viewportTask {
            return viewportTask
        }

        let token = UUID()
        let loader = thumbnailLoader
        let task = Task { @MainActor [weak self, loader] in
            while !Task.isCancelled {
                guard let update = self?.takePendingViewportUpdate(token: token) else {
                    break
                }
                await loader.updatePreheat(update.viewport)
                await Task.yield()
            }
            self?.finishViewportDrain(token: token)
        }
        viewportTaskToken = token
        viewportTask = task
        return task
    }

    private func takePendingViewportUpdate(
        token: UUID
    ) -> PendingViewportUpdate? {
        guard
            viewportTaskToken == token,
            lifecycleIsActive,
            !isTearingDown,
            let update = pendingViewportUpdate,
            update.lifecycleEpoch == lifecycleEpoch
        else {
            return nil
        }
        pendingViewportUpdate = nil
        return update
    }

    private func finishViewportDrain(token: UUID) {
        guard viewportTaskToken == token else { return }
        viewportTask = nil
        viewportTaskToken = nil
    }

    private nonisolated static func fetchVideos(
        from service: any PhotoLibraryVideoServing
    ) async -> [PhotoLibraryVideo]? {
        try? await service.videos()
    }
}
