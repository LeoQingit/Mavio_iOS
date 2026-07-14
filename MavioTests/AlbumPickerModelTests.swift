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

    func testConcurrentLoadsStartOnlyOnePermissionRequest() async throws {
        let service = AlbumPickerFakeService(
            authorization: .notDetermined,
            requestedAuthorization: .authorized,
            videos: [video("1")],
            suspendsAuthorizationRequest: true
        )
        let model = AlbumPickerModel(service: service)

        let first = Task { await model.load() }
        await service.waitForPendingAuthorizationRequests(1)
        let secondFinished = AlbumPickerTestBarrier()
        let second = Task {
            await model.load()
            await secondFinished.arrive()
        }
        await service.waitForAuthorizationReads(2)
        await secondFinished.wait()

        let requestCount = await service.requestAuthorizationCallCount
        XCTAssertEqual(requestCount, 1)

        await service.completeAuthorizationRequest()
        await first.value
        await second.value
        try await waitUntil { model.videos.map(\.id) == ["1"] }
    }

    func testCancelledPermissionRequestDoesNotPermitAnotherPrompt() async throws {
        let service = AlbumPickerFakeService(
            authorization: .notDetermined,
            requestedAuthorization: .notDetermined,
            suspendsAuthorizationRequest: true
        )
        let model = AlbumPickerModel(service: service)

        let first = Task { await model.load() }
        await service.waitForPendingAuthorizationRequests(1)
        first.cancel()
        await service.completeAuthorizationRequest()
        await first.value

        await model.load()

        let requestCount = await service.requestAuthorizationCallCount
        XCTAssertEqual(requestCount, 1)
    }

    func testCancelPermissionAlertHidesAlertAndReturnsHome() async {
        let model = AlbumPickerModel(service: AlbumPickerFakeService(authorization: .denied))
        await model.load()

        XCTAssertTrue(model.showsPermissionAlert)
        XCTAssertEqual(model.cancelPermissionAlert(), .home)
        XCTAssertFalse(model.showsPermissionAlert)
    }

    func testOpenSettingsRecordsTripWithoutNavigationDecision() async {
        let model = AlbumPickerModel(service: AlbumPickerFakeService(authorization: .denied))
        await model.load()

        model.openSettings()

        XCTAssertFalse(model.showsPermissionAlert)
        XCTAssertTrue(model.openedSettings)
    }

    func testSettingsReturnWithRestoredPermissionReloadsAndStays() async throws {
        let service = AlbumPickerFakeService(authorization: .denied, videos: [video("1")])
        let model = AlbumPickerModel(service: service)
        await model.load()
        model.openSettings()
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
        model.openSettings()

        let result = await model.handleSettingsReturn()

        XCTAssertEqual(result, .home)
        XCTAssertFalse(model.showsPermissionAlert)
        XCTAssertFalse(model.openedSettings)
    }

    func testCancelledLoadAfterAuthorizationLeavesModelUnchanged() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            suspendsAuthorization: true
        )
        let model = AlbumPickerModel(service: service)

        let task = Task { await model.load() }
        await service.waitForPendingAuthorizations(1)
        task.cancel()
        await service.completeAuthorization()
        await task.value

        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertFalse(model.showsPermissionAlert)
        XCTAssertFalse(model.openedSettings)
    }

    func testCancelledSettingsReturnAfterAuthorizationLeavesTripUnchanged() async throws {
        let service = AlbumPickerFakeService(authorization: .denied)
        let model = AlbumPickerModel(service: service)
        await model.load()
        model.openSettings()
        await service.setAuthorizationSuspended(true)

        let task = Task { await model.handleSettingsReturn() }
        await service.waitForPendingAuthorizations(1)
        task.cancel()
        await service.completeAuthorization()
        let result = await task.value

        XCTAssertEqual(result, .stay)
        XCTAssertTrue(model.openedSettings)
        XCTAssertFalse(model.showsPermissionAlert)
    }

    func testCancelledLoadDuringVideosDoesNotMutateStateOrStartObservation() async {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")]
        )
        let model = AlbumPickerModel(service: service)
        await service.setVideosSuspended(true)

        let task = Task { await model.load() }
        await service.waitForPendingVideos(1)
        task.cancel()
        await service.completeVideos()
        await task.value

        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertTrue(model.thumbnails.isEmpty)
        XCTAssertTrue(model.availability.isEmpty)
        XCTAssertFalse(model.showsPermissionAlert)
        XCTAssertFalse(model.openedSettings)
        let subscriberCount = await service.changeSubscriberCount
        XCTAssertEqual(subscriberCount, 0)
    }

    func testCancelledSettingsReturnDuringVideosPreservesSettingsTripAndDoesNotObserve() async {
        let service = AlbumPickerFakeService(authorization: .denied, videos: [video("1")])
        let model = AlbumPickerModel(service: service)
        await model.load()
        model.openSettings()
        await service.setAuthorization(.authorized)
        await service.setVideosSuspended(true)

        let task = Task { await model.handleSettingsReturn() }
        await service.waitForPendingVideos(1)
        task.cancel()
        await service.completeVideos()
        let result = await task.value

        XCTAssertEqual(result, .stay)
        XCTAssertTrue(model.openedSettings)
        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertTrue(model.thumbnails.isEmpty)
        XCTAssertTrue(model.availability.isEmpty)
        let subscriberCount = await service.changeSubscriberCount
        XCTAssertEqual(subscriberCount, 0)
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
        await service.waitForChangeSubscribers(1)

        await service.setVideosSuspended(true)
        await service.replaceVideos([video("2")])
        await service.waitForPendingVideos(1)

        let subscriberCount = await service.changeSubscriberCount
        let pendingVideoCount = await service.pendingVideoCount
        XCTAssertEqual(subscriberCount, 1)
        XCTAssertEqual(pendingVideoCount, 1)
        await service.completeVideos()
    }

    func testRefreshKeepsSuccessfulCacheVisibleAndPrunesItWhenAssetIsRemoved() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"],
            deferredAvailability: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        await service.waitForThumbnailRequests(identifier: "1", count: 1)
        await service.waitForAvailabilityRequests(identifier: "1", count: 1)
        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))
        await service.completeAvailability(identifier: "1", at: 0, with: .networkRequired)
        try await waitUntil {
            model.thumbnails["1"] == Data([1]) && model.availability["1"] == .networkRequired
        }

        await service.replaceVideos([video("1")])
        await service.waitForThumbnailRequests(identifier: "1", count: 2)
        await service.waitForAvailabilityRequests(identifier: "1", count: 2)

        await service.setVideosSuspended(true)
        await service.replaceVideos([video("1")])
        await service.waitForPendingVideos(1)
        await service.completeThumbnail(identifier: "1", at: 1, with: Data([9]))
        await service.completeAvailability(identifier: "1", at: 1, with: .local)
        await service.completeVideos()
        await service.setVideosSuspended(false)
        await service.waitForThumbnailRequests(identifier: "1", count: 3)
        await service.waitForAvailabilityRequests(identifier: "1", count: 3)

        XCTAssertEqual(model.thumbnails["1"], Data([1]))
        XCTAssertEqual(model.availability["1"], .networkRequired)

        await service.completeThumbnail(identifier: "1", at: 2, with: Data([2]))
        await service.completeAvailability(identifier: "1", at: 2, with: .local)
        try await waitUntil {
            model.thumbnails["1"] == Data([2]) && model.availability["1"] == .local
        }

        await service.setVideosSuspended(true)
        await service.replaceVideos([video("2")])
        await service.waitForPendingVideos(2)
        await service.completeVideos()
        await service.setVideosSuspended(false)
        await service.waitForThumbnailRequests(identifier: "2", count: 1)
        await service.waitForAvailabilityRequests(identifier: "2", count: 1)

        XCTAssertNil(model.thumbnails["1"])
        XCTAssertNil(model.availability["1"])
    }

    func testFailedRefreshKeepsSuccessfulCacheAndBlocksStaleResultsUntilFreshRetry() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"],
            deferredAvailability: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        await service.waitForThumbnailRequests(identifier: "1", count: 1)
        await service.waitForAvailabilityRequests(identifier: "1", count: 1)
        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))
        await service.completeAvailability(identifier: "1", at: 0, with: .networkRequired)
        try await waitUntil {
            model.thumbnails["1"] == Data([1]) && model.availability["1"] == .networkRequired
        }

        await service.replaceVideos([video("1")])
        await service.waitForThumbnailRequests(identifier: "1", count: 2)
        await service.waitForAvailabilityRequests(identifier: "1", count: 2)

        await service.setVideosSuspended(true)
        await service.replaceVideos([video("1")])
        await service.waitForPendingVideos(1)

        await service.completeThumbnail(identifier: "1", at: 1, with: Data([9]))
        await service.completeAvailability(identifier: "1", at: 1, with: .local)
        await service.failVideos()
        await service.setVideosSuspended(false)
        await service.replaceVideos([video("1")])
        await service.waitForThumbnailRequests(identifier: "1", count: 3)
        await service.waitForAvailabilityRequests(identifier: "1", count: 3)

        XCTAssertEqual(model.thumbnails["1"], Data([1]))
        XCTAssertEqual(model.availability["1"], .networkRequired)

        await service.completeThumbnail(identifier: "1", at: 2, with: Data([2]))
        await service.completeAvailability(identifier: "1", at: 2, with: .local)
        try await waitUntil {
            model.thumbnails["1"] == Data([2]) && model.availability["1"] == .local
        }
    }

    func testCacheCompletionsPermitExactlyOneFreshRequestOnLaterRefresh() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"],
            deferredAvailability: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        await service.waitForThumbnailRequests(identifier: "1", count: 1)
        await service.waitForAvailabilityRequests(identifier: "1", count: 1)
        await service.completeThumbnail(identifier: "1", at: 0, with: nil)
        await service.completeAvailability(identifier: "1", at: 0, with: .networkRequired)

        await service.replaceVideos([video("1")])
        await service.waitForThumbnailRequests(identifier: "1", count: 2)
        await service.waitForAvailabilityRequests(identifier: "1", count: 2)
        await service.completeThumbnail(identifier: "1", at: 1, with: Data([2]))
        await service.completeAvailability(identifier: "1", at: 1, with: .local)
        try await waitUntil {
            model.thumbnails["1"] == Data([2]) && model.availability["1"] == .local
        }

        let thumbnailCount = await service.thumbnailRequestCount(identifier: "1")
        let availabilityCount = await service.availabilityRequestCount(identifier: "1")
        XCTAssertEqual(thumbnailCount, 2)
        XCTAssertEqual(availabilityCount, 2)

        await service.replaceVideos([video("1")])
        await service.waitForThumbnailRequests(identifier: "1", count: 3)
        await service.waitForAvailabilityRequests(identifier: "1", count: 3)
        await service.completeThumbnail(identifier: "1", at: 2, with: Data([3]))
        await service.completeAvailability(identifier: "1", at: 2, with: .unknown)
        try await waitUntil {
            model.thumbnails["1"] == Data([3]) && model.availability["1"] == .unknown
        }

        let refreshedThumbnailCount = await service.thumbnailRequestCount(identifier: "1")
        let refreshedAvailabilityCount = await service.availabilityRequestCount(identifier: "1")
        XCTAssertEqual(refreshedThumbnailCount, 3)
        XCTAssertEqual(refreshedAvailabilityCount, 3)
    }

    func testStaleThumbnailResultIsIgnoredAfterAssetRemoval() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        await service.waitForThumbnailRequests(identifier: "1", count: 1)

        await service.replaceVideos([video("2")])
        await service.waitForThumbnailRequests(identifier: "2", count: 1)
        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))

        XCTAssertNil(model.thumbnails["1"])
    }

    func testModelDeallocatesWhileNonCooperativeChangeRefreshIsSuspended() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("1")])
        var model: AlbumPickerModel? = AlbumPickerModel(service: service)
        weak let releasedModel = model
        await model?.load()
        await service.setVideosSuspended(true)

        await service.replaceVideos([video("2")])
        await service.waitForPendingVideos(1)
        model = nil

        try await waitUntil { releasedModel == nil }
        await service.completeVideos()
    }

    func testFailedThumbnailDoesNotPreventSelection() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        await service.waitForThumbnailRequests(identifier: "1", count: 1)
        await service.completeThumbnail(identifier: "1", at: 0, with: nil)

        model.select(video("1"))

        XCTAssertEqual(model.selectedID, "1")
        XCTAssertNil(model.thumbnails["1"])
    }

    func testRapidSubmitRunsExactlyOnceWithSelectedVideoAndCachedThumbnail() async throws {
        let thumbnail = Data([7, 8, 9])
        let counter = AlbumPickerSubmissionCounter()
        let selected = video("selected")
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected], thumbnails: [selected.id: thumbnail])
        )
        await model.load()
        try await waitUntil { model.thumbnails[selected.id] == thumbnail }
        model.select(selected)

        let first = Task { await model.submit { video, data in await counter.submit(video.id, data) } }
        await counter.waitForSubmissions(1)
        let second = Task { await model.submit { video, data in await counter.submit(video.id, data) } }
        let secondResult = await second.value
        await counter.completeNext()
        let firstResult = await first.value

        let submissions = await counter.submissions
        XCTAssertEqual(submissions, [AlbumPickerSubmission(identifier: selected.id, thumbnail: thumbnail)])
        XCTAssertNil(secondResult)
        XCTAssertNotNil(firstResult)
        XCTAssertFalse(model.isSubmitting)
    }

    func testFailedSubmitResetsForAnExplicitRetry() async {
        let counter = AlbumPickerSubmissionCounter()
        let selected = video("1")
        let model = AlbumPickerModel(service: AlbumPickerFakeService(videos: [selected]))
        await model.load()
        model.select(selected)

        let failed = await model.submit { _, _ in try await counter.fail() }
        let retry = Task { await model.submit { video, data in await counter.submit(video.id, data) } }
        await counter.waitForSubmissions(1)
        await counter.completeNext()
        let retried = await retry.value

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
    private let deferredAvailabilityIdentifiers: Set<String>
    private var authorizationIsSuspended: Bool
    private var authorizationRequestIsSuspended: Bool
    private var videosAreSuspended = false
    private var authorizationContinuations: [CheckedContinuation<PhotoLibraryAuthorization, Never>] = []
    private var authorizationRequestContinuations: [CheckedContinuation<PhotoLibraryAuthorization, Never>] = []
    private var videoContinuations: [CheckedContinuation<AlbumPickerFakeVideoResponse, Never>] = []
    private var thumbnailContinuations: [String: [CheckedContinuation<Data?, Never>?]] = [:]
    private var availabilityContinuations: [String: [CheckedContinuation<PhotoLibraryAvailability, Never>?]] = [:]
    private nonisolated let signals = AlbumPickerTestSignals()
    private nonisolated let changeStream: AsyncStream<Void>
    private nonisolated let changeContinuation: AsyncStream<Void>.Continuation

    init(
        authorization: PhotoLibraryAuthorization = .authorized,
        requestedAuthorization: PhotoLibraryAuthorization? = nil,
        videos: [PhotoLibraryVideo] = [],
        thumbnails: [String: Data] = [:],
        availability: [String: PhotoLibraryAvailability] = [:],
        deferredThumbnails: Set<String> = [],
        deferredAvailability: Set<String> = [],
        suspendsAuthorization: Bool = false,
        suspendsAuthorizationRequest: Bool = false
    ) {
        authorizationValue = authorization
        requestedAuthorizationValue = requestedAuthorization ?? authorization
        videoValues = PhotoLibraryVideo.sorted(videos)
        thumbnailValues = thumbnails
        availabilityValues = availability
        deferredThumbnailIdentifiers = deferredThumbnails
        deferredAvailabilityIdentifiers = deferredAvailability
        authorizationIsSuspended = suspendsAuthorization
        authorizationRequestIsSuspended = suspendsAuthorizationRequest
        (changeStream, changeContinuation) = AsyncStream.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
    }

    var requestAuthorizationCallCount: Int { signals.count(.authorizationRequest) }
    var videoCallCount: Int { signals.count(.videoRequest) }
    var pendingAuthorizationCount: Int { authorizationContinuations.count }
    var pendingAuthorizationRequestCount: Int { authorizationRequestContinuations.count }
    var pendingVideoCount: Int { videoContinuations.count }
    var changeSubscriberCount: Int { signals.count(.changeSubscriber) }

    func authorization() async -> PhotoLibraryAuthorization {
        signals.record(.authorizationRead)
        guard authorizationIsSuspended else { return authorizationValue }
        return await withCheckedContinuation { continuation in
            authorizationContinuations.append(continuation)
            signals.record(.pendingAuthorization)
        }
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        signals.record(.authorizationRequest)
        guard authorizationRequestIsSuspended else {
            authorizationValue = requestedAuthorizationValue
            return authorizationValue
        }
        return await withCheckedContinuation { continuation in
            authorizationRequestContinuations.append(continuation)
            signals.record(.pendingAuthorizationRequest)
        }
    }

    func completeAuthorizationRequest() {
        authorizationValue = requestedAuthorizationValue
        let continuations = authorizationRequestContinuations
        authorizationRequestContinuations.removeAll()
        continuations.forEach { $0.resume(returning: authorizationValue) }
    }

    func videos() async throws -> [PhotoLibraryVideo] {
        signals.record(.videoRequest)
        let response: AlbumPickerFakeVideoResponse
        if videosAreSuspended {
            response = await withCheckedContinuation { continuation in
                videoContinuations.append(continuation)
                signals.record(.pendingVideo)
            }
        } else {
            response = .success(videoValues)
        }
        switch response {
        case let .success(videos):
            return videos
        case .failure:
            throw AlbumPickerFakeVideoError.failed
        }
    }

    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? {
        signals.record(.thumbnailRequest(identifier))
        if let thumbnail = thumbnailValues[identifier] { return thumbnail }
        guard deferredThumbnailIdentifiers.contains(identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            thumbnailContinuations[identifier, default: []].append(continuation)
        }
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        signals.record(.availabilityRequest(identifier))
        if let value = availabilityValues[identifier] { return value }
        guard deferredAvailabilityIdentifiers.contains(identifier) else { return .unknown }
        return await withCheckedContinuation { continuation in
            availabilityContinuations[identifier, default: []].append(continuation)
        }
    }

    nonisolated func changes() -> AsyncStream<Void> {
        signals.record(.changeSubscriber)
        return changeStream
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

    func setAuthorizationSuspended(_ value: Bool) {
        authorizationIsSuspended = value
    }

    func completeAuthorization() {
        let continuations = authorizationContinuations
        authorizationContinuations.removeAll()
        continuations.forEach { $0.resume(returning: authorizationValue) }
    }

    func setVideosSuspended(_ value: Bool) {
        videosAreSuspended = value
    }

    func completeVideos() {
        let continuations = videoContinuations
        videoContinuations.removeAll()
        continuations.forEach { $0.resume(returning: .success(videoValues)) }
    }

    func failVideos() {
        let continuations = videoContinuations
        videoContinuations.removeAll()
        continuations.forEach { $0.resume(returning: .failure) }
    }

    func replaceVideos(_ videos: [PhotoLibraryVideo]) {
        videoValues = PhotoLibraryVideo.sorted(videos)
        changeContinuation.yield()
    }

    func waitForAuthorizationReads(_ count: Int) async {
        await signals.wait(for: .authorizationRead, count: count)
    }

    func waitForPendingAuthorizations(_ count: Int) async {
        await signals.wait(for: .pendingAuthorization, count: count)
    }

    func waitForPendingAuthorizationRequests(_ count: Int) async {
        await signals.wait(for: .pendingAuthorizationRequest, count: count)
    }

    func waitForPendingVideos(_ count: Int) async {
        await signals.wait(for: .pendingVideo, count: count)
    }

    func waitForThumbnailRequests(identifier: String, count: Int) async {
        await signals.wait(for: .thumbnailRequest(identifier), count: count)
    }

    func waitForAvailabilityRequests(identifier: String, count: Int) async {
        await signals.wait(for: .availabilityRequest(identifier), count: count)
    }

    func waitForChangeSubscribers(_ count: Int) async {
        await signals.wait(for: .changeSubscriber, count: count)
    }

    func thumbnailRequestCount(identifier: String) -> Int {
        signals.count(.thumbnailRequest(identifier))
    }

    func availabilityRequestCount(identifier: String) -> Int {
        signals.count(.availabilityRequest(identifier))
    }

    func completeThumbnail(identifier: String, at index: Int, with data: Data?) {
        guard thumbnailContinuations[identifier]?.indices.contains(index) == true else { return }
        let continuation = thumbnailContinuations[identifier]![index]
        thumbnailContinuations[identifier]![index] = nil
        continuation?.resume(returning: data)
    }

    func completeAvailability(
        identifier: String,
        at index: Int,
        with value: PhotoLibraryAvailability
    ) {
        guard availabilityContinuations[identifier]?.indices.contains(index) == true else { return }
        let continuation = availabilityContinuations[identifier]![index]
        availabilityContinuations[identifier]![index] = nil
        continuation?.resume(returning: value)
    }
}

private actor AlbumPickerSubmissionCounter {
    private(set) var count = 0
    private(set) var submissions: [AlbumPickerSubmission] = []
    private var continuations: [CheckedContinuation<UUID, Never>] = []
    private let signals = AlbumPickerTestSignals()

    func submit(_ identifier: String, _ thumbnail: Data?) async -> UUID {
        count += 1
        submissions.append(AlbumPickerSubmission(identifier: identifier, thumbnail: thumbnail))
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
            signals.record(.submission)
        }
    }

    func waitForSubmissions(_ count: Int) async {
        await signals.wait(for: .submission, count: count)
    }

    func completeNext() {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: UUID())
    }

    func fail() throws -> UUID {
        count += 1
        throw AlbumPickerSubmissionError.failed
    }
}

