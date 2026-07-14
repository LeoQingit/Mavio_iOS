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
        try await waitUntil { await service.pendingAuthorizationRequestCount == 1 }
        let second = Task { await model.load() }
        try await Task.sleep(for: .milliseconds(50))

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
        try await waitUntil { await service.pendingAuthorizationRequestCount == 1 }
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
        try await waitUntil { await service.pendingAuthorizationCount == 1 }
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
        try await waitUntil { await service.pendingAuthorizationCount == 1 }
        task.cancel()
        await service.completeAuthorization()
        let result = await task.value

        XCTAssertEqual(result, .stay)
        XCTAssertTrue(model.openedSettings)
        XCTAssertFalse(model.showsPermissionAlert)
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
        await Task.yield()
        let readsBeforeChange = await service.videoCallCount

        await service.replaceVideos([video("2")])
        try await waitUntil { await service.videoCallCount == readsBeforeChange + 1 }
        try await Task.sleep(for: .milliseconds(50))

        let readsAfterChange = await service.videoCallCount
        XCTAssertEqual(readsAfterChange, readsBeforeChange + 1)
    }

    func testRetainedAssetStaleThumbnailAndAvailabilityCannotPublishAfterRefresh() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"],
            deferredAvailability: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil {
            let thumbnailCount = await service.thumbnailRequestCount(identifier: "1")
            let availabilityCount = await service.availabilityRequestCount(identifier: "1")
            return thumbnailCount == 1 && availabilityCount == 1
        }

        await service.replaceVideos([video("1")])
        try await waitUntil {
            let thumbnailCount = await service.thumbnailRequestCount(identifier: "1")
            let availabilityCount = await service.availabilityRequestCount(identifier: "1")
            return thumbnailCount == 2 && availabilityCount == 2
        }
        await service.completeThumbnail(identifier: "1", at: 1, with: Data([2]))
        await service.completeAvailability(identifier: "1", at: 1, with: .local)
        try await waitUntil {
            model.thumbnails["1"] == Data([2]) && model.availability["1"] == .local
        }

        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))
        await service.completeAvailability(identifier: "1", at: 0, with: .networkRequired)
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(model.thumbnails["1"], Data([2]))
        XCTAssertEqual(model.availability["1"], .local)
    }

    func testRefreshInvalidatesRetainedRequestsBeforeVideosReturn() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"],
            deferredAvailability: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil {
            let thumbnailCount = await service.thumbnailRequestCount(identifier: "1")
            let availabilityCount = await service.availabilityRequestCount(identifier: "1")
            return thumbnailCount == 1 && availabilityCount == 1
        }

        await service.setVideosSuspended(true)
        await service.replaceVideos([video("1")])
        try await waitUntil { await service.pendingVideoCount == 1 }

        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))
        await service.completeAvailability(identifier: "1", at: 0, with: .networkRequired)
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertNil(model.thumbnails["1"])
        XCTAssertNil(model.availability["1"])

        await service.completeVideos()
        try await waitUntil {
            let thumbnailCount = await service.thumbnailRequestCount(identifier: "1")
            let availabilityCount = await service.availabilityRequestCount(identifier: "1")
            return thumbnailCount == 2 && availabilityCount == 2
        }
        await service.completeThumbnail(identifier: "1", at: 1, with: Data([2]))
        await service.completeAvailability(identifier: "1", at: 1, with: .local)
        try await waitUntil {
            model.thumbnails["1"] == Data([2]) && model.availability["1"] == .local
        }
    }

    func testFailedThumbnailClearsRequestStateAndRefreshRetries() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil { await service.thumbnailRequestCount(identifier: "1") == 1 }
        await service.completeThumbnail(identifier: "1", at: 0, with: nil)

        await service.replaceVideos([video("1")])
        try await waitUntil { await service.thumbnailRequestCount(identifier: "1") == 2 }
        await service.completeThumbnail(identifier: "1", at: 1, with: Data([2]))
        try await waitUntil { model.thumbnails["1"] == Data([2]) }

        XCTAssertEqual(model.selectedID, nil)
    }

    func testStaleThumbnailResultIsIgnoredAfterAssetRemoval() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("1")],
            deferredThumbnails: ["1"]
        )
        let model = AlbumPickerModel(service: service)
        await model.load()
        try await waitUntil { await service.thumbnailRequestCount(identifier: "1") == 1 }

        await service.replaceVideos([])
        try await waitUntil { model.videos.isEmpty }
        await service.completeThumbnail(identifier: "1", at: 0, with: Data([1]))
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertNil(model.thumbnails["1"])
    }

    func testModelDeallocatesWhileNonCooperativeChangeRefreshIsSuspended() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("1")])
        var model: AlbumPickerModel? = AlbumPickerModel(service: service)
        weak var releasedModel = model
        await model?.load()
        await service.setVideosSuspended(true)

        await service.replaceVideos([video("2")])
        try await waitUntil { await service.pendingVideoCount == 1 }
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
        try await waitUntil { await service.thumbnailRequestCount(identifier: "1") == 1 }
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

        async let first = model.submit { video, data in await counter.submit(video.id, data) }
        async let second = model.submit { video, data in await counter.submit(video.id, data) }
        let results = await (first, second)

        let submissions = await counter.submissions
        XCTAssertEqual(submissions, [AlbumPickerSubmission(identifier: selected.id, thumbnail: thumbnail)])
        XCTAssertEqual([results.0, results.1].compactMap { $0 }.count, 1)
        XCTAssertFalse(model.isSubmitting)
    }

    func testFailedSubmitResetsForAnExplicitRetry() async {
        let counter = AlbumPickerSubmissionCounter()
        let selected = video("1")
        let model = AlbumPickerModel(service: AlbumPickerFakeService(videos: [selected]))
        await model.load()
        model.select(selected)

        let failed = await model.submit { _, _ in try await counter.fail() }
        let retried = await model.submit { video, data in await counter.submit(video.id, data) }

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
    private var videoContinuations: [CheckedContinuation<[PhotoLibraryVideo], Never>] = []
    private var thumbnailContinuations: [String: [CheckedContinuation<Data?, Never>?]] = [:]
    private var availabilityContinuations: [String: [CheckedContinuation<PhotoLibraryAvailability, Never>?]] = [:]
    private var thumbnailCalls: [String: Int] = [:]
    private var availabilityCalls: [String: Int] = [:]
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

    var requestAuthorizationCallCount: Int { requestAuthorizationCalls }
    var videoCallCount: Int { videoCalls }
    var pendingAuthorizationCount: Int { authorizationContinuations.count }
    var pendingAuthorizationRequestCount: Int { authorizationRequestContinuations.count }
    var pendingVideoCount: Int { videoContinuations.count }

    func authorization() async -> PhotoLibraryAuthorization {
        guard authorizationIsSuspended else { return authorizationValue }
        return await withCheckedContinuation { authorizationContinuations.append($0) }
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        requestAuthorizationCalls += 1
        guard authorizationRequestIsSuspended else {
            authorizationValue = requestedAuthorizationValue
            return authorizationValue
        }
        return await withCheckedContinuation { authorizationRequestContinuations.append($0) }
    }

    func completeAuthorizationRequest() {
        authorizationValue = requestedAuthorizationValue
        let continuations = authorizationRequestContinuations
        authorizationRequestContinuations.removeAll()
        continuations.forEach { $0.resume(returning: authorizationValue) }
    }

    func videos() async throws -> [PhotoLibraryVideo] {
        videoCalls += 1
        guard videosAreSuspended else { return videoValues }
        return await withCheckedContinuation { videoContinuations.append($0) }
    }

    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? {
        thumbnailCalls[identifier, default: 0] += 1
        if let thumbnail = thumbnailValues[identifier] { return thumbnail }
        guard deferredThumbnailIdentifiers.contains(identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            thumbnailContinuations[identifier, default: []].append(continuation)
        }
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        availabilityCalls[identifier, default: 0] += 1
        if let value = availabilityValues[identifier] { return value }
        guard deferredAvailabilityIdentifiers.contains(identifier) else { return .unknown }
        return await withCheckedContinuation { continuation in
            availabilityContinuations[identifier, default: []].append(continuation)
        }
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
        continuations.forEach { $0.resume(returning: videoValues) }
    }

    func replaceVideos(_ videos: [PhotoLibraryVideo]) {
        videoValues = PhotoLibraryVideo.sorted(videos)
        changeContinuation.yield()
    }

    func thumbnailRequestCount(identifier: String) -> Int {
        thumbnailCalls[identifier, default: 0]
    }

    func availabilityRequestCount(identifier: String) -> Int {
        availabilityCalls[identifier, default: 0]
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

    func submit(_ identifier: String, _ thumbnail: Data?) async -> UUID {
        count += 1
        submissions.append(AlbumPickerSubmission(identifier: identifier, thumbnail: thumbnail))
        try? await Task.sleep(for: .milliseconds(50))
        return UUID()
    }

    func fail() throws -> UUID {
        count += 1
        throw AlbumPickerSubmissionError.failed
    }
}

private struct AlbumPickerSubmission: Equatable {
    let identifier: String
    let thumbnail: Data?
}

private enum AlbumPickerSubmissionError: Error {
    case failed
}
