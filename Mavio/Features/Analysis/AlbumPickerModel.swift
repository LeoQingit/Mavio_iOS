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
    private(set) var videos: [PhotoLibraryVideo] = []
    private(set) var selectedID: String?
    private(set) var targetPixelSize: CGSize?
    // Compile-only bridge for the old inline grid until Task 8 replaces it.
    // No code in Tasks 5-7 writes either dictionary; Task 8 deletes both.
    private(set) var thumbnails: [String: Data] = [:]
    private(set) var availability: [String: PhotoLibraryAvailability] = [:]
    private(set) var showsPermissionAlert = false
    private(set) var isSubmitting = false
    private(set) var openedSettings = false
    let service: any PhotoLibraryVideoServing
    let thumbnailLoader: any AlbumThumbnailLoading

    @ObservationIgnored private var authorizationWasRequested = false
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var gridMetrics: AlbumGridMetrics?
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
    }

    var selectedVideo: PhotoLibraryVideo? {
        videos.first { $0.id == selectedID }
    }

    func select(_ video: PhotoLibraryVideo) {
        selectedID = selectedID == video.id ? nil : video.id
    }

    func updateGridMetrics(_ metrics: AlbumGridMetrics) {
        gridMetrics = metrics
        targetPixelSize = metrics.targetPixelSize
    }

    func load() async {
        let service = service
        let initialAuthorization = await service.authorization()
        guard !Task.isCancelled else { return }

        let authorization: PhotoLibraryAuthorization
        if initialAuthorization == .notDetermined {
            guard !authorizationWasRequested else { return }
            authorizationWasRequested = true
            let requestedAuthorization = await service.requestAuthorization()
            guard !Task.isCancelled else { return }
            authorization = requestedAuthorization
        } else {
            authorization = initialAuthorization
        }

        switch authorization {
        case .authorized, .limited:
            await refreshForLifecycle()
        case .denied:
            guard !Task.isCancelled else { return }
            showsPermissionAlert = !openedSettings
        case .notDetermined:
            break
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
        guard openedSettings else { return .stay }

        let service = service
        let authorization = await service.authorization()
        guard !Task.isCancelled else { return .stay }

        switch authorization {
        case .authorized, .limited:
            let generation = beginRefresh()
            guard let fetchedVideos = await Self.fetchVideos(from: service) else {
                guard !Task.isCancelled else { return .stay }
                openedSettings = false
                return .stay
            }
            guard !Task.isCancelled else { return .stay }
            openedSettings = false
            await applyRefresh(fetchedVideos, generation: generation)
            guard !Task.isCancelled else { return .stay }
            startObservationIfNeeded()
            return .stay
        case .notDetermined, .denied:
            guard !Task.isCancelled else { return .stay }
            openedSettings = false
            showsPermissionAlert = false
            cancelObservation()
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

    private func refreshForLifecycle() async {
        let generation = beginRefresh()
        let service = service
        guard let fetchedVideos = await Self.fetchVideos(from: service) else { return }
        guard !Task.isCancelled else { return }
        await applyRefresh(fetchedVideos, generation: generation)
        guard !Task.isCancelled else { return }
        startObservationIfNeeded()
    }

    private func startObservationIfNeeded() {
        guard changeTask == nil else { return }
        let service = service
        changeTask = Task { @MainActor [weak self, service] in
            for await _ in service.changes() {
                guard !Task.isCancelled, let generation = self?.beginRefresh() else { return }
                guard let fetchedVideos = await Self.fetchVideos(from: service) else { continue }
                guard !Task.isCancelled else { return }
                await self?.applyRefresh(fetchedVideos, generation: generation)
            }
        }
    }

    private func cancelObservation() {
        changeTask?.cancel()
        changeTask = nil
    }

    private func beginRefresh() -> Int {
        refreshGeneration &+= 1
        return refreshGeneration
    }

    private func applyRefresh(
        _ fetchedVideos: [PhotoLibraryVideo],
        generation: Int
    ) async {
        guard await refreshCommitGate.acquire() else { return }

        guard generation == refreshGeneration, !Task.isCancelled else {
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
        if let selectedID, !visibleIDs.contains(selectedID) {
            self.selectedID = nil
        }
        await refreshCommitGate.release()
    }

    private nonisolated static func fetchVideos(
        from service: any PhotoLibraryVideoServing
    ) async -> [PhotoLibraryVideo]? {
        try? await service.videos()
    }
}
