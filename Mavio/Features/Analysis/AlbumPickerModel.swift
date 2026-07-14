import CoreGraphics
import Foundation
import Observation

enum AlbumPickerNavigationResult: Equatable {
    case stay
    case home
}

@MainActor
@Observable
final class AlbumPickerModel {
    private(set) var videos: [PhotoLibraryVideo] = []
    private(set) var selectedID: String?
    private(set) var thumbnails: [String: Data] = [:]
    private(set) var availability: [String: PhotoLibraryAvailability] = [:]
    private(set) var showsPermissionAlert = false
    private(set) var isSubmitting = false
    private(set) var openedSettings = false
    let service: any PhotoLibraryVideoServing

    @ObservationIgnored private var authorizationWasRequested = false
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var thumbnailTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var availabilityTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var thumbnailTokens: [String: UUID] = [:]
    @ObservationIgnored private var availabilityTokens: [String: UUID] = [:]
    @ObservationIgnored private var refreshGeneration = 0

    init(service: any PhotoLibraryVideoServing) {
        self.service = service
    }

    deinit {
        changeTask?.cancel()
        thumbnailTasks.values.forEach { $0.cancel() }
        availabilityTasks.values.forEach { $0.cancel() }
    }

    var selectedVideo: PhotoLibraryVideo? {
        videos.first { $0.id == selectedID }
    }

    func select(_ video: PhotoLibraryVideo) {
        selectedID = selectedID == video.id ? nil : video.id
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
            applyRefresh(fetchedVideos, generation: generation)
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
        return try? await action(video, thumbnails[video.id])
    }

    private func refreshForLifecycle() async {
        let generation = beginRefresh()
        let service = service
        guard let fetchedVideos = await Self.fetchVideos(from: service) else { return }
        guard !Task.isCancelled else { return }
        applyRefresh(fetchedVideos, generation: generation)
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
                self?.applyRefresh(fetchedVideos, generation: generation)
            }
        }
    }

    private func cancelObservation() {
        changeTask?.cancel()
        changeTask = nil
    }

    private func beginRefresh() -> Int {
        refreshGeneration &+= 1
        invalidateCachedDataRequests()
        return refreshGeneration
    }

    private func applyRefresh(_ fetchedVideos: [PhotoLibraryVideo], generation: Int) {
        guard generation == refreshGeneration else { return }

        videos = PhotoLibraryVideo.sorted(fetchedVideos)
        let visibleIDs = Set(videos.map(\.id))
        if let selectedID, !visibleIDs.contains(selectedID) {
            self.selectedID = nil
        }
        thumbnails = thumbnails.filter { visibleIDs.contains($0.key) }
        availability = availability.filter { visibleIDs.contains($0.key) }
        requestCachedData(for: videos)
    }

    private func invalidateCachedDataRequests() {
        thumbnailTasks.values.forEach { $0.cancel() }
        availabilityTasks.values.forEach { $0.cancel() }
        thumbnailTasks.removeAll()
        availabilityTasks.removeAll()
        thumbnailTokens.removeAll()
        availabilityTokens.removeAll()
    }

    private func requestCachedData(for videos: [PhotoLibraryVideo]) {
        for video in videos {
            requestThumbnail(for: video.id)
            requestAvailability(for: video.id)
        }
    }

    private func requestThumbnail(for identifier: String) {
        guard thumbnailTokens[identifier] == nil else { return }
        let token = UUID()
        thumbnailTokens[identifier] = token
        let service = service
        thumbnailTasks[identifier] = Task { @MainActor [weak self, service] in
            let thumbnail = await service.thumbnailData(
                identifier: identifier,
                targetPixelSize: CGSize(width: 360, height: 360)
            )
            guard !Task.isCancelled else { return }
            self?.finishThumbnail(thumbnail, identifier: identifier, token: token)
        }
    }

    private func finishThumbnail(_ thumbnail: Data?, identifier: String, token: UUID) {
        guard
            thumbnailTokens[identifier] == token,
            videos.contains(where: { $0.id == identifier })
        else {
            return
        }
        thumbnailTasks[identifier] = nil
        thumbnailTokens[identifier] = nil
        if let thumbnail {
            thumbnails[identifier] = thumbnail
        }
    }

    private func requestAvailability(for identifier: String) {
        guard availabilityTokens[identifier] == nil else { return }
        let token = UUID()
        availabilityTokens[identifier] = token
        let service = service
        availabilityTasks[identifier] = Task { @MainActor [weak self, service] in
            let value = await service.availability(identifier: identifier)
            guard !Task.isCancelled else { return }
            self?.finishAvailability(value, identifier: identifier, token: token)
        }
    }

    private func finishAvailability(
        _ value: PhotoLibraryAvailability,
        identifier: String,
        token: UUID
    ) {
        guard
            availabilityTokens[identifier] == token,
            videos.contains(where: { $0.id == identifier })
        else {
            return
        }
        availabilityTasks[identifier] = nil
        availabilityTokens[identifier] = nil
        availability[identifier] = value
    }

    private nonisolated static func fetchVideos(
        from service: any PhotoLibraryVideoServing
    ) async -> [PhotoLibraryVideo]? {
        try? await service.videos()
    }
}
