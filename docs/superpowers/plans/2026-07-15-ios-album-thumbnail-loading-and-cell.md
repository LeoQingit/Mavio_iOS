# iOS Album Thumbnail Loading and Stable Cell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace eager full-library cover work with mounted-Cell progressive PhotoKit loading and rolling preheat, while fixing the Album Cell to a stable square whose selection overlay never depends on thumbnail geometry.

**Architecture:** One actor-backed AlbumThumbnailLoader owns direct request fan-out, cancellation, deterministic byte-cost caching, and rolling preheat through an injected PhotoKit adapter. AlbumPickerModel owns the single loader instance and viewport registrations; AlbumVideoCell owns only mounted display/load state and uses a fixed square presentation primitive.

**Tech Stack:** Swift 5 language mode, SwiftUI, Observation, PhotoKit, UIKit, Swift concurrency actors, AsyncStream, XCTest, iOS 17+, Xcode file-system-synchronized groups.

## Global Constraints

- Work only in /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens-next-fix on branch codex/ui-design-tokens-next-fix.
- The authority is docs/superpowers/specs/2026-07-15-ios-album-thumbnail-loading-design.md.
- Do not add dependencies or edit Mavio.xcodeproj/project.pbxproj; synchronized groups automatically include new Swift files.
- Metadata may enumerate the complete authorized video library, but that completion must start zero all-library thumbnail or availability loops.
- A direct thumbnail request exists only for a mounted Cell; each Cell receives preview/final updates independently.
- Use asynchronous PhotoKit requests with opportunistic delivery, fast resize, current version, network enabled, Aspect Fill, and JPEG quality 0.9.
- Normalize the request target to ceil(cellPointSide * displayScale) square pixels; direct requests and preheat must use the same target and options.
- Preheat exactly one calculated viewport before and after the mounted range and apply only ordered start/stop deltas.
- Bound encoded thumbnail cache cost to exactly 48 * 1024 * 1024 bytes; final data must never be downgraded by preview data.
- Availability is mounted-Cell-only, network-disabled, lower priority than thumbnail scheduling, and cancelled on unmount/rekey.
- The Cell, thumbnail layer, and Button hit region are fixed side by side; selection is 24 by 24 points with 6-point top/trailing insets.
- Remove the page-wide selection animation. Only upload-button opacity and selection-indicator opacity may use the existing 0.20-second ease-in-out animation.
- Thumbnail loading may call requestImage only. Full source acquisition remains in the Upload preparation path.
- Do not add an Upload spinner, toast, Alert, intermediate page, or new persistence behavior.
- Before each commit, inspect git diff --cached and stage only files named by that task.
- Baseline full-suite state before implementation is 435 passed, 2 pre-existing NetworkWiringTests failures, and 1 skipped; focused Album/PhotoKit suites must be fully green and the final suite must introduce no new failure.

---

## File Map

**Create**

- Mavio/Features/Analysis/AlbumThumbnailLoader.swift: public Album thumbnail interface, target/key normalization, loader actor, deterministic cache, direct request state, preheat, invalidation, and reset.
- Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift: thin production PHCachingImageManager adapter and exact request options.
- Mavio/Features/Analysis/AlbumVideoCell.swift: mounted request lifecycle and fixed square presentation.
- MavioTests/AlbumThumbnailLoaderTests.swift: deterministic direct/cache/preheat/lifecycle tests.
- MavioTests/PhotoKitAlbumThumbnailAdapterTests.swift: exact PhotoKit option contract tests.
- MavioTests/AlbumVideoCellTests.swift: mounted lifecycle and rendered layout tests.

**Modify**

- Mavio/Features/Analysis/PhotoLibraryVideoService.swift: remove grid thumbnail API/implementation while retaining authorization, metadata, availability, changes, and source transfer.
- Mavio/Features/Analysis/AlbumPickerModel.swift: own the shared loader, remove all-library thumbnail/availability state, coordinate registrations/preheat, invalidate removed assets, and query selected cached data.
- Mavio/Features/Analysis/VideoPickerView.swift: create dependencies once, report grid metrics, host AlbumVideoCell, forward teardown/memory warnings, and localize animation.
- MavioTests/AlbumPickerModelTests.swift: replace model-owned cache tests with loader ownership, invalidation, viewport, token, teardown, and submit-query tests.
- MavioTests/MavioUITests.swift: retain Album metric assertions and add the exact selection insets if missing.

## Shared Test Command

Use this simulator for every focused RED/GREEN cycle:

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO
~~~

When a task lists test selectors, append each selector as:

~~~bash
-only-testing:MavioTests/TestClass/testMethod
~~~

---

### Task 1: Lock the Thumbnail Interfaces and PhotoKit Request Policy

**Files:**

- Create: Mavio/Features/Analysis/AlbumThumbnailLoader.swift
- Create: Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift
- Create: MavioTests/AlbumThumbnailLoaderTests.swift
- Create: MavioTests/PhotoKitAlbumThumbnailAdapterTests.swift

**Interfaces:**

- Produces: AlbumThumbnailQuality, AlbumThumbnailUpdate, AlbumThumbnailViewport, AlbumThumbnailKey, AlbumThumbnailTarget.pixelSize(cellPointSide:displayScale:), AlbumThumbnailLoading, AlbumThumbnailPhotoKitResult, AlbumThumbnailPhotoKitAdapting, and AlbumThumbnailRequestPolicy.
- Consumes: CoreGraphics CGSize, Foundation Data, Photos request option types.

- [ ] **Step 1: Add failing target-normalization and request-policy tests**

~~~swift
import CoreGraphics
import XCTest
@testable import Mavio

final class AlbumThumbnailLoaderTests: XCTestCase {
    func testTargetUsesCeiledPointSideTimesDisplayScale() {
        XCTAssertEqual(
            AlbumThumbnailTarget.pixelSize(cellPointSide: 119.2, displayScale: 3),
            CGSize(width: 358, height: 358)
        )
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 0, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: .infinity, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 120, displayScale: 0))
    }

    func testKeyUsesTheExactNormalizedPixelSize() throws {
        let key = try XCTUnwrap(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: 358, height: 358)
            )
        )
        XCTAssertEqual(key.identifier, "asset")
        XCTAssertEqual(key.targetPixelSize, CGSize(width: 358, height: 358))
    }
}
~~~

~~~swift
import Photos
import XCTest
@testable import Mavio

final class PhotoKitAlbumThumbnailAdapterTests: XCTestCase {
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
~~~

- [ ] **Step 2: Run the two tests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testTargetUsesCeiledPointSideTimesDisplayScale \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testKeyUsesTheExactNormalizedPixelSize \
  -only-testing:MavioTests/PhotoKitAlbumThumbnailAdapterTests/testGridConfigurationIsAsyncOpportunisticFastCurrentNetworkEnabledAspectFill \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because AlbumThumbnailTarget, AlbumThumbnailKey, and AlbumThumbnailRequestPolicy do not exist.

- [ ] **Step 3: Add the exact external loader values and target normalization**

Create Mavio/Features/Analysis/AlbumThumbnailLoader.swift:

~~~swift
import CoreGraphics
import Foundation

enum AlbumThumbnailQuality: Sendable, Equatable {
    case preview
    case final
}

struct AlbumThumbnailUpdate: Sendable, Equatable {
    let data: Data
    let quality: AlbumThumbnailQuality
}

struct AlbumThumbnailViewport: Sendable, Equatable {
    let orderedIdentifiers: [String]
    let visibleRange: Range<Int>
    let itemsPerViewport: Int
    let targetPixelSize: CGSize
}

struct AlbumThumbnailKey: Hashable, Sendable {
    let identifier: String
    let pixelWidth: Int
    let pixelHeight: Int

    init?(identifier: String, targetPixelSize: CGSize) {
        guard
            !identifier.isEmpty,
            targetPixelSize.width.isFinite,
            targetPixelSize.height.isFinite,
            targetPixelSize.width > 0,
            targetPixelSize.height > 0
        else {
            return nil
        }
        self.identifier = identifier
        pixelWidth = Int(targetPixelSize.width.rounded(.up))
        pixelHeight = Int(targetPixelSize.height.rounded(.up))
    }

    var targetPixelSize: CGSize {
        CGSize(width: pixelWidth, height: pixelHeight)
    }
}

enum AlbumThumbnailTarget {
    static func pixelSize(cellPointSide: CGFloat, displayScale: CGFloat) -> CGSize? {
        guard
            cellPointSide.isFinite,
            displayScale.isFinite,
            cellPointSide > 0,
            displayScale > 0
        else {
            return nil
        }
        let side = ceil(cellPointSide * displayScale)
        return CGSize(width: side, height: side)
    }
}

protocol AlbumThumbnailLoading: Sendable {
    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> AsyncStream<AlbumThumbnailUpdate>

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data?

    func invalidate(_ identifiers: Set<String>) async
    func handleMemoryWarning() async
    func reset() async
}
~~~

- [ ] **Step 4: Add the internal adapter seam and exact option factory**

Create Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift:

~~~swift
import CoreGraphics
import Foundation
import Photos
import UIKit

struct AlbumThumbnailPhotoKitResult: Sendable, Equatable {
    let data: Data?
    let isDegraded: Bool
    let isCancelled: Bool
    let hasError: Bool
}

protocol AlbumThumbnailPhotoKitAdapting: Sendable {
    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) async -> Int32?

    func cancelImageRequest(_ requestID: Int32) async

    func startCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async

    func stopCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async

    func stopCachingImagesForAllAssets() async
}

enum AlbumThumbnailRequestPolicy {
    static let contentMode: PHImageContentMode = .aspectFill
    static let jpegCompressionQuality: CGFloat = 0.9

    static func makeOptions() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.version = .current
        options.isNetworkAccessAllowed = true
        return options
    }
}
~~~

- [ ] **Step 5: Run the focused tests and verify GREEN**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testTargetUsesCeiledPointSideTimesDisplayScale \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testKeyUsesTheExactNormalizedPixelSize \
  -only-testing:MavioTests/PhotoKitAlbumThumbnailAdapterTests/testGridConfigurationIsAsyncOpportunisticFastCurrentNetworkEnabledAspectFill \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all three selected tests pass.

- [ ] **Step 6: Commit the interface contract**

~~~bash
git add Mavio/Features/Analysis/AlbumThumbnailLoader.swift \
  Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift \
  MavioTests/AlbumThumbnailLoaderTests.swift \
  MavioTests/PhotoKitAlbumThumbnailAdapterTests.swift
git diff --cached --check
git commit -m "feat(ios): define album thumbnail loading seam"
~~~

---

### Task 2: Implement Progressive Direct Requests, Fan-Out, and Cancellation

**Files:**

- Modify: Mavio/Features/Analysis/AlbumThumbnailLoader.swift
- Modify: MavioTests/AlbumThumbnailLoaderTests.swift

**Interfaces:**

- Consumes: AlbumThumbnailPhotoKitAdapting from Task 1.
- Produces: AlbumThumbnailLoader.init(adapter:), updates(for:targetPixelSize:), and bestAvailableData(for:targetPixelSize:) with preview/final fan-out and exact subscriber cancellation.

- [ ] **Step 1: Add the direct-request RED tests**

Add these tests to AlbumThumbnailLoaderTests:

~~~swift
func testDoesNotRequestBeforeSubscription() async {
    let adapter = ThumbnailAdapterProbe()
    _ = AlbumThumbnailLoader(adapter: adapter)

    let requestCount = await adapter.requestCount
    XCTAssertEqual(requestCount, 0)
}

func testDeliversDegradedPreviewThenTerminalFinal() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let stream = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    var iterator = stream.makeAsyncIterator()
    try await adapter.waitForRequests(1)

    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([1]), isDegraded: true, isCancelled: false, hasError: false)
    )
    let preview = await iterator.next()
    XCTAssertEqual(preview, AlbumThumbnailUpdate(data: Data([1]), quality: .preview))

    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([2]), isDegraded: false, isCancelled: false, hasError: false)
    )
    let final = await iterator.next()
    XCTAssertEqual(final, AlbumThumbnailUpdate(data: Data([2]), quality: .final))
    let terminal = await iterator.next()
    XCTAssertNil(terminal)
}

func testCachedPreviewIsImmediateWhileSharedFinalWorkContinues() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    var first = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(
            data: Data([1]),
            isDegraded: true,
            isCancelled: false,
            hasError: false
        )
    )
    _ = await first.next()

    var second = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    let immediate = await second.next()
    let requestCount = await adapter.requestCount
    XCTAssertEqual(immediate, .init(data: Data([1]), quality: .preview))
    XCTAssertEqual(requestCount, 1)

    await adapter.emit(
        requestID: 1,
        result: .init(
            data: Data([2]),
            isDegraded: false,
            isCancelled: false,
            hasError: false
        )
    )
    let final = await second.next()
    XCTAssertEqual(final, .init(data: Data([2]), quality: .final))
}

