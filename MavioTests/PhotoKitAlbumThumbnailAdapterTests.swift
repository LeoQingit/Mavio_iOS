import Photos
import UIKit
import XCTest
@testable import Mavio

final class PhotoKitAlbumThumbnailAdapterTests: XCTestCase {
    func testRetainedAssetRegistryReturnsStartedAssetsOnceAndRemoveAllClearsState() {
        var registry = AlbumThumbnailRetainedAssetRegistry<String>()
        let requestedTarget = CGSize(width: 359.2, height: 359.2)
        let normalizedTarget = CGSize(width: 360, height: 360)

        registry.record(
            "original-asset",
            identifier: "asset-1",
            targetPixelSize: requestedTarget
        )

        XCTAssertEqual(
            registry.take(
                identifiers: ["asset-1", "asset-1"],
                targetPixelSize: normalizedTarget
            ),
            ["original-asset", "original-asset"]
        )
        XCTAssertTrue(registry.take(
            identifiers: ["asset-1"],
            targetPixelSize: normalizedTarget
        ).isEmpty)

        registry.record(
            "asset-to-clear",
            identifier: "asset-2",
            targetPixelSize: normalizedTarget
        )
        registry.removeAll()

        XCTAssertTrue(registry.take(
            identifiers: ["asset-2"],
            targetPixelSize: normalizedTarget
        ).isEmpty)
        registry.record(
            "invalid-asset",
            identifier: "",
            targetPixelSize: normalizedTarget
        )
        XCTAssertTrue(registry.take(
            identifiers: [""],
            targetPixelSize: normalizedTarget
        ).isEmpty)
    }

    @MainActor
    func testJPEGEncoderPreservesOrderAndRunsOffMainThread() async {
        let image = UIGraphicsImageRenderer(
            size: CGSize(width: 2, height: 2)
        ).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        let encoder = AlbumThumbnailJPEGResultEncoder()
        let received = expectation(description: "JPEG callbacks")
        received.expectedFulfillmentCount = 2
        let results = AlbumThumbnailJPEGResultBox(expectation: received)

        encoder.submit(
            image: image,
            isDegraded: true,
            isCancelled: false,
            hasError: false,
            result: { results.record($0) }
        )
        encoder.submit(
            image: image,
            isDegraded: false,
            isCancelled: false,
            hasError: false,
            result: { results.record($0) }
        )

        await fulfillment(of: [received], timeout: 2)
        XCTAssertEqual(
            results.entries,
            [
                .init(isDegraded: true, isMainThread: false, hasData: true),
                .init(isDegraded: false, isMainThread: false, hasData: true)
            ]
        )
    }

    func testProductionLoaderCanBeConstructedWithoutStartingPhotoKitWork() async {
        let loader: any AlbumThumbnailLoading = AlbumThumbnailLoader()
        let cached = await loader.bestAvailableData(
            for: "missing",
            targetPixelSize: CGSize(width: 360, height: 360)
        )
        XCTAssertNil(cached)
    }

    func testGridConfigurationIsAsyncOpportunisticFastCurrentNetworkEnabledAspectFill() {
        let options = AlbumThumbnailRequestPolicy.makeOptions()

        XCTAssertFalse(options.isSynchronous)
        XCTAssertEqual(options.deliveryMode, .opportunistic)
        XCTAssertEqual(options.resizeMode, .fast)
        XCTAssertEqual(options.version, .current)
        XCTAssertTrue(options.isNetworkAccessAllowed)
        XCTAssertEqual(AlbumThumbnailRequestPolicy.contentMode, .aspectFill)
        XCTAssertEqual(AlbumThumbnailRequestPolicy.jpegCompressionQuality, 0.9)
    }
}

private final class AlbumThumbnailJPEGResultBox: @unchecked Sendable {
    struct Entry: Equatable {
        let isDegraded: Bool
        let isMainThread: Bool
        let hasData: Bool
    }

    private let lock = NSLock()
    private let expectation: XCTestExpectation
    private var storedEntries: [Entry] = []

    init(expectation: XCTestExpectation) {
        self.expectation = expectation
    }

    var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return storedEntries
    }

    func record(_ result: AlbumThumbnailPhotoKitResult) {
        lock.lock()
        storedEntries.append(Entry(
            isDegraded: result.isDegraded,
            isMainThread: Thread.isMainThread,
            hasData: result.data != nil
        ))
        lock.unlock()
        expectation.fulfill()
    }
}
