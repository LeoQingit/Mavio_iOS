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

    func testDestinationTransactionSetupFailurePreservesExistingDestination() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("video.mov")
        let original = Data("original".utf8)
        try original.write(to: destination)

        XCTAssertThrowsError(
            try PhotoLibraryDestinationTransaction(
                destinationURL: destination,
                openStagingFile: { _ in throw TransferTestError.setup }
            )
        ) { error in
            XCTAssertEqual(error as? TransferTestError, .setup)
        }

        XCTAssertEqual(try Data(contentsOf: destination), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["video.mov"])
    }

    func testDestinationTransactionRollbackPreservesExistingDestinationAndRemovesStaging() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("video.mov")
        let original = Data("original".utf8)
        try original.write(to: destination)
        let transaction = try PhotoLibraryDestinationTransaction(destinationURL: destination)
        let stagingURL = transaction.stagingURL
        try transaction.write(Data("replacement".utf8))

        transaction.rollback()

        XCTAssertEqual(try Data(contentsOf: destination), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.path))
    }

    func testDestinationTransactionCommitReplacesExistingDestinationAndRemovesStaging() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("video.mov")
        let replacement = Data("replacement".utf8)
        try Data("original".utf8).write(to: destination)
        let transaction = try PhotoLibraryDestinationTransaction(destinationURL: destination)
        let stagingURL = transaction.stagingURL
        try transaction.write(replacement)

        try transaction.commit()

        XCTAssertEqual(try Data(contentsOf: destination), replacement)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.path))
    }

    func testDestinationTransactionCommitFailurePreservesExistingDestinationAndRemovesStaging() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("video.mov")
        let original = Data("original".utf8)
        try original.write(to: destination)
        let transaction = try PhotoLibraryDestinationTransaction(
            destinationURL: destination,
            commitStagingFile: { _, _ in throw TransferTestError.commit }
        )
        let stagingURL = transaction.stagingURL
        try transaction.write(Data("replacement".utf8))

        XCTAssertThrowsError(try transaction.commit()) { error in
            XCTAssertEqual(error as? TransferTestError, .commit)
        }

        XCTAssertEqual(try Data(contentsOf: destination), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.path))
    }

    func testProgressDeliveryIsOrderedAndDrainedBeforeFinishReturns() async throws {
        let recorder = ProgressRecorder()
        let delivery = PhotoLibraryProgressDelivery { value in
            await recorder.record(value)
        }
        delivery.accept(0.1)
        delivery.accept(nil)
        delivery.accept(0.2)

        await delivery.finish()
        let valuesAtReturn = await recorder.values
        delivery.accept(0.3)
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(valuesAtReturn, [0.1, nil, 0.2])
        let finalValues = await recorder.values
        XCTAssertEqual(finalValues, valuesAtReturn)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private enum TransferTestError: Error, Equatable {
    case setup
    case commit
}

private actor ProgressRecorder {
    private(set) var values: [Double?] = []

    func record(_ value: Double?) async {
        if value == 0.1 {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        values.append(value)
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