func testDifferentKeysDeliverIndependentPreviews() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    var first = await loader.updates(
        for: "first",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    var second = await loader.updates(
        for: "second",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    try await adapter.waitForRequests(2)

    await adapter.emit(
        requestID: 1,
        result: .init(
            data: Data([1]),
            isDegraded: true,
            isCancelled: false,
            hasError: false
        )
    )
    await adapter.emit(
        requestID: 2,
        result: .init(
            data: Data([2]),
            isDegraded: true,
            isCancelled: false,
            hasError: false
        )
    )

    let firstPreview = await first.next()
    let secondPreview = await second.next()
    let requestCount = await adapter.requestCount
    XCTAssertEqual(firstPreview, .init(data: Data([1]), quality: .preview))
    XCTAssertEqual(secondPreview, .init(data: Data([2]), quality: .preview))
    XCTAssertEqual(requestCount, 2)
}

func testSameKeySharesOneRequestAndOneCancellationDoesNotStopTheOther() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let first = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let second = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let firstTask = Task { for await _ in first {} }
    let secondTask = Task { for await _ in second {} }
    try await adapter.waitForRequests(1)

    firstTask.cancel()
    _ = await firstTask.result
    let cancellationsAfterFirst = await adapter.cancelledRequestIDs
    XCTAssertEqual(cancellationsAfterFirst, [])

    secondTask.cancel()
    _ = await secondTask.result
    try await adapter.waitForCancellations(1)
    let cancellationsAfterSecond = await adapter.cancelledRequestIDs
    XCTAssertEqual(cancellationsAfterSecond, [1])
}

func testCancellationBeforeRequestIDReturnsCancelsTheLateInstalledID() async throws {
    let adapter = ThumbnailAdapterProbe(delaysRequestIDs: true)
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let stream = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let consumer = Task { for await _ in stream {} }
    try await adapter.waitForRequests(1)

    consumer.cancel()
    _ = await consumer.result
    await adapter.releaseRequestIDs()
    try await adapter.waitForCancellations(1)

    let cancelledRequestIDs = await adapter.cancelledRequestIDs
    XCTAssertEqual(cancelledRequestIDs, [1])
}

func testLateCallbackCannotReachReplacementStream() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let old = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let oldTask = Task { for await _ in old {} }
    try await adapter.waitForRequests(1)
    oldTask.cancel()
    _ = await oldTask.result

    let replacement = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    var iterator = replacement.makeAsyncIterator()
    try await adapter.waitForRequests(2)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([9]), isDegraded: false, isCancelled: false, hasError: false)
    )
    await adapter.emit(
        requestID: 2,
        result: .init(data: Data([2]), isDegraded: false, isCancelled: false, hasError: false)
    )

    let replacementUpdate = await iterator.next()
    XCTAssertEqual(replacementUpdate?.data, Data([2]))
}
~~~

Add this focused fake to the bottom of the test file:

~~~swift
private actor ThumbnailAdapterProbe: AlbumThumbnailPhotoKitAdapting {
    private struct Request {
        let identifier: String
        let targetPixelSize: CGSize
        let callback: @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    }

    private var nextRequestID: Int32 = 1
    private var requests: [Int32: Request] = [:]
    private var requestWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var cancellationWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var delayedIDContinuations: [CheckedContinuation<Void, Never>] = []
    private let delaysRequestIDs: Bool
    private(set) var cancelledRequestIDs: [Int32] = []
    private(set) var starts: [ThumbnailCacheCall] = []
    private(set) var stops: [ThumbnailCacheCall] = []
    private(set) var stopAllCount = 0

    init(delaysRequestIDs: Bool = false) {
        self.delaysRequestIDs = delaysRequestIDs
    }

    var requestCount: Int { requests.count }

    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) async -> Int32? {
        let requestID = nextRequestID
        nextRequestID += 1
        requests[requestID] = Request(
            identifier: identifier,
            targetPixelSize: targetPixelSize,
            callback: result
        )
        resumeRequestWaiters()
        if delaysRequestIDs {
            await withCheckedContinuation { delayedIDContinuations.append($0) }
        }
        return requestID
    }

    func cancelImageRequest(_ requestID: Int32) {
        cancelledRequestIDs.append(requestID)
        resumeCancellationWaiters()
    }

    func startCachingImages(identifiers: [String], targetPixelSize: CGSize) {
        starts.append(.init(identifiers: identifiers, targetPixelSize: targetPixelSize))
    }

    func stopCachingImages(identifiers: [String], targetPixelSize: CGSize) {
        stops.append(.init(identifiers: identifiers, targetPixelSize: targetPixelSize))
    }

    func stopCachingImagesForAllAssets() {
        stopAllCount += 1
    }

    func emit(requestID: Int32, result: AlbumThumbnailPhotoKitResult) {
        requests[requestID]?.callback(result)
    }

    func releaseRequestIDs() {
        let continuations = delayedIDContinuations
        delayedIDContinuations.removeAll()
        continuations.forEach { $0.resume() }
    }

    func waitForRequests(_ count: Int) async {
        guard requests.count < count else { return }
        await withCheckedContinuation { requestWaiters.append((count, $0)) }
    }

    func waitForCancellations(_ count: Int) async {
        guard cancelledRequestIDs.count < count else { return }
        await withCheckedContinuation { cancellationWaiters.append((count, $0)) }
    }

    private func resumeRequestWaiters() {
        let ready = requestWaiters.filter { $0.0 <= requests.count }
        requestWaiters.removeAll { $0.0 <= requests.count }
        ready.forEach { $0.1.resume() }
    }

    private func resumeCancellationWaiters() {
        let ready = cancellationWaiters.filter { $0.0 <= cancelledRequestIDs.count }
        cancellationWaiters.removeAll { $0.0 <= cancelledRequestIDs.count }
        ready.forEach { $0.1.resume() }
    }
}

private struct ThumbnailCacheCall: Equatable, Sendable {
    let identifiers: [String]
    let targetPixelSize: CGSize
}
~~~

- [ ] **Step 2: Run the direct-request tests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testDoesNotRequestBeforeSubscription \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testDeliversDegradedPreviewThenTerminalFinal \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testCachedPreviewIsImmediateWhileSharedFinalWorkContinues \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testDifferentKeysDeliverIndependentPreviews \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testSameKeySharesOneRequestAndOneCancellationDoesNotStopTheOther \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testCancellationBeforeRequestIDReturnsCancelsTheLateInstalledID \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests/testLateCallbackCannotReachReplacementStream \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because AlbumThumbnailLoader does not exist.

- [ ] **Step 3: Implement the direct request actor**

Append this actor to AlbumThumbnailLoader.swift:

~~~swift
actor AlbumThumbnailLoader {
    private struct ActiveRequest {
        let token: UUID
        var requestID: Int32?
        var subscribers: [UUID: AsyncStream<AlbumThumbnailUpdate>.Continuation]
    }

    private let adapter: any AlbumThumbnailPhotoKitAdapting
    private var requests: [AlbumThumbnailKey: ActiveRequest] = [:]
    private var cachedUpdates: [AlbumThumbnailKey: AlbumThumbnailUpdate] = [:]

    init(adapter: any AlbumThumbnailPhotoKitAdapting) {
        self.adapter = adapter
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else {
            return AsyncStream { $0.finish() }
        }

        let subscriberID = UUID()
        let pair = AsyncStream.makeStream(
            of: AlbumThumbnailUpdate.self,
            bufferingPolicy: .bufferingNewest(2)
        )
        pair.continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(subscriberID, key: key) }
        }

        if let cached = cachedUpdates[key] {
            pair.continuation.yield(cached)
            if cached.quality == .final {
                pair.continuation.finish()
                return pair.stream
            }
        }

        if var active = requests[key] {
            active.subscribers[subscriberID] = pair.continuation
            requests[key] = active
            return pair.stream
        }

        let token = UUID()
        requests[key] = ActiveRequest(
            token: token,
            requestID: nil,
            subscribers: [subscriberID: pair.continuation]
        )
        startRequest(key: key, token: token)
        return pair.stream
    }

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> Data? {
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else {
            return nil
        }
        return cachedUpdates[key]?.data
    }

    private func startRequest(key: AlbumThumbnailKey, token: UUID) {
        let adapter = adapter
        Task { [weak self, adapter] in
            let requestID = await adapter.requestImage(
                identifier: key.identifier,
                targetPixelSize: key.targetPixelSize
            ) { [weak self] result in
                Task { await self?.receive(result, key: key, token: token) }
            }
            await self?.installRequestID(requestID, key: key, token: token)
        }
    }

    private func installRequestID(
        _ requestID: Int32?,
        key: AlbumThumbnailKey,
        token: UUID
    ) async {
        guard let requestID else {
            finishRequest(key: key, token: token)
            return
        }
        guard var active = requests[key], active.token == token else {
            await adapter.cancelImageRequest(requestID)
            return
        }
        active.requestID = requestID
        requests[key] = active
    }

    private func receive(
        _ result: AlbumThumbnailPhotoKitResult,
        key: AlbumThumbnailKey,
        token: UUID
    ) {
        guard let active = requests[key], active.token == token else { return }

        if result.isCancelled || result.hasError {
            finishRequest(key: key, token: token)
            return
        }

        guard let data = result.data else {
            if !result.isDegraded {
                finishRequest(key: key, token: token)
            }
            return
        }

        let update = AlbumThumbnailUpdate(
            data: data,
            quality: result.isDegraded ? .preview : .final
        )
        if cachedUpdates[key]?.quality != .final || update.quality == .final {
            cachedUpdates[key] = update
        }
        active.subscribers.values.forEach { $0.yield(update) }
        if update.quality == .final {
            finishRequest(key: key, token: token)
        }
    }

    private func finishRequest(key: AlbumThumbnailKey, token: UUID) {
        guard let active = requests[key], active.token == token else { return }
        requests[key] = nil
        active.subscribers.values.forEach { $0.finish() }
    }

    private func removeSubscriber(_ subscriberID: UUID, key: AlbumThumbnailKey) async {
        guard var active = requests[key] else { return }
        active.subscribers[subscriberID] = nil
        guard active.subscribers.isEmpty else {
            requests[key] = active
            return
        }
        requests[key] = nil
        if let requestID = active.requestID {
            await adapter.cancelImageRequest(requestID)
        }
    }
}
~~~

- [ ] **Step 4: Add terminal-failure regression tests**

Add these complete methods to `AlbumThumbnailLoaderTests`:

~~~swift
func testFailureAfterPreviewRetainsPreview() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let stream = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    var iterator = stream.makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([1]), isDegraded: true, isCancelled: false, hasError: false)
    )
    _ = await iterator.next()
    await adapter.emit(
        requestID: 1,
        result: .init(data: nil, isDegraded: false, isCancelled: false, hasError: true)
    )

    let terminal = await iterator.next()
    let retained = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertNil(terminal)
    XCTAssertEqual(retained, Data([1]))
}

func testFailureWithoutOutputLeavesNoCachedData() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let stream = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    var iterator = stream.makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: nil, isDegraded: false, isCancelled: false, hasError: true)
    )

    let terminal = await iterator.next()
    let cached = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertNil(terminal)
    XCTAssertNil(cached)
}
~~~

- [ ] **Step 5: Run the complete direct-request suite**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: every direct-request, cancellation-race, stale-callback, and failure test passes.

- [ ] **Step 6: Commit the progressive direct loader**

~~~bash
git add Mavio/Features/Analysis/AlbumThumbnailLoader.swift \
  MavioTests/AlbumThumbnailLoaderTests.swift
git diff --cached --check
git commit -m "feat(ios): load album thumbnails progressively"
~~~

---

### Task 3: Add the 48 MiB Cache, Rolling Preheat, Invalidation, and Reset

**Files:**

- Modify: Mavio/Features/Analysis/AlbumThumbnailLoader.swift
- Modify: MavioTests/AlbumThumbnailLoaderTests.swift

**Interfaces:**

- Consumes: direct request actor from Task 2.
- Produces: AlbumThumbnailLoader conformance to AlbumThumbnailLoading, deterministic LRU cost control, updatePreheat, invalidate, handleMemoryWarning, and reset.

- [ ] **Step 1: Add cache and preheat RED tests**

Add tests with these exact assertions:

