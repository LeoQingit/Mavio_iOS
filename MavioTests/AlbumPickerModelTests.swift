import CoreGraphics
import Foundation
import XCTest
@testable import Mavio

@MainActor
final class AlbumPickerModelTests: XCTestCase {
    func testSelectionTransfersAndRetapClears() {
        let model = AlbumPickerModel(service: AlbumPickerFakeService())
        let first = video("1")
        let second = video("2")

        model.select(first)
        model.select(second)

        XCTAssertEqual(model.selectedID, "2")
        model.select(second)
        XCTAssertNil(model.selectedID)
    }

    func testAuthorizedLoadUsesAuthorizationWithoutRequestingAndCachesAssetDetails() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            thumbnails: ["1": Data([1])],
            availability: ["1": .networkRequired]
        )
        let model = AlbumPickerModel(service: service)

        await model.load()
        try await waitUntil { model.thumbnails["1"] != nil && model.availability["1"] != nil }

        XCTAssertEqual(model.videos.map(\.id), ["1"])
        XCTAssertEqual(model.thumbnails["1"], Data([1]))
        XCTAssertEqual(model.availability["1"], .networkRequired)
        let requestAuthorizationCallCount = await service.requestAuthorizationCallCount
        XCTAssertEqual(requestAuthorizationCallCount, 0)
    }

    func testNotDeterminedPromptsOnceThenLoadsAuthorizedVideos() async throws {
        let service = AlbumPickerFakeService(
            authorization: .notDetermined,
            requestedAuthorization: .authorized,
            videos: [video("1")]
        )
        let model = AlbumPickerModel(service: service)

        await model.load()
        await model.load()

        try await waitUntil { model.videos.map(\.id) == ["1"] }
        let requestAuthorizationCallCount = await service.requestAuthorizationCallCount
        XCTAssertEqual(requestAuthorizationCallCount, 1)
        XCTAssertFalse(model.showsPermissionAlert)
    }

    func testInitialDenialShowsAlertAndCancelReturnsHome() async {
        let model = AlbumPickerModel(service: AlbumPickerFakeService(authorization: .denied))

        await model.load()

        XCTAssertTrue(model.showsPermissionAlert)
        XCTAssertEqual(model.handlePermissionAlert(.cancel), .home)
        XCTAssertFalse(model.showsPermissionAlert)
    }

    func testSettingsReturnWithRestoredPermissionReloadsAndStays() async throws {
        let service = AlbumPickerFakeService(authorization: .denied, videos: [video("1")])
        let model = AlbumPickerModel(service: service)
        await model.load()

        XCTAssertEqual(model.handlePermissionAlert(.openSettings), .stay)
        XCTAssertTrue(model.openedSettings)
        await service.setAuthorization(.limited)

        let result = await model.handleSettingsReturn()

        try await waitUntil { model.videos.map(\.id) == ["1"] }
        XCTAssertEqual(result, .stay)
        XCTAssertFalse(model.openedSettings)
        XCTAssertFalse(model.showsPermissionAlert)
    }

    func testSettingsReturnWithoutPermissionReturnsHomeWithoutRepeatingAlert() async {
        let service = AlbumPickerFakeService(authorization: .denied)
        let model = AlbumPickerModel(service: service)
        await model.load()
        _ = model.handlePermissionAlert(.openSettings)

        let result = await model.handleSettingsReturn()

        XCTAssertEqual(result, .home)
        XCTAssertFalse(model.showsPermissionAlert)
        XCTAssertFalse(model.openedSettings)
    }

    func testChangeRefreshResortsAndClearsSelectionWhenAssetIsRemoved() async throws {
        let date = Date(timeIntervalSince1970: 100)
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [
                PhotoLibraryVideo(id: "selected", creationDate: date, duration: 10),
                PhotoLibraryVideo(id: "older", creationDate: date.addingTimeInterval(-1), duration: 10)
            ]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil { model.videos.count == 2 }
        model.select(video("selected"))

        await service.replaceVideos([
            PhotoLibraryVideo(id: "newest", creationDate: date.addingTimeInterval(1), duration: 10),
            PhotoLibraryVideo(id: "older", creationDate: date.addingTimeInterval(-1), duration: 10)
        ])

        try await waitUntil { model.videos.map(\.id) == ["newest", "older"] }
        XCTAssertNil(model.selectedID)
    }

    func testRepeatedLoadsKeepOneChangeObserver() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("1")])
        let model = AlbumPickerModel(service: service)
        await model.load()
        await model.load()
        await Task.yield()
        let readsBeforeChange = await service.videoCallCount

        await service.replaceVideos([video("2")])
        try await waitUntil { await service.videoCallCount == readsBeforeChange + 1 }
        try await Task.sleep(for: .milliseconds(50))

        let readsAfterChange = await service.videoCallCount
        XCTAssertEqual(readsAfterChange, readsBeforeChange + 1)
    }

    func testStaleThumbnailResultIsIgnoredAfterAssetRemoval() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil { await service.pendingThumbnailIdentifiers.contains("1") }

        await service.replaceVideos([])
        try await waitUntil { model.videos.isEmpty }
        await service.completeThumbnail(identifier: "1", with: Data([1]))
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertNil(model.thumbnails["1"])
    }

    func testFailedThumbnailDoesNotPreventSelection() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil { await service.pendingThumbnailIdentifiers.contains("1") }
        await service.completeThumbnail(identifier: "1", with: nil)
        try await Task.sleep(for: .milliseconds(50))

        model.select(video("1"))

        XCTAssertEqual(model.selectedID, "1")
        XCTAssertNil(model.thumbnails["1"])
    }

    func testRapidSubmitRunsExactlyOnce() async throws {
        let counter = AlbumPickerSubmissionCounter()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [video("1")])
        )
        await model.load()
        try await waitUntil { model.videos.map(\.id) == ["1"] }
        model.select(video("1"))

        async let first = model.submit { video, thumbnail in
            await counter.submit(video.id, thumbnail)
        }
        async let second = model.submit { video, thumbnail in
            await counter.submit(video.id, thumbnail)
        }
        let results = await (first, second)

        let submissionCount = await counter.count
        XCTAssertEqual(submissionCount, 1)
        XCTAssertEqual([results.0, results.1].compactMap { $0 }.count, 1)
        XCTAssertFalse(model.isSubmitting)
    }

    func testFailedSubmitResetsForAnExplicitRetry() async {
        let counter = AlbumPickerSubmissionCounter()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [video("1")])
        )
        await model.load()
        try? await waitUntil { model.videos.map(\.id) == ["1"] }
        model.select(video("1"))

        let failed = await model.submit { _, _ in
            try await counter.fail()
        }
        let retried = await model.submit { video, thumbnail in
            await counter.submit(video.id, thumbnail)
        }

        XCTAssertNil(failed)
        XCTAssertNotNil(retried)
        let submissionCount = await counter.count
        XCTAssertEqual(submissionCount, 2)
        XCTAssertFalse(model.isSubmitting)
    }

    private func video(_ id: String) -> PhotoLibraryVideo {
        PhotoLibraryVideo(id: id, creationDate: nil, duration: 10)
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @MainActor () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !(await condition()) {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private actor AlbumPickerFakeService: PhotoLibraryVideoServing {
    private var authorizationValue: PhotoLibraryAuthorization
    private var requestedAuthorizationValue: PhotoLibraryAuthorization
    private var videoValues: [PhotoLibraryVideo]
    private var thumbnailValues: [String: Data]
    private var availabilityValues: [String: PhotoLibraryAvailability]
    private let deferredThumbnailIdentifiers: Set<String>
    private var thumbnailContinuations: [String: CheckedContinuation<Data?, Never>] = [:]
    private var requestAuthorizationCalls = 0
    private var videoCalls = 0
    private nonisolated let changeStream: AsyncStream<Void>
    private nonisolated let changeContinuation: AsyncStream<Void>.Continuation

    init(
        authorization: PhotoLibraryAuthorization = .authorized,
        requestedAuthorization: PhotoLibraryAuthorization? = nil,
        videos: [PhotoLibraryVideo] = [],
        thumbnails: [String: Data] = [:],
        availability: [String: PhotoLibraryAvailability] = [:],
        deferredThumbnails: Set<String> = []
    ) {
        authorizationValue = authorization
        requestedAuthorizationValue = requestedAuthorization ?? authorization
        videoValues = PhotoLibraryVideo.sorted(videos)
        thumbnailValues = thumbnails
        availabilityValues = availability
        deferredThumbnailIdentifiers = deferredThumbnails
        (changeStream, changeContinuation) = AsyncStream.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
    }

    var requestAuthorizationCallCount: Int { requestAuthorizationCalls }
    var pendingThumbnailIdentifiers: Set<String> { Set(thumbnailContinuations.keys) }
    var videoCallCount: Int { videoCalls }

    func authorization() async -> PhotoLibraryAuthorization {
        authorizationValue
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        requestAuthorizationCalls += 1
        authorizationValue = requestedAuthorizationValue
        return authorizationValue
    }

    func videos() async throws -> [PhotoLibraryVideo] {
        videoCalls += 1
        return videoValues
    }

    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? {
        if let thumbnail = thumbnailValues[identifier] {
            return thumbnail
        }
        guard deferredThumbnailIdentifiers.contains(identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            thumbnailContinuations[identifier] = continuation
        }
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        availabilityValues[identifier] ?? .unknown
    }

    nonisolated func changes() -> AsyncStream<Void> {
        changeStream
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {}

    func setAuthorization(_ authorization: PhotoLibraryAuthorization) {
        authorizationValue = authorization
    }

    func replaceVideos(_ videos: [PhotoLibraryVideo]) {
        videoValues = PhotoLibraryVideo.sorted(videos)
        changeContinuation.yield()
    }

    func completeThumbnail(identifier: String, with data: Data?) {
        thumbnailContinuations.removeValue(forKey: identifier)?.resume(returning: data)
    }
}

private actor AlbumPickerSubmissionCounter {
    private(set) var count = 0

    func submit(_ identifier: String, _ thumbnail: Data?) async -> UUID {
        count += 1
        try? await Task.sleep(for: .milliseconds(50))
        return UUID()
    }

    func fail() throws -> UUID {
        count += 1
        throw AlbumPickerSubmissionError.failed
    }
}

private enum AlbumPickerSubmissionError: Error {
    case failed
}
