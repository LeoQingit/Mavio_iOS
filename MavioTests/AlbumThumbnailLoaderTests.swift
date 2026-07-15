import CoreGraphics
import XCTest
@testable import Mavio

final class AlbumThumbnailLoaderTests: XCTestCase {
    func testBackToBackCallbacksPreservePreviewThenFinalOrder() async throws {
        for iteration in 0..<100 {
            let adapter = ThumbnailAdapterProbe(delaysRequestIDs: true)
            let loader = AlbumThumbnailLoader(adapter: adapter)
            let identifier = "asset-\(iteration)"
            let stream = await loader.updates(
                for: identifier,
                targetPixelSize: CGSize(width: 360, height: 360)
            )
            try await adapter.waitForRequests(1)

            await adapter.emit(
                identifier: identifier,
                results: [
                    AlbumThumbnailPhotoKitResult(
                        data: Data([1]),
                        isDegraded: true,
                        isCancelled: false,
                        hasError: false
                    ),
                    AlbumThumbnailPhotoKitResult(
                        data: Data([2]),
                        isDegraded: false,
                        isCancelled: false,
                        hasError: false
                    )
                ]
            )
            let updates: [AlbumThumbnailUpdate]
            do {
                updates = try await withTimeout("back-to-back callbacks") {
                    var values: [AlbumThumbnailUpdate] = []
                    for await update in stream {
                        values.append(update)
                    }
                    return values
                }
            } catch {
                await adapter.releaseRequestIDs()
                throw error
            }
            await adapter.releaseRequestIDs()
            XCTAssertEqual(
                updates,
                [
                    AlbumThumbnailUpdate(data: Data([1]), quality: .preview),
                    AlbumThumbnailUpdate(data: Data([2]), quality: .final)
                ],
                "iteration \(iteration)"
            )
        }
    }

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
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequests(1)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let previewValue = try await next("preview", from: updates)
        let preview = try XCTUnwrap(previewValue)
        XCTAssertEqual(preview, AlbumThumbnailUpdate(data: Data([1]), quality: .preview))

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([2]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )
        let finalValue = try await next("final", from: updates)
        let final = try XCTUnwrap(finalValue)
        XCTAssertEqual(final, AlbumThumbnailUpdate(data: Data([2]), quality: .final))
        let terminal = try await next("terminal", from: updates)
        XCTAssertNil(terminal)
    }

    func testCachedPreviewIsImmediateWhileSharedFinalWorkContinues() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let firstStream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let firstUpdates = ThumbnailUpdateProbe(firstStream)
        try await adapter.waitForRequests(1)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let firstPreviewValue = try await next("first preview", from: firstUpdates)
        let firstPreview = try XCTUnwrap(firstPreviewValue)
        XCTAssertEqual(firstPreview, AlbumThumbnailUpdate(data: Data([1]), quality: .preview))

        let secondStream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let secondUpdates = ThumbnailUpdateProbe(secondStream)
        let secondPreviewValue = try await next("cached preview", from: secondUpdates)
        let secondPreview = try XCTUnwrap(secondPreviewValue)
        XCTAssertEqual(secondPreview, firstPreview)
        let requestCount = await adapter.requestCount
        XCTAssertEqual(requestCount, 1)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([2]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )
        let secondFinalValue = try await next("shared final", from: secondUpdates)
        let secondFinal = try XCTUnwrap(secondFinalValue)
        XCTAssertEqual(secondFinal, AlbumThumbnailUpdate(data: Data([2]), quality: .final))
    }

    func testDifferentKeysDeliverIndependentPreviews() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let firstStream = await loader.updates(
            for: "first",
            targetPixelSize: targetPixelSize
        )
        let secondStream = await loader.updates(
            for: "second",
            targetPixelSize: targetPixelSize
        )
        let firstUpdates = ThumbnailUpdateProbe(firstStream)
        let secondUpdates = ThumbnailUpdateProbe(secondStream)
        try await adapter.waitForRequests(2)

        await adapter.emit(
            identifier: "first",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        await adapter.emit(
            identifier: "second",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([2]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )

        let firstPreviewValue = try await next("first-key preview", from: firstUpdates)
        let secondPreviewValue = try await next("second-key preview", from: secondUpdates)
        let firstPreview = try XCTUnwrap(firstPreviewValue)
        let secondPreview = try XCTUnwrap(secondPreviewValue)
        XCTAssertEqual(firstPreview, AlbumThumbnailUpdate(data: Data([1]), quality: .preview))
        XCTAssertEqual(secondPreview, AlbumThumbnailUpdate(data: Data([2]), quality: .preview))
        let requestCount = await adapter.requestCount
        XCTAssertEqual(requestCount, 2)
    }

    func testSameKeySharesOneRequestAndOneCancellationDoesNotStopTheOther() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let firstStream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let secondStream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let firstUpdates = ThumbnailUpdateProbe(firstStream)
        let secondUpdates = ThumbnailUpdateProbe(secondStream)
        let firstConsumer = Task {
            await firstUpdates.next()
        }
        try await adapter.waitForRequests(1)
        let requestID = try await adapter.requestID(for: "asset")

        firstConsumer.cancel()
        let cancelledFirstValue = try await boundedValue(
            "first subscriber cancellation",
            of: firstConsumer
        )
        XCTAssertNil(cancelledFirstValue)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let remainingPreview = try await next("remaining subscriber preview", from: secondUpdates)
        XCTAssertEqual(
            remainingPreview,
            AlbumThumbnailUpdate(data: Data([1]), quality: .preview)
        )
        let cancellationsAfterFirst = await adapter.cancelledRequestIDs
        XCTAssertEqual(cancellationsAfterFirst, [])

        let remainingConsumer = Task {
            await secondUpdates.next()
        }
        remainingConsumer.cancel()
        let cancelledRemainingValue = try await boundedValue(
            "remaining subscriber cancellation",
            of: remainingConsumer
        )
        XCTAssertNil(cancelledRemainingValue)
        try await adapter.waitForCancellations(1)
        let cancelledRequestIDs = await adapter.cancelledRequestIDs
        XCTAssertEqual(cancelledRequestIDs, [requestID])
    }

    func testCancellationBeforeRequestIDReturnsCancelsTheLateInstalledID() async throws {
        let adapter = ThumbnailAdapterProbe(delaysRequestIDs: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let consumer = Task {
            let stream = await loader.updates(
                for: "asset",
                targetPixelSize: CGSize(width: 360, height: 360)
            )
            return await ThumbnailUpdateProbe(stream).next()
        }
        try await adapter.waitForRequests(1)
        let requestID = try await adapter.requestID(for: "asset")

        consumer.cancel()
        let cancelledValue = try await boundedValue(
            "subscriber cancellation before request ID",
            of: consumer
        )
        XCTAssertNil(cancelledValue)
        await adapter.releaseRequestIDs()
        try await adapter.waitForCancellations(1)

        let cancelledRequestIDs = await adapter.cancelledRequestIDs
        XCTAssertEqual(cancelledRequestIDs, [requestID])
    }

    func testLateCallbackCannotReachReplacementStream() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let oldConsumer = Task {
            let stream = await loader.updates(
                for: "asset",
                targetPixelSize: targetPixelSize
            )
            return await ThumbnailUpdateProbe(stream).next()
        }
        try await adapter.waitForRequests(1)
        let oldRequestID = try await adapter.requestID(for: "asset")
        oldConsumer.cancel()
        let cancelledValue = try await boundedValue(
            "old subscriber cancellation",
            of: oldConsumer
        )
        XCTAssertNil(cancelledValue)
        try await adapter.waitForCancellations(1)

        let replacementStream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let replacementUpdates = ThumbnailUpdateProbe(replacementStream)
        try await adapter.waitForRequests(2)
        let replacementRequestID = try await adapter.requestID(for: "asset")

        await adapter.emitLateCallback(
            requestID: oldRequestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([9]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )
        await adapter.emit(
            requestID: replacementRequestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([2]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )

        let replacementFinalValue = try await next(
            "replacement final",
            from: replacementUpdates
        )
        let replacementFinal = try XCTUnwrap(replacementFinalValue)
        XCTAssertEqual(
            replacementFinal,
            AlbumThumbnailUpdate(data: Data([2]), quality: .final)
        )
    }

    func testFailureAfterPreviewRetainsPreview() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequests(1)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let previewValue = try await next("preview before failure", from: updates)
        let preview = try XCTUnwrap(previewValue)
        XCTAssertEqual(preview, AlbumThumbnailUpdate(data: Data([1]), quality: .preview))

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: nil,
                isDegraded: false,
                isCancelled: false,
                hasError: true
            )
        )
        let terminal = try await next("failure terminal", from: updates)
        XCTAssertNil(terminal)
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(cachedData, Data([1]))
    }

    func testFailureWithoutOutputLeavesNoCachedData() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequests(1)

        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: nil,
                isDegraded: false,
                isCancelled: false,
                hasError: true
            )
        )

        let terminal = try await next("failure without output", from: updates)
        XCTAssertNil(terminal)
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertNil(cachedData)
    }

    func testInvalidKeyFinishesWithoutRequestOrCachedData() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)

        let terminal = try await next("invalid key terminal", from: updates)
        XCTAssertNil(terminal)
        let cachedData = await loader.bestAvailableData(
            for: "",
            targetPixelSize: targetPixelSize
        )
        XCTAssertNil(cachedData)
        let requestCount = await adapter.requestCount
        XCTAssertEqual(requestCount, 0)
    }

    func testDegradedCallbackAfterFinalCannotDowngradeCacheOrDelivery() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        try await adapter.waitForRequests(1)

        await adapter.emit(
            identifier: "asset",
            results: [
                AlbumThumbnailPhotoKitResult(
                    data: Data([2]),
                    isDegraded: false,
                    isCancelled: false,
                    hasError: false
                ),
                AlbumThumbnailPhotoKitResult(
                    data: Data([1]),
                    isDegraded: true,
                    isCancelled: false,
                    hasError: false
                )
            ]
        )

        let delivered = try await withTimeout("final then degraded callbacks") {
            var values: [AlbumThumbnailUpdate] = []
            for await update in stream {
                values.append(update)
            }
            return values
        }
        XCTAssertEqual(
            delivered,
            [AlbumThumbnailUpdate(data: Data([2]), quality: .final)]
        )
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(cachedData, Data([2]))
    }

    func testTargetUsesCeiledPointSideTimesDisplayScale() {
        XCTAssertEqual(
            AlbumThumbnailTarget.pixelSize(cellPointSide: 119.2, displayScale: 3),
            CGSize(width: 358, height: 358)
        )
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 0, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: .infinity, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 120, displayScale: 0))
    }

    func testTargetRejectsOverflowAndUnderflow() {
        XCTAssertNil(
            AlbumThumbnailTarget.pixelSize(
                cellPointSide: .greatestFiniteMagnitude,
                displayScale: 2
            )
        )
        XCTAssertNil(
            AlbumThumbnailTarget.pixelSize(
                cellPointSide: .leastNonzeroMagnitude,
                displayScale: 0.5
            )
        )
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

    func testKeyRejectsEmptyIdentifierAndUnrepresentableDimensions() {
        XCTAssertNil(
            AlbumThumbnailKey(
                identifier: "",
                targetPixelSize: CGSize(width: 1, height: 1)
            )
        )
        XCTAssertNil(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: CGFloat.greatestFiniteMagnitude, height: 1)
            )
        )
    }

    func testKeyRoundsFractionalDimensionsUp() throws {
        let key = try XCTUnwrap(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: 1.1, height: 2.9)
            )
        )

        XCTAssertEqual(key.targetPixelSize, CGSize(width: 2, height: 3))
    }
}