~~~swift
func testCachedFinalReturnsWithoutAnotherPhotoKitRequest() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    var first = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([2]), isDegraded: false, isCancelled: false, hasError: false)
    )
    _ = await first.next()

    var cached = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    let cachedFinal = await cached.next()
    let cachedTerminal = await cached.next()
    let requestCount = await adapter.requestCount
    XCTAssertEqual(cachedFinal?.quality, .final)
    XCTAssertNil(cachedTerminal)
    XCTAssertEqual(requestCount, 1)
}

func testCostLimitEvictsTheLeastRecentlyUsedPayload() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter, cacheCostLimit: 3)
    XCTAssertEqual(
        AlbumThumbnailLoader.defaultCacheCostLimit,
        48 * 1024 * 1024
    )
    try await completeFinal(Data([1, 1]), id: "first", loader: loader, adapter: adapter, requestID: 1)
    try await completeFinal(Data([2, 2]), id: "second", loader: loader, adapter: adapter, requestID: 2)

    let first = await loader.bestAvailableData(
        for: "first",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let second = await loader.bestAvailableData(
        for: "second",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertNil(first)
    XCTAssertEqual(second, Data([2, 2]))
}

func testPreheatExpandsOneViewportAndSendsOnlyOrderedDeltas() async {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let ids = (0..<12).map(String.init)
    let size = CGSize(width: 360, height: 360)

    await loader.updatePreheat(.init(
        orderedIdentifiers: ids,
        visibleRange: 3..<6,
        itemsPerViewport: 3,
        targetPixelSize: size
    ))
    await loader.updatePreheat(.init(
        orderedIdentifiers: ids,
        visibleRange: 6..<9,
        itemsPerViewport: 3,
        targetPixelSize: size
    ))

    let starts = await adapter.starts
    let stops = await adapter.stops
    XCTAssertEqual(starts, [
        .init(identifiers: Array(ids[0..<9]), targetPixelSize: size),
        .init(identifiers: Array(ids[9..<12]), targetPixelSize: size)
    ])
    XCTAssertEqual(stops, [
        .init(identifiers: Array(ids[0..<3]), targetPixelSize: size)
    ])
}

func testMemoryWarningClearsCacheAndPreheatWithoutCancellingDirectRequest() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let stream = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    let consumer = Task { for await _ in stream {} }
    try await adapter.waitForRequests(1)
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["asset"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: CGSize(width: 360, height: 360)
    ))

    await loader.handleMemoryWarning()

    let stopAllCount = await adapter.stopAllCount
    let cancelledRequestIDs = await adapter.cancelledRequestIDs
    XCTAssertEqual(stopAllCount, 1)
    XCTAssertEqual(cancelledRequestIDs, [])
    consumer.cancel()
    _ = await consumer.result
}
~~~

Add the remaining lifecycle tests and helper:

~~~swift
func testFinalCannotBeDowngradedByLatePreview() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    var iterator = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([2]), isDegraded: false, isCancelled: false, hasError: false)
    )
    _ = await iterator.next()
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([1]), isDegraded: true, isCancelled: false, hasError: false)
    )

    let cached = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertEqual(cached, Data([2]))
}

func testOversizedPayloadIsDeliveredButNotCached() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter, cacheCostLimit: 1)
    var iterator = await loader.updates(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([4, 4]), isDegraded: false, isCancelled: false, hasError: false)
    )

    let delivered = await iterator.next()
    let cached = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertEqual(delivered?.data, Data([4, 4]))
    XCTAssertNil(cached)
}

func testTargetSizeChangeStopsOldStartsNewAndClearsOldSizeCache() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let oldSize = CGSize(width: 360, height: 360)
    let newSize = CGSize(width: 390, height: 390)
    try await completeFinal(
        Data([1]),
        id: "asset",
        size: oldSize,
        loader: loader,
        adapter: adapter,
        requestID: 1
    )
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["asset"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: oldSize
    ))
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["asset"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: newSize
    ))

    let starts = await adapter.starts
    let stops = await adapter.stops
    let oldCached = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: oldSize
    )
    XCTAssertEqual(starts, [
        .init(identifiers: ["asset"], targetPixelSize: oldSize),
        .init(identifiers: ["asset"], targetPixelSize: newSize)
    ])
    XCTAssertEqual(stops, [
        .init(identifiers: ["asset"], targetPixelSize: oldSize)
    ])
    XCTAssertNil(oldCached)
}

func testLateOldSizeFinalAfterTargetChangeIsDeliveredButNotRecached() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let oldSize = CGSize(width: 360, height: 360)
    let newSize = CGSize(width: 390, height: 390)
    var oldIterator = await loader.updates(
        for: "asset",
        targetPixelSize: oldSize
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)

    let newStream = await loader.updates(
        for: "asset",
        targetPixelSize: newSize
    )
    let newConsumer = Task { for await _ in newStream {} }
    try await adapter.waitForRequests(2)
    await adapter.emit(
        requestID: 1,
        result: .init(
            data: Data([1]),
            isDegraded: false,
            isCancelled: false,
            hasError: false
        )
    )

    let delivered = await oldIterator.next()
    let oldCached = await loader.bestAvailableData(
        for: "asset",
        targetPixelSize: oldSize
    )
    XCTAssertEqual(delivered?.data, Data([1]))
    XCTAssertNil(oldCached)
    newConsumer.cancel()
    _ = await newConsumer.result
}

func testNilViewportStopsCurrentRange() async {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let size = CGSize(width: 360, height: 360)
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["a", "b"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: size
    ))
    await loader.updatePreheat(nil)

    let stops = await adapter.stops
    XCTAssertEqual(stops, [
        .init(identifiers: ["a", "b"], targetPixelSize: size)
    ])
}

func testInvalidateCancelsDirectStopsMatchingPreheatAndClearsEverySize() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let size = CGSize(width: 360, height: 360)
    var iterator = await loader.updates(
        for: "asset",
        targetPixelSize: size
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await adapter.emit(
        requestID: 1,
        result: .init(data: Data([1]), isDegraded: true, isCancelled: false, hasError: false)
    )
    _ = await iterator.next()
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["asset", "keep"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: size
    ))

    await loader.invalidate(["asset"])

    let terminal = await iterator.next()
    let cancellations = await adapter.cancelledRequestIDs
    let stops = await adapter.stops
    let cached = await loader.bestAvailableData(for: "asset", targetPixelSize: size)
    XCTAssertNil(terminal)
    XCTAssertEqual(cancellations, [1])
    XCTAssertEqual(stops.last, .init(identifiers: ["asset"], targetPixelSize: size))
    XCTAssertNil(cached)
}

