import Foundation
import Photos
import XCTest
@testable import Mavio

final class PhotoLibraryVideoServiceTests: XCTestCase {
    func testSortUsesDateDescendingThenIdentifierAndMissingDatesLast() {
        let date = Date(timeIntervalSince1970: 100)
        let values = [
            PhotoLibraryVideo(id: "z", creationDate: nil, duration: 1),
            PhotoLibraryVideo(id: "b", creationDate: date, duration: 1),
            PhotoLibraryVideo(id: "a", creationDate: date, duration: 1),
            PhotoLibraryVideo(id: "c", creationDate: date.addingTimeInterval(1), duration: 1)
        ]

        XCTAssertEqual(PhotoLibraryVideo.sorted(values).map(\.id), ["c", "a", "b", "z"])
    }

    func testCloudMarkerOnlyShowsForPositiveNetworkRequirement() {
        XCTAssertTrue(PhotoLibraryAvailability.networkRequired.showsCloudMarker)
        XCTAssertFalse(PhotoLibraryAvailability.local.showsCloudMarker)
        XCTAssertFalse(PhotoLibraryAvailability.unknown.showsCloudMarker)
    }

    func testDurationFloorsToApprovedFormats() {
        XCTAssertEqual(AlbumDurationFormatter.string(seconds: 65.9), "1:05")
        XCTAssertEqual(AlbumDurationFormatter.string(seconds: 3_661.9), "1:01:01")
    }

    func testAuthorizationMapsAuthorizedAndLimitedAsUsableValues() async {
        XCTAssertEqual(PhotoLibraryAuthorization(.authorized), .authorized)
        XCTAssertEqual(PhotoLibraryAuthorization(.limited), .limited)

        let authorized = FakePhotoLibraryVideoService(authorization: .authorized)
        let limited = FakePhotoLibraryVideoService(authorization: .limited)
        let authorizedValue = await authorized.authorization()
        let limitedValue = await limited.authorization()

        XCTAssertEqual(authorizedValue, .authorized)
        XCTAssertEqual(limitedValue, .limited)
    }

    func testAuthorizationMapsDeniedAndRestrictedToDenied() {
        XCTAssertEqual(PhotoLibraryAuthorization(.denied), .denied)
        XCTAssertEqual(PhotoLibraryAuthorization(.restricted), .denied)
    }

    func testChangeRefetchAppliesStableOrderingAfterInsertAndDelete() async throws {
        let date = Date(timeIntervalSince1970: 100)
        let service = FakePhotoLibraryVideoService(
            videos: [PhotoLibraryVideo(id: "b", creationDate: date, duration: 1)]
        )
        var events = service.changes().makeAsyncIterator()

        await service.replaceVideos([
            PhotoLibraryVideo(id: "c", creationDate: date.addingTimeInterval(1), duration: 1),
            PhotoLibraryVideo(id: "a", creationDate: date, duration: 1)
        ])
        _ = await events.next()
        let videos = try await service.videos()

        XCTAssertEqual(videos.map(\.id), ["c", "a"])
    }

    func testSelectedAssetRemovalIsObservableAtServiceEventBoundary() async throws {
        let selectedID = "selected"
        let service = FakePhotoLibraryVideoService(
            videos: [PhotoLibraryVideo(id: selectedID, creationDate: nil, duration: 1)]
        )
        var events = service.changes().makeAsyncIterator()

        await service.replaceVideos([])
        _ = await events.next()
        let remainingIDs = try await service.videos().map(\.id)

        XCTAssertFalse(remainingIDs.contains(selectedID))
    }
}

private actor FakePhotoLibraryVideoService: PhotoLibraryVideoServing {
    private var authorizationValue: PhotoLibraryAuthorization
    private var videoValues: [PhotoLibraryVideo]
    private nonisolated let eventStream: AsyncStream<Void>
    private nonisolated let eventContinuation: AsyncStream<Void>.Continuation

    init(
        authorization: PhotoLibraryAuthorization = .authorized,
        videos: [PhotoLibraryVideo] = []
    ) {
        authorizationValue = authorization
        videoValues = PhotoLibraryVideo.sorted(videos)
        (eventStream, eventContinuation) = AsyncStream.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
    }

    func authorization() async -> PhotoLibraryAuthorization {
        authorizationValue
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        authorizationValue
    }

    func videos() async throws -> [PhotoLibraryVideo] {
        videoValues
    }

    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? {
        nil
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        .unknown
    }

    nonisolated func changes() -> AsyncStream<Void> {
        eventStream
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {}

    func replaceVideos(_ videos: [PhotoLibraryVideo]) {
        videoValues = PhotoLibraryVideo.sorted(videos)
        eventContinuation.yield()
    }
}