private actor ThumbnailAdapterProbe: AlbumThumbnailPhotoKitAdapting {
    private struct Request {
        let identifier: String
        let targetPixelSize: CGSize
        let callback: @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    }

    private var nextRequestID: Int32 = 1
    private var requests: [Int32: Request] = [:]
    private var requestIDsReleased = false
    private var cancelledRequestIDSet: Set<Int32> = []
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
        if delaysRequestIDs {
            while !requestIDsReleased {
                do {
                    try await Task.sleep(for: .milliseconds(1))
                } catch {
                    return nil
                }
            }
        }
        return requestID
    }

    func cancelImageRequest(_ requestID: Int32) {
        cancelledRequestIDs.append(requestID)
        cancelledRequestIDSet.insert(requestID)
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
        guard !cancelledRequestIDSet.contains(requestID) else { return }
        requests[requestID]?.callback(result)
    }

    func emitLateCallback(requestID: Int32, result: AlbumThumbnailPhotoKitResult) {
        requests[requestID]?.callback(result)
    }

    func emit(identifier: String, result: AlbumThumbnailPhotoKitResult) {
        guard let requestID = latestActiveRequestID(for: identifier) else { return }
        requests[requestID]?.callback(result)
    }

    func emit(identifier: String, results: [AlbumThumbnailPhotoKitResult]) {
        guard let requestID = latestActiveRequestID(for: identifier),
              let request = requests[requestID] else { return }
        results.forEach { request.callback($0) }
    }

    func releaseRequestIDs() {
        requestIDsReleased = true
    }

    func requestID(for identifier: String) throws -> Int32 {
        guard let requestID = requests
            .filter({ $0.value.identifier == identifier })
            .map(\.key)
            .max()
        else {
            throw ThumbnailTestError.missingRequest(identifier)
        }
        return requestID
    }

    func waitForRequests(_ count: Int) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while requests.count < count {
            guard clock.now < deadline else {
                throw ThumbnailTestError.timedOut("\(count) requests")
            }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    func waitForCancellations(_ count: Int) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while cancelledRequestIDs.count < count {
            guard clock.now < deadline else {
                throw ThumbnailTestError.timedOut("\(count) cancellations")
            }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    private func latestActiveRequestID(for identifier: String) -> Int32? {
        requests
            .filter {
                $0.value.identifier == identifier
                    && !cancelledRequestIDSet.contains($0.key)
            }
            .map(\.key)
            .max()
    }
}

private struct ThumbnailCacheCall: Equatable, Sendable {
    let identifiers: [String]
    let targetPixelSize: CGSize
}

private enum ThumbnailTestError: Error {
    case timedOut(String)
    case missingRequest(String)
}

private actor ThumbnailUpdateProbe<Element: Sendable> {
    private var iterator: AsyncStream<Element>.AsyncIterator

    init(_ stream: AsyncStream<Element>) {
        iterator = stream.makeAsyncIterator()
    }

    func next() async -> Element? {
        var iterator = iterator
        let value = await iterator.next()
        self.iterator = iterator
        return value
    }
}

private func withTimeout<Value: Sendable>(
    _ label: String,
    operation: @escaping @Sendable () async -> Value
) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask(operation: operation)
        group.addTask {
            try await Task.sleep(for: .seconds(2))
            throw ThumbnailTestError.timedOut(label)
        }
        let value = try await group.next()!
        group.cancelAll()
        return value
    }
}

private func next<Element: Sendable>(
    _ label: String,
    from probe: ThumbnailUpdateProbe<Element>
) async throws -> Element? {
    try await withTimeout(label) {
        await probe.next()
    }
}

private func boundedValue<Value: Sendable>(
    _ label: String,
    of task: Task<Value, Never>
) async throws -> Value {
    try await withTaskCancellationHandler {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask {
                await task.value
            }
            group.addTask {
                try await Task.sleep(for: .seconds(2))
                task.cancel()
                throw ThumbnailTestError.timedOut(label)
            }
            defer {
                task.cancel()
                group.cancelAll()
            }
            return try await group.next()!
        }
    } onCancel: {
        task.cancel()
    }
}