func testSameViewportRebuildsAfterMemoryWarning() async {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let viewport = AlbumThumbnailViewport(
        orderedIdentifiers: ["asset"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    await loader.updatePreheat(viewport)
    await loader.handleMemoryWarning()
    await loader.updatePreheat(viewport)

    let starts = await adapter.starts
    let stopAllCount = await adapter.stopAllCount
    XCTAssertEqual(starts.count, 2)
    XCTAssertEqual(starts[0], starts[1])
    XCTAssertEqual(stopAllCount, 1)
}

func testResetCancelsFinishesStopsAllAndClearsEverything() async throws {
    let adapter = ThumbnailAdapterProbe()
    let loader = AlbumThumbnailLoader(adapter: adapter)
    let size = CGSize(width: 360, height: 360)
    var iterator = await loader.updates(
        for: "asset",
        targetPixelSize: size
    ).makeAsyncIterator()
    try await adapter.waitForRequests(1)
    await loader.updatePreheat(.init(
        orderedIdentifiers: ["asset"],
        visibleRange: 0..<1,
        itemsPerViewport: 1,
        targetPixelSize: size
    ))

    await loader.reset()

    let terminal = await iterator.next()
    let cancellations = await adapter.cancelledRequestIDs
    let stopAllCount = await adapter.stopAllCount
    let cached = await loader.bestAvailableData(for: "asset", targetPixelSize: size)
    XCTAssertNil(terminal)
    XCTAssertEqual(cancellations, [1])
    XCTAssertEqual(stopAllCount, 1)
    XCTAssertNil(cached)
}

private func completeFinal(
    _ data: Data,
    id: String,
    size: CGSize = CGSize(width: 360, height: 360),
    loader: AlbumThumbnailLoader,
    adapter: ThumbnailAdapterProbe,
    requestID: Int32
) async throws {
    var iterator = await loader.updates(
        for: id,
        targetPixelSize: size
    ).makeAsyncIterator()
    try await adapter.waitForRequests(Int(requestID))
    await adapter.emit(
        requestID: requestID,
        result: .init(data: data, isDegraded: false, isCancelled: false, hasError: false)
    )
    _ = await iterator.next()
}
~~~

- [ ] **Step 2: Run AlbumThumbnailLoaderTests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails for the cacheCostLimit initializer and the lifecycle methods required by AlbumThumbnailLoading.

- [ ] **Step 3: Replace the temporary dictionary with a deterministic byte-cost LRU**

Add this private value type above `AlbumThumbnailLoader`:

~~~swift
private struct AlbumThumbnailCache {
    private struct Entry {
        var update: AlbumThumbnailUpdate
        var access: UInt64
    }

    let costLimit: Int
    private(set) var totalCost = 0
    private var clock: UInt64 = 0
    private var entries: [AlbumThumbnailKey: Entry] = [:]

    mutating func value(for key: AlbumThumbnailKey) -> AlbumThumbnailUpdate? {
        guard var entry = entries[key] else { return nil }
        clock &+= 1
        entry.access = clock
        entries[key] = entry
        return entry.update
    }

    mutating func insert(_ update: AlbumThumbnailUpdate, for key: AlbumThumbnailKey) {
        if entries[key]?.update.quality == .final, update.quality == .preview {
            return
        }
        if let old = entries.removeValue(forKey: key) {
            totalCost -= old.update.data.count
        }
        guard update.data.count <= costLimit else { return }

        clock &+= 1
        entries[key] = Entry(update: update, access: clock)
        totalCost += update.data.count

        while totalCost > costLimit, let victim = entries.min(by: {
            $0.value.access < $1.value.access
        })?.key {
            totalCost -= entries.removeValue(forKey: victim)?.update.data.count ?? 0
        }
    }

    mutating func remove(identifiers: Set<String>) {
        for key in Array(entries.keys) where identifiers.contains(key.identifier) {
            totalCost -= entries.removeValue(forKey: key)?.update.data.count ?? 0
        }
    }

    mutating func keepOnly(targetPixelSize: CGSize) {
        guard let target = AlbumThumbnailKey(
            identifier: "_target_",
            targetPixelSize: targetPixelSize
        ) else {
            removeAll()
            return
        }
        for key in Array(entries.keys)
        where key.pixelWidth != target.pixelWidth || key.pixelHeight != target.pixelHeight {
            totalCost -= entries.removeValue(forKey: key)?.update.data.count ?? 0
        }
    }

    mutating func removeAll() {
        entries.removeAll()
        totalCost = 0
    }
}
~~~

Use exactly:

~~~swift
static let defaultCacheCostLimit = 48 * 1024 * 1024

private var cache: AlbumThumbnailCache
private var cacheTargetPixelSize: CGSize?

init(
    adapter: any AlbumThumbnailPhotoKitAdapting,
    cacheCostLimit: Int = AlbumThumbnailLoader.defaultCacheCostLimit
) {
    self.adapter = adapter
    cache = AlbumThumbnailCache(costLimit: cacheCostLimit)
}
~~~

Delete this Task 2 property:

~~~swift
private var cachedUpdates: [AlbumThumbnailKey: AlbumThumbnailUpdate] = [:]
~~~

Immediately after `updates` validates its key, adopt that exact size:

~~~swift
adoptCacheTarget(key.targetPixelSize)
~~~

Then replace the existing `if let cached = cachedUpdates[key]` block, which
appears after the stream pair and `onTermination` are created, with:

~~~swift
if let cached = cache.value(for: key) {
    pair.continuation.yield(cached)
    if cached.quality == .final {
        pair.continuation.finish()
        return pair.stream
    }
}
~~~

Replace `bestAvailableData`'s dictionary return with:

~~~swift
return cache.value(for: key)?.data
~~~

Replace the conditional dictionary write in `receive` with a target-gated
cache insert. Delivery to the active subscribers remains immediately after it:

~~~swift
if cacheTargetPixelSize == key.targetPixelSize {
    cache.insert(update, for: key)
}
active.subscribers.values.forEach { $0.yield(update) }
~~~

Add this actor-isolated helper:

~~~swift
private func adoptCacheTarget(_ targetPixelSize: CGSize) {
    guard cacheTargetPixelSize != targetPixelSize else { return }
    cacheTargetPixelSize = targetPixelSize
    cache.keepOnly(targetPixelSize: targetPixelSize)
}
~~~

The helper is called by every new direct subscription, so a late callback from
an old size may still finish its old subscriber but cannot repopulate the
incompatible cache.

- [ ] **Step 4: Implement serialized preheat operations and exact range deltas**

Add these private values:

~~~swift
private struct PreheatState {
    let identifiers: [String]
    let targetPixelSize: CGSize
}

private enum PreheatOperation: Sendable {
    case start([String], CGSize)
    case stop([String], CGSize)
    case stopAll
}

private var preheatState: PreheatState?
private var preheatTail: Task<Void, Never>?
private var preheatTailToken: UUID?
~~~

Add the public method and helpers:

~~~swift
func updatePreheat(_ viewport: AlbumThumbnailViewport?) async {
    guard let viewport, let desired = preheatState(for: viewport) else {
        let old = preheatState
        preheatState = nil
        if let old {
            await enqueuePreheat([
                .stop(old.identifiers, old.targetPixelSize)
            ])
        }
        return
    }

    adoptCacheTarget(desired.targetPixelSize)
    let old = preheatState
    preheatState = desired

    guard let old else {
        await enqueuePreheat([.start(desired.identifiers, desired.targetPixelSize)])
        return
    }

    if old.targetPixelSize != desired.targetPixelSize {
        await enqueuePreheat([
            .stop(old.identifiers, old.targetPixelSize),
            .start(desired.identifiers, desired.targetPixelSize)
        ])
        return
    }

    let oldSet = Set(old.identifiers)
    let desiredSet = Set(desired.identifiers)
    let leaving = old.identifiers.filter { !desiredSet.contains($0) }
    let entering = desired.identifiers.filter { !oldSet.contains($0) }
    var operations: [PreheatOperation] = []
    if !leaving.isEmpty {
        operations.append(.stop(leaving, old.targetPixelSize))
    }
    if !entering.isEmpty {
        operations.append(.start(entering, desired.targetPixelSize))
    }
    await enqueuePreheat(operations)
}

private func preheatState(for viewport: AlbumThumbnailViewport) -> PreheatState? {
    guard
        viewport.itemsPerViewport > 0,
        !viewport.visibleRange.isEmpty,
        viewport.visibleRange.lowerBound >= 0,
        viewport.visibleRange.upperBound <= viewport.orderedIdentifiers.count,
        AlbumThumbnailKey(
            identifier: "_target_",
            targetPixelSize: viewport.targetPixelSize
        ) != nil
    else {
        return nil
    }
    let lower = max(0, viewport.visibleRange.lowerBound - viewport.itemsPerViewport)
    let upper = min(
        viewport.orderedIdentifiers.count,
        viewport.visibleRange.upperBound + viewport.itemsPerViewport
    )
    return PreheatState(
        identifiers: Array(viewport.orderedIdentifiers[lower..<upper]),
        targetPixelSize: viewport.targetPixelSize
    )
}

private func enqueuePreheat(_ operations: [PreheatOperation]) async {
    guard !operations.isEmpty else { return }
    let previous = preheatTail
    let adapter = adapter
    let token = UUID()
    let task = Task {
        await previous?.value
        for operation in operations {
            switch operation {
            case let .start(ids, size):
                await adapter.startCachingImages(identifiers: ids, targetPixelSize: size)
            case let .stop(ids, size):
                await adapter.stopCachingImages(identifiers: ids, targetPixelSize: size)
            case .stopAll:
                await adapter.stopCachingImagesForAllAssets()
            }
        }
    }
    preheatTail = task
    preheatTailToken = token
    await task.value
    if preheatTailToken == token {
        preheatTail = nil
        preheatTailToken = nil
    }
}
~~~

- [ ] **Step 5: Implement invalidate, memory warning, and full reset**

Insert these methods inside `AlbumThumbnailLoader`, immediately before the
actor's final closing brace:

~~~swift
func invalidate(_ identifiers: Set<String>) async {
    guard !identifiers.isEmpty else { return }
    cache.remove(identifiers: identifiers)

    let matching = requests.filter { identifiers.contains($0.key.identifier) }
    matching.forEach { key, request in
        requests[key] = nil
        request.subscribers.values.forEach { $0.finish() }
    }
    for requestID in matching.values.compactMap(\.requestID) {
        await adapter.cancelImageRequest(requestID)
    }

    if let old = preheatState {
        let removed = old.identifiers.filter { identifiers.contains($0) }
        if !removed.isEmpty {
            preheatState = PreheatState(
                identifiers: old.identifiers.filter { !identifiers.contains($0) },
                targetPixelSize: old.targetPixelSize
            )
            await enqueuePreheat([.stop(removed, old.targetPixelSize)])
        }
    }
}

func handleMemoryWarning() async {
    cache.removeAll()
    preheatState = nil
    await enqueuePreheat([.stopAll])
}

func reset() async {
    let active = Array(requests.values)
    requests.removeAll()
    active.flatMap { $0.subscribers.values }.forEach { $0.finish() }
    for requestID in active.compactMap(\.requestID) {
        await adapter.cancelImageRequest(requestID)
    }
    cache.removeAll()
    cacheTargetPixelSize = nil
    preheatState = nil
    await enqueuePreheat([.stopAll])
}
~~~

After the actor's final closing brace, add the conformance declaration:

~~~swift
extension AlbumThumbnailLoader: AlbumThumbnailLoading {}
~~~

- [ ] **Step 6: Run the complete loader suite and verify GREEN**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: every AlbumThumbnailLoaderTests test passes, including exact ordered delta, target reset, 48 MiB limit, cancellation-before-ID, invalidation, memory warning, and reset.

- [ ] **Step 7: Commit cache and preheat**

~~~bash
git add Mavio/Features/Analysis/AlbumThumbnailLoader.swift \
  MavioTests/AlbumThumbnailLoaderTests.swift
git diff --cached --check
git commit -m "feat(ios): bound and preheat album thumbnails"
~~~

---

### Task 4: Implement the Production PhotoKit Adapter

**Files:**

- Modify: Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift
- Modify: Mavio/Features/Analysis/AlbumThumbnailLoader.swift
- Modify: MavioTests/PhotoKitAlbumThumbnailAdapterTests.swift

**Interfaces:**

- Consumes: AlbumThumbnailPhotoKitAdapting and AlbumThumbnailRequestPolicy.
- Produces: PhotoKitAlbumThumbnailAdapter and AlbumThumbnailLoader production initializer.

- [ ] **Step 1: Add a production-construction RED test**

Insert this method before the closing brace of
`PhotoKitAlbumThumbnailAdapterTests`:

~~~swift
func testProductionLoaderCanBeConstructedWithoutStartingPhotoKitWork() async {
    let loader: any AlbumThumbnailLoading = AlbumThumbnailLoader()
    let cached = await loader.bestAvailableData(
        for: "missing",
        targetPixelSize: CGSize(width: 360, height: 360)
    )
    XCTAssertNil(cached)
}
~~~

- [ ] **Step 2: Run the construction test and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/PhotoKitAlbumThumbnailAdapterTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because AlbumThumbnailLoader has no zero-argument production initializer.

- [ ] **Step 3: Implement the thin production adapter**

Append this complete production actor to
`Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift`:

~~~swift
actor PhotoKitAlbumThumbnailAdapter: AlbumThumbnailPhotoKitAdapting {
    private let imageManager = PHCachingImageManager()

    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) -> Int32? {
        guard let asset = asset(identifier: identifier) else { return nil }
        let options = AlbumThumbnailRequestPolicy.makeOptions()
        return imageManager.requestImage(
            for: asset,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: options
        ) { image, info in
            let isCancelled = info?[PHImageCancelledKey] as? Bool == true
            let hasError = info?[PHImageErrorKey] != nil
            let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool == true
            let data = isCancelled || hasError
                ? nil
                : image?.jpegData(
                    compressionQuality: AlbumThumbnailRequestPolicy.jpegCompressionQuality
                )
            result(.init(
                data: data,
                isDegraded: isDegraded,
                isCancelled: isCancelled,
                hasError: hasError
            ))
        }
    }

    func cancelImageRequest(_ requestID: Int32) {
        imageManager.cancelImageRequest(requestID)
    }

    func startCachingImages(identifiers: [String], targetPixelSize: CGSize) {
        let assets = self.assets(identifiers: identifiers)
        guard !assets.isEmpty else { return }
        imageManager.startCachingImages(
            for: assets,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: AlbumThumbnailRequestPolicy.makeOptions()
        )
    }

    func stopCachingImages(identifiers: [String], targetPixelSize: CGSize) {
        let assets = self.assets(identifiers: identifiers)
        guard !assets.isEmpty else { return }
        imageManager.stopCachingImages(
            for: assets,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: AlbumThumbnailRequestPolicy.makeOptions()
        )
    }

    func stopCachingImagesForAllAssets() {
        imageManager.stopCachingImagesForAllAssets()
    }

    private func asset(identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(
            withLocalIdentifiers: [identifier],
            options: nil
        ).firstObject
    }

    private func assets(identifiers: [String]) -> [PHAsset] {
        let result = PHAsset.fetchAssets(
            withLocalIdentifiers: identifiers,
            options: nil
        )
        var byID: [String: PHAsset] = [:]
        result.enumerateObjects { asset, _, _ in
            byID[asset.localIdentifier] = asset
        }
        return identifiers.compactMap { byID[$0] }
    }
}
~~~

- [ ] **Step 4: Add the production loader initializer**

Inside AlbumThumbnailLoader:

~~~swift
init() {
    adapter = PhotoKitAlbumThumbnailAdapter()
    cache = AlbumThumbnailCache(costLimit: Self.defaultCacheCostLimit)
}
~~~

- [ ] **Step 5: Run adapter tests and build-for-testing**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/PhotoKitAlbumThumbnailAdapterTests \
  CODE_SIGNING_ALLOWED=NO
xcodebuild build-for-testing -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
~~~

Expected: the adapter tests and build-for-testing pass. The legacy service
thumbnail API remains temporarily available to the existing picker and is
removed atomically with its final model caller in Task 5.

- [ ] **Step 6: Commit the production PhotoKit seam**

~~~bash
git add Mavio/Features/Analysis/PhotoKitAlbumThumbnailAdapter.swift \
  Mavio/Features/Analysis/AlbumThumbnailLoader.swift \
  MavioTests/PhotoKitAlbumThumbnailAdapterTests.swift
git diff --cached --check
git commit -m "refactor(ios): move album covers behind thumbnail loader"
~~~

---

### Task 5: Move Thumbnail Ownership and Submission Queries into AlbumPickerModel

**Files:**

- Modify: Mavio/Features/Analysis/AlbumPickerModel.swift
- Modify: Mavio/Features/Analysis/PhotoLibraryVideoService.swift
- Modify: MavioTests/AlbumPickerModelTests.swift

**Interfaces:**

- Consumes: PhotoLibraryVideoServing without thumbnailData and shared AlbumThumbnailLoading.
- Produces: AlbumGridMetrics, AlbumPickerModel.init(service:thumbnailLoader:), updateGridMetrics, targetPixelSize, async refresh invalidation, and submit using bestAvailableData.
- Removes: PhotoLibraryVideoServing.thumbnailData(identifier:targetPixelSize:) and PhotoLibraryVideoService.thumbnailData after the model's final caller is gone.

- [ ] **Step 1: Replace eager-cache tests with loader-ownership RED tests**

Delete these complete obsolete methods from `AlbumPickerModelTests`:

- `testAuthorizedLoadUsesAuthorizationWithoutRequestingAndCachesAssetDetails`
- `testRefreshKeepsSuccessfulCacheVisibleAndPrunesItWhenAssetIsRemoved`
- `testFailedRefreshKeepsSuccessfulCacheAndBlocksStaleResultsUntilFreshRetry`
- `testCacheCompletionsPermitExactlyOneFreshRequestOnLaterRefresh`
- `testStaleThumbnailResultIsIgnoredAfterAssetRemoval`
- `testFailedThumbnailDoesNotPreventSelection`

In `testCancelledLoadDuringVideosDoesNotMutateStateOrStartObservation` and
`testCancelledSettingsReturnDuringVideosPreservesSettingsTripAndDoesNotObserve`,
delete only these assertions because the dictionaries become a temporary empty
compile bridge and no longer represent loader state:

~~~swift
XCTAssertTrue(model.thumbnails.isEmpty)
XCTAssertTrue(model.availability.isEmpty)
~~~

Replace `testRapidSubmitRunsExactlyOnceWithSelectedVideoAndCachedThumbnail`
with this loader-backed version:

~~~swift
func testRapidSubmitRunsExactlyOnceWithSelectedVideoAndSharedThumbnail() async {
    let thumbnail = Data([7, 8, 9])
    let counter = AlbumPickerSubmissionCounter()
    let selected = video("selected")
    let loader = AlbumPickerFakeLoader(bestData: thumbnail)
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [selected]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 240,
        columnCount: 3,
        displayScale: 3
    ))
    model.select(selected)

    let first = Task {
        await model.submit { video, data in
            await counter.submit(video.id, data)
        }
    }
    await counter.waitForSubmissions(1)
    let second = Task {
        await model.submit { video, data in
            await counter.submit(video.id, data)
        }
    }
    let secondResult = await second.value
    await counter.completeNext()
    let firstResult = await first.value

    let submissions = await counter.submissions
    XCTAssertEqual(submissions, [
        AlbumPickerSubmission(identifier: selected.id, thumbnail: thumbnail)
    ])
    XCTAssertNil(secondResult)
    XCTAssertNotNil(firstResult)
    XCTAssertFalse(model.isSubmitting)
}
~~~

