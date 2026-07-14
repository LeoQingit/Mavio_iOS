import CoreGraphics
import Foundation
import Observation

enum AlbumPickerNavigationResult: Equatable {
    case stay
    case home
}

enum AlbumPickerPermissionAlertAction {
    case cancel
    case openSettings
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
        let initialAuthorization = await service.authorization()
        let authorization: PhotoLibraryAuthorization
        if initialAuthorization == .notDetermined {
            guard !authorizationWasRequested else { return }
            authorizationWasRequested = true
            authorization = await service.requestAuthorization()
        } else {
            authorization = initialAuthorization
        }

        switch authorization {
        case .authorized, .limited:
            await loadAuthorizedVideos()
        case .denied:
            showsPermissionAlert = !openedSettings
        case .notDetermined:
            break
        }
    }

    func handlePermissionAlert(_ action: AlbumPickerPermissionAlertAction) -> AlbumPickerNavigationResult {
        showsPermissionAlert = false
        switch action {
        case .cancel:
            openedSettings = false
            return .home
        case .openSettings:
            openedSettings = true
            return .stay
        }
    }

    func handleSettingsReturn() async -> AlbumPickerNavigationResult {
        guard openedSettings else { return .stay }
        openedSettings = false

        switch await service.authorization() {
        case .authorized, .limited:
            await loadAuthorizedVideos()
            return .stay
        case .notDetermined, .denied:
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

    private func loadAuthorizedVideos() async {
        showsPermissionAlert = false
        startObservationIfNeeded()
        await refreshVideos()
    }

    private func startObservationIfNeeded() {
        guard changeTask == nil else { return }
        let service = service
        changeTask = Task { @MainActor [weak self, service] in
            for await _ in service.changes() {
                guard !Task.isCancelled else { return }
                await self?.refreshVideos()
            }
        }
    }

    private func cancelObservation() {
        changeTask?.cancel()
        changeTask = nil
    }

    private func refreshVideos() async {
        refreshGeneration &+= 1
        let generation = refreshGeneration
        let fetchedVideos: [PhotoLibraryVideo]
        do {
            fetchedVideos = try await service.videos()
        } catch {
            return
        }
        guard generation == refreshGeneration, !Task.isCancelled else { return }

        videos = PhotoLibraryVideo.sorted(fetchedVideos)
        let visibleIDs = Set(videos.map(\.id))
        if let selectedID, !visibleIDs.contains(selectedID) {
            self.selectedID = nil
        }
        discardMissingCachedData(visibleIDs: visibleIDs)
        requestCachedData(for: videos)
    }

    private func discardMissingCachedData(visibleIDs: Set<String>) {
        thumbnails = thumbnails.filter { visibleIDs.contains($0.key) }
        availability = availability.filter { visibleIDs.contains($0.key) }

        for id in thumbnailTokens.keys.filter({ !visibleIDs.contains($0) }) {
            thumbnailTokens.removeValue(forKey: id)
            thumbnailTasks.removeValue(forKey: id)?.cancel()
        }
        for id in availabilityTokens.keys.filter({ !visibleIDs.contains($0) }) {
            availabilityTokens.removeValue(forKey: id)
            availabilityTasks.removeValue(forKey: id)?.cancel()
        }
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
            guard
                !Task.isCancelled,
                let self,
                self.thumbnailTokens[identifier] == token,
                self.videos.contains(where: { $0.id == identifier })
            else {
                return
            }
            if let thumbnail {
                self.thumbnails[identifier] = thumbnail
            }
            self.thumbnailTasks[identifier] = nil
        }
    }

    private func requestAvailability(for identifier: String) {
        guard availabilityTokens[identifier] == nil else { return }
        let token = UUID()
        availabilityTokens[identifier] = token
        let service = service
        availabilityTasks[identifier] = Task { @MainActor [weak self, service] in
            let value = await service.availability(identifier: identifier)
            guard
                !Task.isCancelled,
                let self,
                self.availabilityTokens[identifier] == token,
                self.videos.contains(where: { $0.id == identifier })
            else {
                return
            }
            self.availability[identifier] = value
            self.availabilityTasks[identifier] = nil
        }
    }
}