private enum AlbumPickerFakeVideoResponse: Sendable {
    case success([PhotoLibraryVideo])
    case failure
}

private enum AlbumPickerFakeVideoError: Error {
    case failed
}

private enum AlbumPickerTestSignal: Hashable {
    case authorizationRead
    case authorizationRequest
    case pendingAuthorization
    case pendingAuthorizationRequest
    case videoRequest
    case pendingVideo
    case thumbnailRequest(String)
    case availabilityRequest(String)
    case changeSubscriber
    case submission
}

private final class AlbumPickerTestSignals: @unchecked Sendable {
    private struct Waiter {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var counts: [AlbumPickerTestSignal: Int] = [:]
    private var waiters: [AlbumPickerTestSignal: [Waiter]] = [:]

    func record(_ signal: AlbumPickerTestSignal) {
        lock.lock()
        counts[signal, default: 0] += 1
        let currentCount = counts[signal, default: 0]
        let matching = waiters[signal, default: []].filter { $0.count <= currentCount }
        waiters[signal] = waiters[signal, default: []].filter { $0.count > currentCount }
        lock.unlock()
        matching.forEach { $0.continuation.resume() }
    }

    func count(_ signal: AlbumPickerTestSignal) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return counts[signal, default: 0]
    }

    func wait(for signal: AlbumPickerTestSignal, count: Int) async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if counts[signal, default: 0] >= count {
                lock.unlock()
                continuation.resume()
            } else {
                waiters[signal, default: []].append(Waiter(count: count, continuation: continuation))
                lock.unlock()
            }
        }
    }
}

private actor AlbumPickerTestBarrier {
    private var arrived = false
    private var continuations: [CheckedContinuation<Void, Never>] = []

    func arrive() {
        arrived = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func wait() async {
        guard !arrived else { return }
        await withCheckedContinuation { continuations.append($0) }
    }
}

private struct AlbumPickerSubmission: Equatable {
    let identifier: String
    let thumbnail: Data?
}

private enum AlbumPickerSubmissionError: Error {
    case failed
}