Then add these complete test methods to `AlbumPickerModelTests`:

~~~swift
func testLoadingThreeHundredVideosStartsNoDirectThumbnailOrAvailabilityWork() async {
    let videos = (0..<300).map { video(String($0)) }
    let service = AlbumPickerFakeService(authorization: .authorized, videos: videos)
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(service: service, thumbnailLoader: loader)

    await model.load()

    let directRequests = await loader.updateRequests
    let availabilityRequests = await service.availabilityRequestCount
    XCTAssertEqual(model.videos.count, 300)
    XCTAssertEqual(directRequests, [])
    XCTAssertEqual(availabilityRequests, 0)
}

func testRefreshInvalidatesRemovedAssetBeforePublishingTheNewGrid() async throws {
    let service = AlbumPickerFakeService(
        authorization: .authorized,
        videos: [video("old")]
    )
    let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
    let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
    await model.load()

    await service.replaceVideos([video("new")])
    await loader.waitForInvalidations(1)
    XCTAssertEqual(model.videos.map(\.id), ["old"])

    await loader.resumeInvalidations()
    try await waitUntil { model.videos.map(\.id) == ["new"] }
    let invalidations = await loader.invalidations
    XCTAssertEqual(invalidations, [Set(["old"])])
}

func testSubmitQueriesSharedLoaderWithSelectedIDAndCurrentTarget() async throws {
    let selected = video("selected")
    let expected = Data([7, 8, 9])
    let loader = AlbumPickerFakeLoader(bestData: expected)
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [selected]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 240,
        columnCount: 3,
        displayScale: 3
    ))
    model.select(selected)

    let result = await model.submit { _, data in
        XCTAssertEqual(data, expected)
        return UUID()
    }

    XCTAssertNotNil(result)
    let bestQueries = await loader.bestQueries
    XCTAssertEqual(bestQueries, [
        .init(identifier: "selected", targetPixelSize: CGSize(width: 360, height: 360))
    ])
}

func testSubmitWithoutValidGridMetricsPassesNilThumbnail() async {
    let selected = video("selected")
    let loader = AlbumPickerFakeLoader(bestData: Data([1]))
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [selected]),
        thumbnailLoader: loader
    )
    await model.load()
    model.select(selected)

    _ = await model.submit { _, data in
        XCTAssertNil(data)
        return UUID()
    }
    let bestQueries = await loader.bestQueries
    XCTAssertEqual(bestQueries, [])
}

func testSubmitWithValidGridMetricsAndCacheMissPassesNilThumbnail() async {
    let selected = video("selected")
    let loader = AlbumPickerFakeLoader(bestData: nil)
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [selected]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 240,
        columnCount: 3,
        displayScale: 3
    ))
    model.select(selected)

    _ = await model.submit { _, data in
        XCTAssertNil(data)
        return UUID()
    }

    let bestQueries = await loader.bestQueries
    XCTAssertEqual(bestQueries, [
        .init(identifier: "selected", targetPixelSize: CGSize(width: 360, height: 360))
    ])
}
~~~

Add the complete loader fake used by these tests and by Task 6 at the bottom of
`AlbumPickerModelTests.swift`:

~~~swift
private struct AlbumPickerBestQuery: Equatable, Sendable {
    let identifier: String
    let targetPixelSize: CGSize
}

private actor AlbumPickerFakeLoader: AlbumThumbnailLoading {
    private let bestData: Data?
    private let suspendedInvalidations: Bool
    private var invalidationWaiters: [CheckedContinuation<Void, Never>] = []
    private var invalidationResumers: [CheckedContinuation<Void, Never>] = []
    private(set) var updateRequests: [AlbumThumbnailKey] = []
    private(set) var invalidations: [Set<String>] = []
    private(set) var bestQueries: [AlbumPickerBestQuery] = []
    private(set) var viewports: [AlbumThumbnailViewport?] = []
    private(set) var memoryWarningCount = 0
    private(set) var resetCount = 0

    init(bestData: Data? = nil, suspendedInvalidations: Bool = false) {
        self.bestData = bestData
        self.suspendedInvalidations = suspendedInvalidations
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        if let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) {
            updateRequests.append(key)
        }
        return AsyncStream { $0.finish() }
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) {
        viewports.append(viewport)
    }

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> Data? {
        bestQueries.append(.init(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ))
        return bestData
    }

    func invalidate(_ identifiers: Set<String>) async {
        invalidations.append(identifiers)
        let waiters = invalidationWaiters
        invalidationWaiters.removeAll()
        waiters.forEach { $0.resume() }
        guard suspendedInvalidations else { return }
        await withCheckedContinuation { invalidationResumers.append($0) }
    }

    func handleMemoryWarning() {
        memoryWarningCount += 1
    }

    func reset() {
        resetCount += 1
    }

    func waitForInvalidations(_ count: Int) async {
        guard invalidations.count < count else { return }
        await withCheckedContinuation { invalidationWaiters.append($0) }
    }

    func resumeInvalidations() {
        let continuations = invalidationResumers
        invalidationResumers.removeAll()
        continuations.forEach { $0.resume() }
    }

    func lastViewport() -> AlbumThumbnailViewport? {
        viewports.last ?? nil
    }

    var viewportCallCount: Int {
        viewports.count
    }

    func recordedViewports() -> [AlbumThumbnailViewport?] {
        viewports
    }

    func clearRecordedViewports() {
        viewports.removeAll()
    }
}
~~~

- [ ] **Step 2: Run AlbumPickerModelTests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumPickerModelTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because the model initializer has no thumbnailLoader and old eager properties still define the behavior.

- [ ] **Step 3: Add production grid metrics and replace eager model members**

Add above AlbumPickerModel:

~~~swift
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
        return columnCount * Int(ceil(viewportHeight / cellPointSide))
    }
}
~~~

Use this member block:

~~~swift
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
~~~

Add the target-only update used by submission. Task 6 extends this same method
to schedule preheat:

~~~swift
func updateGridMetrics(_ metrics: AlbumGridMetrics) {
    gridMetrics = metrics
    targetPixelSize = metrics.targetPixelSize
}
~~~

Delete `thumbnailTasks`, `availabilityTasks`, `thumbnailTokens`,
`availabilityTokens`, `requestCachedData`, `requestThumbnail`,
`finishThumbnail`, `requestAvailability`, `finishAvailability`, and
`invalidateCachedDataRequests`. Keep only the two explicitly empty bridge
dictionaries shown above until Task 8; this keeps the pre-Cell `VideoPickerView`
compilable without performing any eager image or availability work.

beginRefresh becomes:

~~~swift
private func beginRefresh() -> Int {
    refreshGeneration &+= 1
    return refreshGeneration
}
~~~

- [ ] **Step 4: Make refresh invalidation ordered and generation-safe**

Replace applyRefresh with:

~~~swift
private func applyRefresh(
    _ fetchedVideos: [PhotoLibraryVideo],
    generation: Int
) async {
    guard generation == refreshGeneration else { return }
    let sorted = PhotoLibraryVideo.sorted(fetchedVideos)
    let oldIDs = Set(videos.map(\.id))
    let newIDs = Set(sorted.map(\.id))
    let removedIDs = oldIDs.subtracting(newIDs)
    if !removedIDs.isEmpty {
        await thumbnailLoader.invalidate(removedIDs)
    }
    guard generation == refreshGeneration, !Task.isCancelled else { return }

    videos = sorted
    if let selectedID, !newIDs.contains(selectedID) {
        self.selectedID = nil
    }
}
~~~

Replace the three publish call sites with these exact awaited forms:

~~~swift
await applyRefresh(fetchedVideos, generation: generation)

await self?.applyRefresh(fetchedVideos, generation: generation)
~~~

The first form is used by `handleSettingsReturn` and `refreshForLifecycle`; the
second is used by the change-observation task. A failed video fetch returns
before either form, so it neither invalidates nor publishes a partial grid.

- [ ] **Step 5: Query the shared loader before submission**

Replace submit with:

~~~swift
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
~~~

Keep isSubmitting set before awaiting the cache query so a rapid second tap cannot enter.

- [ ] **Step 6: Replace the fake service cache machinery with a focused fake loader**

First delete this protocol requirement and the complete matching
`PhotoLibraryVideoService.thumbnailData` implementation from
`Mavio/Features/Analysis/PhotoLibraryVideoService.swift`:

~~~swift
func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data?
~~~

Verify the production caller and implementation are gone:

~~~bash
if rg -n 'thumbnailData\(' Mavio/Features/Analysis/AlbumPickerModel.swift \
  Mavio/Features/Analysis/PhotoLibraryVideoService.swift; then
  echo 'Legacy Album thumbnail API still has a production reference' >&2
  exit 1
fi
~~~

In `AlbumPickerFakeService`, delete `thumbnailValues`, `availabilityValues`,
`deferredThumbnailIdentifiers`, `thumbnailContinuations`,
`deferredAvailabilityIdentifiers`, `availabilityContinuations`,
`thumbnailData`, `waitForThumbnailRequests`, `waitForAvailabilityRequests`,
`thumbnailRequestCount`, `availabilityRequestCount(identifier:)`,
`completeThumbnail`, and `completeAvailability`. Remove the `thumbnails`,
`availability`, `deferredThumbnails`, and `deferredAvailability` initializer
parameters and their assignments. Replace only the actor's property group and
initializer (the members immediately after its opening brace through the end
of `init`) with:

~~~swift
private var authorizationValue: PhotoLibraryAuthorization
private var requestedAuthorizationValue: PhotoLibraryAuthorization
private var videoValues: [PhotoLibraryVideo]
private var authorizationIsSuspended: Bool
private var authorizationRequestIsSuspended: Bool
private var videosAreSuspended = false
private var authorizationContinuations: [CheckedContinuation<PhotoLibraryAuthorization, Never>] = []
private var authorizationRequestContinuations: [CheckedContinuation<PhotoLibraryAuthorization, Never>] = []
private var videoContinuations: [CheckedContinuation<AlbumPickerFakeVideoResponse, Never>] = []
private nonisolated let signals = AlbumPickerTestSignals()
private nonisolated let changeStream: AsyncStream<Void>
private nonisolated let changeContinuation: AsyncStream<Void>.Continuation
private(set) var availabilityRequestCount = 0

init(
    authorization: PhotoLibraryAuthorization = .authorized,
    requestedAuthorization: PhotoLibraryAuthorization? = nil,
    videos: [PhotoLibraryVideo] = [],
    suspendsAuthorization: Bool = false,
    suspendsAuthorizationRequest: Bool = false
) {
    authorizationValue = authorization
    requestedAuthorizationValue = requestedAuthorization ?? authorization
    videoValues = PhotoLibraryVideo.sorted(videos)
    authorizationIsSuspended = suspendsAuthorization
    authorizationRequestIsSuspended = suspendsAuthorizationRequest
    (changeStream, changeContinuation) = AsyncStream.makeStream(
        bufferingPolicy: .bufferingNewest(1)
    )
}
~~~

The existing `authorization`, `requestAuthorization`, `videos`, `changes`,
`writeAssetData`, and authorization/video/change test-control methods remain
immediately after that snippet without modification.

Replace the old availability method with this exact counter-backed stub; it
proves metadata loading did not accidentally fan out mounted-only work:

~~~swift
func availability(identifier: String) -> PhotoLibraryAvailability {
    availabilityRequestCount += 1
    return .unknown
}
~~~

Remove the `.thumbnailRequest` and `.availabilityRequest` cases from
`AlbumPickerTestSignal`. `AlbumPickerTestSignals` is generic over enum keys and
needs no other change. The focused `AlbumPickerFakeLoader` added in Step 1
already satisfies the new protocol and remains unchanged.

- [ ] **Step 7: Run the model suite**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumPickerModelTests \
  -only-testing:MavioTests/PhotoLibraryVideoServiceTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all retained permission/selection/cancellation tests and the new no-eager-work, invalidation-order, shared-loader query, nil-target, and valid-target cache-miss tests pass.

- [ ] **Step 8: Commit ownership changes**

~~~bash
git add Mavio/Features/Analysis/AlbumPickerModel.swift \
  Mavio/Features/Analysis/PhotoLibraryVideoService.swift \
  MavioTests/AlbumPickerModelTests.swift
git diff --cached --check
git commit -m "refactor(ios): move album covers out of picker model"
~~~

---

### Task 6: Add Stable Cell Registrations and the Single Viewport Coordinator

**Files:**

- Modify: Mavio/Features/Analysis/AlbumPickerModel.swift
- Modify: MavioTests/AlbumPickerModelTests.swift

**Interfaces:**

- Produces: AlbumGridMetrics, updateGridMetrics, cellDidAppear, cellDidDisappear, handleMemoryWarning, and endAlbum.
- Consumes: AlbumThumbnailViewport and shared AlbumThumbnailLoading.

- [ ] **Step 1: Add viewport/token/teardown RED tests**

~~~swift
func testMountedTokensProduceOneViewportFromCurrentSortedIdentifiers() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a"), video("b"), video("c")]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 240,
        columnCount: 3,
        displayScale: 3
    ))
    model.cellDidAppear(token: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, identifier: "b")
    model.cellDidAppear(token: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, identifier: "c")
    try await waitUntil {
        await loader.lastViewport()?.visibleRange == 1..<3
    }

    let viewportValue = await loader.lastViewport()
    let viewport = try XCTUnwrap(viewportValue)
    XCTAssertEqual(viewport.orderedIdentifiers, ["a", "b", "c"])
    XCTAssertEqual(viewport.itemsPerViewport, 6)
    XCTAssertEqual(viewport.targetPixelSize, CGSize(width: 360, height: 360))
}

func testStaleDisappearTokenCannotRemoveReplacementCell() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    let old = UUID()
    let replacement = UUID()
    model.cellDidAppear(token: old, identifier: "a")
    model.cellDidAppear(token: replacement, identifier: "a")
    model.cellDidDisappear(token: old)

    try await waitUntil {
        await loader.lastViewport()?.visibleRange == 0..<1
    }
}

func testEndAlbumClearsRegistrationsAndResetsLoader() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    model.cellDidAppear(token: UUID(), identifier: "a")

    await model.endAlbum()
    await loader.clearRecordedViewports()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    try await waitUntil { await loader.viewportCallCount == 1 }

    let resetCount = await loader.resetCount
    let viewport = await loader.lastViewport()
    XCTAssertEqual(resetCount, 1)
    XCTAssertNil(viewport)
}
~~~

Add these exact race, refresh, memory, and invalid-metric cases in the same test
class:

~~~swift
func testDuplicateAppearForOneTokenIsIdempotent() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    let token = UUID()

    model.cellDidAppear(token: token, identifier: "a")
    model.cellDidAppear(token: token, identifier: "a")

    try await waitUntil {
        await loader.recordedViewports().compactMap { $0 }.count == 1
    }
    let nonNilViewports = await loader.recordedViewports().compactMap { $0 }
    XCTAssertEqual(nonNilViewports.count, 1)
}

func testRapidGeometryAndDisappearChangesLeaveNewestViewportLast() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    let token = UUID()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    model.cellDidAppear(token: token, identifier: "a")
    try await waitUntil {
        await loader.lastViewport()?.targetPixelSize == CGSize(width: 360, height: 360)
    }
    let callsBeforeRapidChanges = await loader.viewportCallCount

    model.updateGridMetrics(.init(
        cellPointSide: 80,
        viewportHeight: 160,
        columnCount: 3,
        displayScale: 3
    ))
    model.cellDidDisappear(token: token)

    try await waitUntil {
        let count = await loader.viewportCallCount
        let last = await loader.lastViewport()
        return count > callsBeforeRapidChanges && last == nil
    }
    let lastViewport = await loader.lastViewport()
    XCTAssertNil(lastViewport)
}

func testRefreshRebuildsIndicesBeforePublishingViewport() async throws {
    let service = AlbumPickerFakeService(videos: [video("a"), video("b")])
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 1,
        displayScale: 3
    ))
    model.cellDidAppear(token: UUID(), identifier: "b")
    try await waitUntil { await loader.lastViewport()?.visibleRange == 1..<2 }

    await service.replaceVideos([video("b"), video("c")])

    try await waitUntil {
        let viewport = await loader.lastViewport()
        return viewport?.orderedIdentifiers == ["b", "c"]
            && viewport?.visibleRange == 0..<1
    }
    let viewportValue = await loader.lastViewport()
    let viewport = try XCTUnwrap(viewportValue)
    XCTAssertEqual(viewport.orderedIdentifiers, ["b", "c"])
    XCTAssertEqual(viewport.visibleRange, 0..<1)
}

func testMemoryWarningReplaysOnlyTheCurrentViewport() async throws {
    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    model.updateGridMetrics(.init(
        cellPointSide: 120,
        viewportHeight: 120,
        columnCount: 1,
        displayScale: 3
    ))
    model.cellDidAppear(token: UUID(), identifier: "a")
    try await waitUntil { await loader.lastViewport() != nil }
    await loader.clearRecordedViewports()

    await model.handleMemoryWarning()

    let memoryWarningCount = await loader.memoryWarningCount
    let replayed = await loader.recordedViewports().compactMap { $0 }
    XCTAssertEqual(memoryWarningCount, 1)
    XCTAssertEqual(replayed.count, 1)
    XCTAssertEqual(replayed.first?.orderedIdentifiers, ["a"])
}

func testInvalidGridMetricsProduceNilTargetAndNilViewport() async throws {
    XCTAssertNil(AlbumGridMetrics(
        cellPointSide: 120,
        viewportHeight: 0,
        columnCount: 3,
        displayScale: 3
    ).itemsPerViewport)

    let loader = AlbumPickerFakeLoader()
    let model = AlbumPickerModel(
        service: AlbumPickerFakeService(videos: [video("a")]),
        thumbnailLoader: loader
    )
    await model.load()
    let callsBeforeMetrics = await loader.viewportCallCount

    model.updateGridMetrics(.init(
        cellPointSide: 0,
        viewportHeight: 120,
        columnCount: 3,
        displayScale: 3
    ))
    model.cellDidAppear(token: UUID(), identifier: "a")

    try await waitUntil { await loader.viewportCallCount > callsBeforeMetrics }
    XCTAssertNil(model.targetPixelSize)
    let viewport = await loader.lastViewport()
    XCTAssertNil(viewport)
}
~~~

- [ ] **Step 2: Run AlbumPickerModelTests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumPickerModelTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because the registration and lifecycle methods do not exist.

- [ ] **Step 3: Add token ownership and latest-wins viewport scheduling**

Add model state:

~~~swift
@ObservationIgnored private var activeCells: [UUID: String] = [:]
@ObservationIgnored private var orderedIdentifiers: [String] = []
@ObservationIgnored private var indexByID: [String: Int] = [:]
@ObservationIgnored private var viewportTask: Task<Void, Never>?
@ObservationIgnored private var viewportGeneration = 0
~~~

Replace Task 5's target-only updateGridMetrics method and add the registration
methods:

~~~swift
func updateGridMetrics(_ metrics: AlbumGridMetrics) {
    gridMetrics = metrics
    targetPixelSize = metrics.targetPixelSize
    scheduleViewportUpdate()
}

func cellDidAppear(token: UUID, identifier: String) {
    guard activeCells[token] != identifier else { return }
    activeCells[token] = identifier
    scheduleViewportUpdate()
}

func cellDidDisappear(token: UUID) {
    guard activeCells.removeValue(forKey: token) != nil else { return }
    scheduleViewportUpdate()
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
    guard let lower = indices.min(), let upper = indices.max() else { return nil }
    return AlbumThumbnailViewport(
        orderedIdentifiers: orderedIdentifiers,
        visibleRange: lower..<(upper + 1),
        itemsPerViewport: itemsPerViewport,
        targetPixelSize: targetPixelSize
    )
}

private func scheduleViewportUpdate() {
    viewportGeneration &+= 1
    let generation = viewportGeneration
    let viewport = makeViewport()
    let previous = viewportTask
    let loader = thumbnailLoader
    viewportTask = Task { @MainActor [weak self, loader] in
        previous?.cancel()
        await previous?.value
        await Task.yield()
        guard
            !Task.isCancelled,
            self?.viewportGeneration == generation
        else {
            return
        }
        await loader.updatePreheat(viewport)
    }
}
~~~

This serial chain is required: cancelling an older task alone does not undo an adapter call that already started.

- [ ] **Step 4: Rebuild viewport indices only after refresh invalidation**

At the publish point in async applyRefresh add:

~~~swift
orderedIdentifiers = sorted.map(\.id)
indexByID = Dictionary(
    uniqueKeysWithValues: orderedIdentifiers.enumerated().map { ($1, $0) }
)
activeCells = activeCells.filter { newIDs.contains($0.value) }
scheduleViewportUpdate()
~~~

Do not compute indices in Cell code and do not preserve registrations for removed identifiers.

- [ ] **Step 5: Add memory and teardown lifecycle**

~~~swift
func handleMemoryWarning() async {
    await thumbnailLoader.handleMemoryWarning()
    guard !Task.isCancelled else { return }
    scheduleViewportUpdate()
    await viewportTask?.value
}

func endAlbum() async {
    cancelObservation()
    activeCells.removeAll()
    gridMetrics = nil
    targetPixelSize = nil
    viewportGeneration &+= 1
    viewportTask?.cancel()
    await viewportTask?.value
    viewportTask = nil
    await thumbnailLoader.reset()
}
~~~

Replace the Task 5 `deinit` with:

~~~swift
deinit {
    changeTask?.cancel()
    viewportTask?.cancel()
}
~~~

Replace the `.notDetermined, .denied` branch in `handleSettingsReturn` with:

~~~swift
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
~~~

This orders model clearing before the loader reset and leaves no registration or
preheat work alive when the flow returns home.

- [ ] **Step 6: Run the complete Model suite**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumPickerModelTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all retained permission/cancellation/selection tests plus new ownership, viewport, invalidation, submit, and teardown tests pass.

- [ ] **Step 7: Commit viewport coordination**

~~~bash
git add Mavio/Features/Analysis/AlbumPickerModel.swift \
  MavioTests/AlbumPickerModelTests.swift
git diff --cached --check
git commit -m "refactor(ios): drive album covers from visible cells"
~~~

---

### Task 7: Build the Fixed Square AlbumVideoCell and Test Mounted Lifecycle

**Files:**

- Create: Mavio/Features/Analysis/AlbumVideoCell.swift
- Create: MavioTests/AlbumVideoCellTests.swift

**Interfaces:**

- Consumes: PhotoLibraryVideoServing.availability(identifier:), AlbumThumbnailLoading.updates(for:targetPixelSize:), AlbumThumbnailKey, and model mount callbacks.
- Produces: AlbumVideoCell, AlbumVideoCellContent, AlbumVideoCellLoadState, AlbumVideoCellGeometry.cellFrame(side:), and AlbumVideoCellGeometry.selectionFrame(side:).

- [ ] **Step 1: Add fixed geometry, rendered size, and stale-state RED tests**

Create `MavioTests/AlbumVideoCellTests.swift` with:

~~~swift
import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class AlbumVideoCellTests: XCTestCase {
    func testSelectionAndHitFramesAreInvariantInsideTheFixedCell() {
        XCTAssertEqual(
            AlbumVideoCellGeometry.cellFrame(side: 120),
            CGRect(x: 0, y: 0, width: 120, height: 120)
        )
        XCTAssertEqual(
            AlbumVideoCellGeometry.selectionFrame(side: 120),
            CGRect(x: 90, y: 6, width: 24, height: 24)
        )
        XCTAssertEqual(
            AlbumVideoCellGeometry.selectionFrame(side: 120).center,
            CGPoint(x: 102, y: 18)
        )
    }

    func testBlackPortraitLandscapePreviewAndFinalAllRenderExactlySquare() throws {
        let fixtures: [Data?] = [
            nil,
            try imageData(size: CGSize(width: 40, height: 120), color: .red),
            try imageData(size: CGSize(width: 120, height: 40), color: .green),
            try imageData(size: CGSize(width: 60, height: 120), color: .blue),
            try imageData(size: CGSize(width: 120, height: 60), color: .yellow)
        ]

        for data in fixtures {
            let controller = UIHostingController(
                rootView: AlbumVideoCellContent(
                    side: 120,
                    thumbnailData: data,
                    availability: .unknown,
                    duration: "1:05",
                    isSelected: true
                )
            )
            let measured = controller.sizeThatFits(
                in: CGSize(width: 1_000, height: 1_000)
            )
            XCTAssertEqual(measured, CGSize(width: 120, height: 120))
        }
    }

    func testLoadStateRejectsOldKeyAndNeverDowngradesFinal() throws {
        let size = CGSize(width: 360, height: 360)
        let old = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "old", targetPixelSize: size)
        )
        let new = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "new", targetPixelSize: size)
        )
        var state = AlbumVideoCellLoadState()

        state.begin(old)
        state.apply(
            .init(data: Data([1]), quality: .preview),
            for: old
        )
        state.apply(
            .init(data: Data([2]), quality: .final),
            for: old
        )
        state.apply(
            .init(data: Data([9]), quality: .preview),
            for: old
        )
        XCTAssertEqual(state.thumbnailData, Data([2]))
        XCTAssertEqual(state.thumbnailQuality, .final)

        state.begin(new)
        state.apply(
            .init(data: Data([8]), quality: .final),
            for: old
        )
        state.applyAvailability(.local, for: old)
        XCTAssertNil(state.thumbnailData)
        XCTAssertEqual(state.availability, .unknown)

        state.apply(
            .init(data: Data([3]), quality: .preview),
            for: new
        )
        state.applyAvailability(.networkRequired, for: new)
        XCTAssertEqual(state.thumbnailData, Data([3]))
        XCTAssertEqual(state.thumbnailQuality, .preview)
        XCTAssertEqual(state.availability, .networkRequired)
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

private func imageData(size: CGSize, color: UIColor) throws -> Data {
    UIGraphicsBeginImageContextWithOptions(size, true, 1)
    defer { UIGraphicsEndImageContext() }
    color.setFill()
    UIRectFill(CGRect(origin: .zero, size: size))
    let image = try XCTUnwrap(UIGraphicsGetImageFromCurrentImageContext())
    return try XCTUnwrap(image.pngData())
}
~~~

- [ ] **Step 2: Add the hosted mount-order and cancellation RED test with complete probes**

Insert this method before the test class's closing brace:

~~~swift
func testMountSchedulesThumbnailBeforeAvailabilityAndUnmountCancelsBoth() async throws {
    let events = AlbumCellEventRecorder()
    let loader = AlbumCellLoaderProbe(events: events)
    let service = AlbumCellServiceProbe(events: events)
    let hosted = host(
        AlbumVideoCell(
            video: PhotoLibraryVideo(
                id: "asset",
                creationDate: nil,
                duration: 65
            ),
            side: 120,
            targetPixelSize: CGSize(width: 360, height: 360),
            isSelected: false,
            service: service,
            thumbnailLoader: loader,
            onSelect: {},
            onMount: { _, _ in events.record(.mount) },
            onUnmount: { _ in events.record(.unmount) }
        ),
        size: CGSize(width: 120, height: 120)
    )
    await events.wait(for: .availability, count: 1)

    let values = events.values
    XCTAssertTrue(values.contains(.mount))
    let thumbnailIndex = try XCTUnwrap(values.firstIndex(of: .thumbnail))
    let availabilityIndex = try XCTUnwrap(values.firstIndex(of: .availability))
    XCTAssertLessThan(thumbnailIndex, availabilityIndex)
    let sourceWriteCount = await service.sourceWriteCount
    XCTAssertEqual(sourceWriteCount, 0)

    hosted.window.isHidden = true
    hosted.window.rootViewController = nil
    await events.wait(for: .unmount, count: 1)
    await events.wait(for: .thumbnailCancelled, count: 1)
    await events.wait(for: .availabilityCancelled, count: 1)
}

func testRekeyCancelsOldThumbnailAndAvailabilityAndStartsReplacement() async {
    let events = AlbumCellEventRecorder()
    let loader = AlbumCellLoaderProbe(events: events)
    let service = AlbumCellServiceProbe(events: events)
    let hosted = host(
        AlbumVideoCell(
            video: PhotoLibraryVideo(id: "old", creationDate: nil, duration: 10),
            side: 120,
            targetPixelSize: CGSize(width: 360, height: 360),
            isSelected: false,
            service: service,
            thumbnailLoader: loader,
            onSelect: {},
            onMount: { _, _ in events.record(.mount) },
            onUnmount: { _ in events.record(.unmount) }
        ),
        size: CGSize(width: 120, height: 120)
    )
    await events.wait(for: .availability, count: 1)

    hosted.controller.rootView = AlbumVideoCell(
        video: PhotoLibraryVideo(id: "new", creationDate: nil, duration: 10),
        side: 120,
        targetPixelSize: CGSize(width: 360, height: 360),
        isSelected: false,
        service: service,
        thumbnailLoader: loader,
        onSelect: {},
        onMount: { _, _ in events.record(.mount) },
        onUnmount: { _ in events.record(.unmount) }
    )

    await events.wait(for: .thumbnailCancelled, count: 1)
    await events.wait(for: .availabilityCancelled, count: 1)
    await events.wait(for: .thumbnail, count: 2)
    await events.wait(for: .availability, count: 2)

    hosted.window.isHidden = true
    hosted.window.rootViewController = nil
    await events.wait(for: .thumbnailCancelled, count: 2)
    await events.wait(for: .availabilityCancelled, count: 2)
}
~~~

Append these complete test helpers after `imageData`:

~~~swift
private enum AlbumCellEvent: Equatable {
    case mount
    case thumbnail
    case availability
    case unmount
    case thumbnailCancelled
    case availabilityCancelled
}

private final class AlbumCellEventRecorder: @unchecked Sendable {
    private struct Waiter {
        let event: AlbumCellEvent
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var storage: [AlbumCellEvent] = []
    private var waiters: [Waiter] = []

    var values: [AlbumCellEvent] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(_ event: AlbumCellEvent) {
        lock.lock()
        storage.append(event)
        let eventCount = storage.filter { $0 == event }.count
        let ready = waiters.filter {
            $0.event == event && $0.count <= eventCount
        }
        waiters.removeAll {
            $0.event == event && $0.count <= eventCount
        }
        lock.unlock()
        ready.forEach { $0.continuation.resume() }
    }

    func wait(for event: AlbumCellEvent, count: Int) async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if storage.filter({ $0 == event }).count >= count {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(.init(
                    event: event,
                    count: count,
                    continuation: continuation
                ))
                lock.unlock()
            }
        }
    }
}

private actor AlbumCellLoaderProbe: AlbumThumbnailLoading {
    private let events: AlbumCellEventRecorder
    private var continuations: [AsyncStream<AlbumThumbnailUpdate>.Continuation] = []

    init(events: AlbumCellEventRecorder) {
        self.events = events
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        events.record(.thumbnail)
        let pair = AsyncStream.makeStream(of: AlbumThumbnailUpdate.self)
        pair.continuation.onTermination = { [events] _ in
            events.record(.thumbnailCancelled)
        }
        continuations.append(pair.continuation)
        return pair.stream
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) {}

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> Data? {
        nil
    }

    func invalidate(_ identifiers: Set<String>) {}
    func handleMemoryWarning() {}

    func reset() {
        let active = continuations
        continuations.removeAll()
        active.forEach { $0.finish() }
    }
}

private actor AlbumCellServiceProbe: PhotoLibraryVideoServing {
    private let events: AlbumCellEventRecorder
    private(set) var sourceWriteCount = 0

    init(events: AlbumCellEventRecorder) {
        self.events = events
    }

    func authorization() -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() -> PhotoLibraryAuthorization { .authorized }
    func videos() throws -> [PhotoLibraryVideo] { [] }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        events.record(.availability)
        return await withTaskCancellationHandler {
            do {
                try await Task.sleep(nanoseconds: 60_000_000_000)
            } catch {}
            return .unknown
        } onCancel: { [events] in
            events.record(.availabilityCancelled)
        }
    }

    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        sourceWriteCount += 1
    }
}

@MainActor
private func host<Content: View>(
    _ content: Content,
    size: CGSize
) -> (controller: UIHostingController<Content>, window: UIWindow) {
    let controller = UIHostingController(rootView: content)
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.rootViewController = controller
    window.makeKeyAndVisible()
    controller.view.frame = window.bounds
    window.layoutIfNeeded()
    controller.view.layoutIfNeeded()
    return (controller, window)
}
~~~

- [ ] **Step 3: Run AlbumVideoCellTests and verify RED**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumVideoCellTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because AlbumVideoCell, AlbumVideoCellContent,
AlbumVideoCellLoadState, and AlbumVideoCellGeometry do not exist.

- [ ] **Step 4: Implement the fixed presentation and key-checked display state**

Create `Mavio/Features/Analysis/AlbumVideoCell.swift` with:

~~~swift
import SwiftUI
import UIKit

enum AlbumVideoCellGeometry {
    static let selectionSize: CGFloat = 24
    static let selectionInset: CGFloat = 6

    static func cellFrame(side: CGFloat) -> CGRect {
        CGRect(x: 0, y: 0, width: side, height: side)
    }

    static func selectionFrame(side: CGFloat) -> CGRect {
        CGRect(
            x: side - selectionInset - selectionSize,
            y: selectionInset,
            width: selectionSize,
            height: selectionSize
        )
    }
}

@MainActor
struct AlbumVideoCellLoadState {
    private(set) var activeKey: AlbumThumbnailKey?
    private(set) var thumbnailData: Data?
    private(set) var thumbnailQuality: AlbumThumbnailQuality?
    private(set) var availability: PhotoLibraryAvailability = .unknown

    mutating func begin(_ key: AlbumThumbnailKey?) {
        activeKey = key
        thumbnailData = nil
        thumbnailQuality = nil
        availability = .unknown
    }

    mutating func apply(
        _ update: AlbumThumbnailUpdate,
        for key: AlbumThumbnailKey
    ) {
        guard activeKey == key else { return }
        guard !(thumbnailQuality == .final && update.quality == .preview) else {
            return
        }
        thumbnailData = update.data
        thumbnailQuality = update.quality
    }

    mutating func applyAvailability(
        _ value: PhotoLibraryAvailability,
        for key: AlbumThumbnailKey
    ) {
        guard activeKey == key else { return }
        availability = value
    }
}

struct AlbumVideoCellContent: View {
    let side: CGFloat
    let thumbnailData: Data?
    let availability: PhotoLibraryAvailability
    let duration: String
    let isSelected: Bool

    var body: some View {
        ZStack {
            Color.black
                .frame(width: side, height: side)

            if let thumbnailData, let image = UIImage(data: thumbnailData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipped()
                    .transaction { $0.animation = nil }
            }
        }
        .frame(
            width: AlbumVideoCellGeometry.cellFrame(side: side).width,
            height: AlbumVideoCellGeometry.cellFrame(side: side).height
        )
        .clipped()
        .overlay {
            selectionIndicator
                .frame(
                    width: AlbumVideoCellGeometry.selectionSize,
                    height: AlbumVideoCellGeometry.selectionSize
                )
                .position(
                    x: AlbumVideoCellGeometry.selectionFrame(side: side).midX,
                    y: AlbumVideoCellGeometry.selectionFrame(side: side).midY
                )
        }
        .overlay(alignment: .topLeading) {
            if availability.showsCloudMarker {
                Image(MavioUI.Assets.iconAlbumCloud)
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .padding(4)
                    .transaction { $0.animation = nil }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(duration)
                .font(MavioUI.Typography.inter(11))
                .foregroundStyle(.white)
                .frame(height: 14)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(
                    Color(red: 18 / 255, green: 18 / 255, blue: 24 / 255)
                        .opacity(0.90)
                )
                .clipShape(Capsule())
                .padding(6)
                .transaction { $0.animation = nil }
        }
        .contentShape(Rectangle())
    }

    private var selectionIndicator: some View {
        ZStack {
            Circle()
                .stroke(.white, lineWidth: 1)
                .opacity(isSelected ? 0 : 1)
            Image(MavioUI.Assets.iconAlbumSelected)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .opacity(isSelected ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.20), value: isSelected)
    }
}
~~~

- [ ] **Step 5: Append one keyed Cell task with explicit cancellation propagation**

Append this complete view to `AlbumVideoCell.swift`:

~~~swift
struct AlbumVideoCell: View {
    let video: PhotoLibraryVideo
    let side: CGFloat
    let targetPixelSize: CGSize?
    let isSelected: Bool
    let service: any PhotoLibraryVideoServing
    let thumbnailLoader: any AlbumThumbnailLoading
    let onSelect: @MainActor () -> Void
    let onMount: @MainActor (UUID, String) -> Void
    let onUnmount: @MainActor (UUID) -> Void

    @State private var mountToken = UUID()
    @State private var loadState = AlbumVideoCellLoadState()

    private var requestKey: AlbumThumbnailKey? {
        guard let targetPixelSize else { return nil }
        return AlbumThumbnailKey(
            identifier: video.id,
            targetPixelSize: targetPixelSize
        )
    }

    var body: some View {
        Button(action: onSelect) {
            AlbumVideoCellContent(
                side: side,
                thumbnailData: loadState.thumbnailData,
                availability: loadState.availability,
                duration: AlbumDurationFormatter.string(seconds: video.duration),
                isSelected: isSelected
            )
        }
        .buttonStyle(.plain)
        .frame(
            width: AlbumVideoCellGeometry.cellFrame(side: side).width,
            height: AlbumVideoCellGeometry.cellFrame(side: side).height
        )
        .contentShape(Rectangle())
        .onAppear { onMount(mountToken, video.id) }
        .onDisappear { onUnmount(mountToken) }
        .onChange(of: video.id) { oldID, newID in
            guard oldID != newID else { return }
            onUnmount(mountToken)
            onMount(mountToken, newID)
        }
        .task(id: requestKey) {
            await load(requestKey)
        }
    }

    @MainActor
    private func load(_ key: AlbumThumbnailKey?) async {
        withTransaction(Transaction(animation: nil)) {
            loadState.begin(key)
        }
        guard let key else { return }

        let updates = await thumbnailLoader.updates(
            for: key.identifier,
            targetPixelSize: key.targetPixelSize
        )
        guard loadState.activeKey == key, !Task.isCancelled else { return }

        let service = service
        let availabilityTask = Task(priority: .utility) { @MainActor in
            let value = await service.availability(identifier: key.identifier)
            guard !Task.isCancelled else { return }
            withTransaction(Transaction(animation: nil)) {
                loadState.applyAvailability(value, for: key)
            }
        }

        await withTaskCancellationHandler {
            for await update in updates {
                guard !Task.isCancelled else { break }
                withTransaction(Transaction(animation: nil)) {
                    loadState.apply(update, for: key)
                }
            }
            if !Task.isCancelled {
                await availabilityTask.value
            }
        } onCancel: {
            availabilityTask.cancel()
        }
        availabilityTask.cancel()
    }
}
~~~

The loader stream owns direct-request cancellation through its
`onTermination`; the Cell cancellation handler separately stops the
low-priority availability task. No higher-priority task waits on availability
until the thumbnail stream has reached a terminal state, so thumbnail work is
scheduled first and is not priority-escalated behind metadata. Both state
commits pass through the exact active key.

- [ ] **Step 6: Run the complete Cell suite and verify GREEN**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumVideoCellTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all 5 tests pass: fixed selection/hit geometry, five square render
fixtures, final-over-preview and stale-key rejection, and mounted
thumbnail-before-availability cancellation on both unmount and rekey.

- [ ] **Step 7: Commit the Cell**

~~~bash
git add Mavio/Features/Analysis/AlbumVideoCell.swift \
  MavioTests/AlbumVideoCellTests.swift
git diff --cached --check
git commit -m "feat(ios): add stable progressive album cell"
~~~

---

### Task 8: Integrate the Grid, Localize Animation, and Run End-to-End Verification

**Files:**

- Modify: Mavio/Features/Analysis/AlbumPickerModel.swift
- Modify: Mavio/Features/Analysis/VideoPickerView.swift
- Modify: MavioTests/MavioUITests.swift

**Interfaces:**

- Consumes: AlbumPickerModel(service:thumbnailLoader:), AlbumGridMetrics, and AlbumVideoCell.
- Produces: production grid wiring, page lifecycle forwarding, and localized selection/upload animation.

- [ ] **Step 1: Add/extend metric assertions before changing the view**

Replace the existing `MavioUITests.testAlbumMetrics()` method with this complete
version; do not append a second method with the same name:

~~~swift
func testAlbumMetrics() {
    XCTAssertEqual(VideoPickerView.Metrics.navigationHeight, 54)
    XCTAssertEqual(VideoPickerView.Metrics.columnCount, 3)
    XCTAssertEqual(VideoPickerView.Metrics.selectionSize, 24)
    XCTAssertEqual(VideoPickerView.Metrics.selectionInset, 6)
    XCTAssertEqual(VideoPickerView.Metrics.cloudSize, 24)
    XCTAssertEqual(VideoPickerView.Metrics.cloudInset, 4)
    XCTAssertEqual(VideoPickerView.Metrics.durationInset, 6)
    XCTAssertEqual(VideoPickerView.Metrics.actionHorizontalMargin, 32)
    XCTAssertEqual(VideoPickerView.Metrics.actionHeight, 56)
    XCTAssertEqual(VideoPickerView.Metrics.actionBottomGap, 12)
    XCTAssertEqual(VideoPickerView.Metrics.actionCornerRadius, 30)
}
~~~

- [ ] **Step 2: Run the metric test before changing the view**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/MavioUITests/testAlbumMetrics \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: pass before the view refactor, preserving the approved geometry.

- [ ] **Step 3: Create production dependencies once**

Replace the current `@Environment(\.scenePhase)` declaration and inline
`@State private var model = ...` declaration together with:

~~~swift
@Environment(\.scenePhase) private var scenePhase
@Environment(\.displayScale) private var displayScale
@State private var model: AlbumPickerModel

init(coordinator: AnalysisSessionCoordinator, flow: HomeAnalysisFlow) {
    self.coordinator = coordinator
    self.flow = flow
    let service = PhotoLibraryVideoService()
    _model = State(initialValue: AlbumPickerModel(
        service: service,
        thumbnailLoader: AlbumThumbnailLoader()
    ))
}
~~~

No Cell, refresh, or submit path may construct another loader.

- [ ] **Step 4: Replace inline cells with AlbumVideoCell and report exact metrics**

Replace videoGrid and delete videoCell, thumbnail, and selectionIndicator from VideoPickerView:

~~~swift
private func videoGrid(in geometry: GeometryProxy) -> some View {
    let side = geometry.size.width / CGFloat(Metrics.columnCount)
    let metrics = AlbumGridMetrics(
        cellPointSide: side,
        viewportHeight: max(0, geometry.size.height - Metrics.navigationHeight),
        columnCount: Metrics.columnCount,
        displayScale: displayScale
    )

    return ScrollView(showsIndicators: false) {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: 0),
                count: Metrics.columnCount
            ),
            spacing: 0
        ) {
            ForEach(model.videos) { video in
                AlbumVideoCell(
                    video: video,
                    side: side,
                    targetPixelSize: model.targetPixelSize,
                    isSelected: model.selectedID == video.id,
                    service: model.service,
                    thumbnailLoader: model.thumbnailLoader,
                    onSelect: { model.select(video) },
                    onMount: { token, identifier in
                        model.cellDidAppear(token: token, identifier: identifier)
                    },
                    onUnmount: { token in
                        model.cellDidDisappear(token: token)
                    }
                )
            }
        }
        .padding(
            .bottom,
            Metrics.gridBottomClearance(
                safeAreaInset: geometry.safeAreaInsets.bottom
            )
        )
    }
    .task(id: metrics) {
        model.updateGridMetrics(metrics)
    }
}
~~~

After the inline grid no longer reads model dictionaries, delete these two
compile-only bridge declarations from `AlbumPickerModel`:

~~~swift
private(set) var thumbnails: [String: Data] = [:]
private(set) var availability: [String: PhotoLibraryAvailability] = [:]
~~~

Also delete the two adjacent bridge comments added in Task 5. Verify no model or
view reference remains:

~~~bash
if rg -n 'model\.(thumbnails|availability)|private\(set\) var (thumbnails|availability)' \
  Mavio/Features/Analysis/AlbumPickerModel.swift \
  Mavio/Features/Analysis/VideoPickerView.swift; then
  echo 'Legacy model-owned Album display state still exists' >&2
  exit 1
fi
~~~

- [ ] **Step 5: Localize animations and lifecycle forwarding**

Delete:

~~~swift
.animation(.easeInOut(duration: 0.20), value: model.selectedID)
~~~

Replace the conditional upload button with a local layer:

~~~swift
private func uploadLayer(safeAreaBottom: CGFloat) -> some View {
    ZStack {
        if model.selectedVideo != nil {
            uploadButton
                .padding(.horizontal, Metrics.actionHorizontalMargin)
                .padding(
                    .bottom,
                    Metrics.actionBottomPadding(
                        safeAreaInset: safeAreaBottom
                    )
                )
                .transition(.opacity)
        }
    }
    .animation(
        .easeInOut(duration: 0.20),
        value: model.selectedVideo != nil
    )
}
~~~

Replace the existing root-ZStack conditional block:

~~~swift
if model.selectedVideo != nil {
    uploadButton
        .padding(.horizontal, Metrics.actionHorizontalMargin)
        .padding(
            .bottom,
            Metrics.actionBottomPadding(
                safeAreaInset: geometry.safeAreaInsets.bottom
            )
        )
        .transition(.opacity)
}
~~~

with this single layer call:

~~~swift
uploadLayer(safeAreaBottom: geometry.safeAreaInsets.bottom)
~~~

Then insert these modifiers immediately after the existing
`.task { await model.load() }` and before the existing scene-phase `.onChange`:

~~~swift
.onReceive(
    NotificationCenter.default.publisher(
        for: UIApplication.didReceiveMemoryWarningNotification
    )
) { _ in
    Task { await model.handleMemoryWarning() }
}
.onDisappear {
    Task { await model.endAlbum() }
}
~~~

Do not edit the existing scene-phase `.onChange`, Photos `.alert`,
`permissionBinding`, or `uploadButton` action/label; this task changes only the
animation layer and the two lifecycle-forwarding modifiers shown above.

- [ ] **Step 6: Run all focused Album suites**

~~~bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -only-testing:MavioTests/AlbumThumbnailLoaderTests \
  -only-testing:MavioTests/PhotoKitAlbumThumbnailAdapterTests \
  -only-testing:MavioTests/PhotoLibraryVideoServiceTests \
  -only-testing:MavioTests/AlbumPickerModelTests \
  -only-testing:MavioTests/AlbumVideoCellTests \
  -only-testing:MavioTests/MavioUITests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all selected tests pass with zero failures.

- [ ] **Step 7: Build and run the full regression suite**

~~~bash
xcodebuild build-for-testing -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected:

- build-for-testing succeeds;
- all new/focused tests pass;
- no failure is added beyond the documented two pre-existing NetworkWiringTests failures;
- skipped count does not increase beyond the documented single skip.

- [ ] **Step 8: Perform the real-device Album checklist**

Use a Debug build on a device with a large mixed local/iCloud video library:

1. Open Album and confirm only mounted covers request directly while the first viewport and one viewport on each side preheat.
2. Confirm covers appear independently as previews and upgrade without moving selection/cloud/duration overlays.
3. Fast-scroll up/down and confirm no wrong-image flashback, stale cover, overlay jump, or continuously increasing memory.
4. Select black, portrait, landscape, preview, and final Cells; confirm the selection center remains side - 18, 18.
5. Select an iCloud-only video and confirm the Album path calls no source-transfer API before Upload.
6. Tap Upload and confirm provisional Session creation/navigation behavior remains unchanged.

- [ ] **Step 9: Commit integration**

~~~bash
git add Mavio/Features/Analysis/VideoPickerView.swift \
  Mavio/Features/Analysis/AlbumPickerModel.swift \
  MavioTests/MavioUITests.swift
git diff --cached --check
git commit -m "fix(ios): stabilize and lazy-load album grid"
~~~

- [ ] **Step 10: Inspect final scope**

~~~bash
git status --short
git log --oneline 6381638..HEAD
git diff --stat 6381638..HEAD
~~~

Expected: only files named in this plan, files named in the separately approved
Debug identity plan, and the three approved design/plan documents under
`docs/superpowers/{specs,plans}/2026-07-15-*` appear; no generated DerivedData,
result bundle, project-file churn, or unrelated user work appears.
