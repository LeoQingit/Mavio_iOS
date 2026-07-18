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

    func testCachedFinalReturnsWithoutAnotherPhotoKitRequest() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        try await completeFinal(
            identifier: "asset",
            data: Data([2]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )

        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)

        let cachedFinal = try await next("cached final", from: updates)
        XCTAssertEqual(
            cachedFinal,
            AlbumThumbnailUpdate(data: Data([2]), quality: .final)
        )
        let terminal = try await next("cached final terminal", from: updates)
        XCTAssertNil(terminal)
        let requestCount = await adapter.requestCount
        XCTAssertEqual(requestCount, 1)
    }

    func testCostLimitEvictsTheLeastRecentlyUsedPayload() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter, cacheCostLimit: 3)
        let targetPixelSize = CGSize(width: 360, height: 360)
        XCTAssertEqual(
            AlbumThumbnailLoader.defaultCacheCostLimit,
            48 * 1024 * 1024
        )

        try await completeFinal(
            identifier: "first",
            data: Data([1, 1]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )
        try await completeFinal(
            identifier: "second",
            data: Data([2, 2]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )

        let firstData = await loader.bestAvailableData(
            for: "first",
            targetPixelSize: targetPixelSize
        )
        let secondData = await loader.bestAvailableData(
            for: "second",
            targetPixelSize: targetPixelSize
        )
        XCTAssertNil(firstData)
        XCTAssertEqual(secondData, Data([2, 2]))
    }

    func testCacheReadRefreshesLeastRecentlyUsedOrder() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter, cacheCostLimit: 4)
        let targetPixelSize = CGSize(width: 360, height: 360)
        try await completeFinal(
            identifier: "a",
            data: Data([1, 1]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )
        try await completeFinal(
            identifier: "b",
            data: Data([2, 2]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )
        let refreshedA = await loader.bestAvailableData(
            for: "a",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(refreshedA, Data([1, 1]))

        try await completeFinal(
            identifier: "c",
            data: Data([3, 3]),
            targetPixelSize: targetPixelSize,
            loader: loader,
            adapter: adapter
        )

        let b = await loader.bestAvailableData(
            for: "b",
            targetPixelSize: targetPixelSize
        )
        let a = await loader.bestAvailableData(
            for: "a",
            targetPixelSize: targetPixelSize
        )
        let c = await loader.bestAvailableData(
            for: "c",
            targetPixelSize: targetPixelSize
        )
        XCTAssertNil(b)
        XCTAssertEqual(a, Data([1, 1]))
        XCTAssertEqual(c, Data([3, 3]))
    }

    func testZeroAndNegativeCostLimitsDeliverWithoutCaching() async throws {
        let targetPixelSize = CGSize(width: 360, height: 360)
        for limit in [0, -1] {
            let adapter = ThumbnailAdapterProbe()
            let loader = AlbumThumbnailLoader(
                adapter: adapter,
                cacheCostLimit: limit
            )
            try await completeFinal(
                identifier: "asset-\(limit)",
                data: Data([1]),
                targetPixelSize: targetPixelSize,
                loader: loader,
                adapter: adapter
            )
            let data = await loader.bestAvailableData(
                for: "asset-\(limit)",
                targetPixelSize: targetPixelSize
            )
            XCTAssertNil(data, "limit \(limit)")
        }
    }

    func testUpdatePreheatReturnsOnlyAfterCachingOperationCompletes() async throws {
        let adapter = ThumbnailAdapterProbe(blocksCacheOperations: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let completion = AsyncCompletionProbe()
        let task = Task {
            await loader.updatePreheat(
                AlbumThumbnailViewport(
                    orderedIdentifiers: ["asset"],
                    visibleRange: 0..<1,
                    itemsPerViewport: 1,
                    targetPixelSize: CGSize(width: 360, height: 360)
                )
            )
            await completion.markComplete()
        }
        try await adapter.waitForCacheOperationEntries(1)

        let completedWhileBlocked = await completion.waitUntilComplete(
            for: .milliseconds(100)
        )
        XCTAssertFalse(completedWhileBlocked)

        await adapter.releaseCacheOperations()
        _ = try await boundedValue("preheat completion", of: task)
        let completed = await completion.isComplete
        XCTAssertTrue(completed)
    }

    func testSameViewportUpdateWaitsForPendingPreheatTail() async throws {
        let adapter = ThumbnailAdapterProbe(blocksCacheOperations: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let viewport = AlbumThumbnailViewport(
            orderedIdentifiers: ["asset"],
            visibleRange: 0..<1,
            itemsPerViewport: 1,
            targetPixelSize: CGSize(width: 360, height: 360)
        )
        let first = Task { await loader.updatePreheat(viewport) }
        try await adapter.waitForCacheOperationEntries(1)

        let completion = AsyncCompletionProbe()
        let second = Task {
            await loader.updatePreheat(viewport)
            await completion.markComplete()
        }
        let completedWhileBlocked = await completion.waitUntilComplete(
            for: .milliseconds(100)
        )
        XCTAssertFalse(completedWhileBlocked)

        await adapter.releaseCacheOperations()
        _ = try await boundedValue("first same-viewport update", of: first)
        _ = try await boundedValue("second same-viewport update", of: second)
        let completed = await completion.isComplete
        XCTAssertTrue(completed)
    }

    func testRepeatedNilViewportWaitsForPendingStopTail() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let viewport = AlbumThumbnailViewport(
            orderedIdentifiers: ["asset"],
            visibleRange: 0..<1,
            itemsPerViewport: 1,
            targetPixelSize: CGSize(width: 360, height: 360)
        )
        await loader.updatePreheat(viewport)
        await adapter.suspendCacheOperations()
        let first = Task { await loader.updatePreheat(nil) }
        try await adapter.waitForCacheOperationEntries(1)

        let completion = AsyncCompletionProbe()
        let second = Task {
            await loader.updatePreheat(nil)
            await completion.markComplete()
        }
        let completedWhileBlocked = await completion.waitUntilComplete(
            for: .milliseconds(100)
        )
        XCTAssertFalse(completedWhileBlocked)

        await adapter.releaseCacheOperations()
        _ = try await boundedValue("first nil-viewport update", of: first)
        _ = try await boundedValue("second nil-viewport update", of: second)
        let completed = await completion.isComplete
        XCTAssertTrue(completed)
    }

    func testMemoryWarningReturnsOnlyAfterStopAllCompletes() async throws {
        let adapter = ThumbnailAdapterProbe(blocksCacheOperations: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let completion = AsyncCompletionProbe()
        let task = Task {
            await loader.handleMemoryWarning()
            await completion.markComplete()
        }
        try await adapter.waitForCacheOperationEntries(1)

        let completedWhileBlocked = await completion.waitUntilComplete(
            for: .milliseconds(100)
        )
        XCTAssertFalse(completedWhileBlocked)

        await adapter.releaseCacheOperations()
        _ = try await boundedValue("memory-warning completion", of: task)
        let completed = await completion.isComplete
        XCTAssertTrue(completed)
    }

    func testPreheatExpandsOneViewportAndSendsOnlyOrderedDeltas() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let identifiers = (0...11).map(String.init)
        let targetPixelSize = CGSize(width: 360, height: 360)

        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: identifiers,
                visibleRange: 3..<6,
                itemsPerViewport: 3,
                targetPixelSize: targetPixelSize
            )
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: identifiers,
                visibleRange: 6..<9,
                itemsPerViewport: 3,
                targetPixelSize: targetPixelSize
            )
        )
        let starts = await adapter.starts
        let stops = await adapter.stops
        XCTAssertEqual(
            starts,
            [
                ThumbnailCacheCall(
                    identifiers: Array(identifiers[0..<9]),
                    targetPixelSize: targetPixelSize
                ),
                ThumbnailCacheCall(
                    identifiers: Array(identifiers[9..<12]),
                    targetPixelSize: targetPixelSize
                )
            ]
        )
        XCTAssertEqual(
            stops,
            [
                ThumbnailCacheCall(
                    identifiers: Array(identifiers[0..<3]),
                    targetPixelSize: targetPixelSize
                )
            ]
        )
    }

    func testMemoryWarningClearsCacheAndPreheatWithoutCancellingDirectRequest() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "direct",
            targetPixelSize: targetPixelSize
        )
        let consumer = Task { await ThumbnailUpdateProbe(stream).next() }
        try await adapter.waitForRequest(
            identifier: "direct",
            targetPixelSize: targetPixelSize
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["preheat"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: targetPixelSize
            )
        )
        await loader.handleMemoryWarning()

        let stopAllCount = await adapter.stopAllCount
        let cancellations = await adapter.cancelledRequestIDs
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertEqual(cancellations, [])

        consumer.cancel()
        let cancelledValue = try await boundedValue(
            "direct request cancellation",
            of: consumer
        )
        XCTAssertNil(cancelledValue)
    }

    func testFinalCannotBeDowngradedByLatePreview() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: targetPixelSize
        )
        let requestID = try await adapter.requestID(
            for: "asset",
            targetPixelSize: targetPixelSize
        )

        await adapter.emit(
            requestID: requestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([2]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )
        let final = try await next("final", from: updates)
        XCTAssertEqual(
            final,
            AlbumThumbnailUpdate(data: Data([2]), quality: .final)
        )
        let terminal = try await next("final terminal", from: updates)
        XCTAssertNil(terminal)

        await adapter.emitLateCallback(
            requestID: requestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let data = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(data, Data([2]))
    }

    func testOversizedPayloadIsDeliveredButNotCached() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter, cacheCostLimit: 1)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: targetPixelSize
        )
        await adapter.emit(
            identifier: "asset",
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1, 2]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )

        let final = try await next("oversized final", from: updates)
        XCTAssertEqual(
            final,
            AlbumThumbnailUpdate(data: Data([1, 2]), quality: .final)
        )
        let data = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertNil(data)
    }

    func testTargetSizeChangeStopsOldStartsNewAndClearsOldSizeCache() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let oldSize = CGSize(width: 360, height: 360)
        let newSize = CGSize(width: 480, height: 480)
        try await completeFinal(
            identifier: "asset",
            data: Data([1]),
            targetPixelSize: oldSize,
            loader: loader,
            adapter: adapter
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["asset"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: oldSize
            )
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["asset"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: newSize
            )
        )
        let starts = await adapter.starts
        let stops = await adapter.stops
        XCTAssertEqual(
            starts,
            [
                ThumbnailCacheCall(identifiers: ["asset"], targetPixelSize: oldSize),
                ThumbnailCacheCall(identifiers: ["asset"], targetPixelSize: newSize)
            ]
        )
        XCTAssertEqual(
            stops,
            [ThumbnailCacheCall(identifiers: ["asset"], targetPixelSize: oldSize)]
        )
        let oldData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: oldSize
        )
        XCTAssertNil(oldData)
    }

    func testLateOldSizeFinalAfterTargetChangeIsDeliveredButNotRecached() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let oldSize = CGSize(width: 360, height: 360)
        let newSize = CGSize(width: 480, height: 480)
        let oldStream = await loader.updates(
            for: "old",
            targetPixelSize: oldSize
        )
        let oldUpdates = ThumbnailUpdateProbe(oldStream)
        try await adapter.waitForRequest(identifier: "old", targetPixelSize: oldSize)
        let oldRequestID = try await adapter.requestID(
            for: "old",
            targetPixelSize: oldSize
        )

        let newStream = await loader.updates(
            for: "new",
            targetPixelSize: newSize
        )
        let newConsumer = Task { await ThumbnailUpdateProbe(newStream).next() }
        try await adapter.waitForRequest(identifier: "new", targetPixelSize: newSize)
        await adapter.emit(
            requestID: oldRequestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: false,
                isCancelled: false,
                hasError: false
            )
        )

        let oldFinal = try await next("late old-size final", from: oldUpdates)
        XCTAssertEqual(
            oldFinal,
            AlbumThumbnailUpdate(data: Data([1]), quality: .final)
        )
        let oldData = await loader.bestAvailableData(
            for: "old",
            targetPixelSize: oldSize
        )
        XCTAssertNil(oldData)

        newConsumer.cancel()
        let cancelledValue = try await boundedValue(
            "new-size request cancellation",
            of: newConsumer
        )
        XCTAssertNil(cancelledValue)
    }

    func testCancelledQueuedOldSizeRequestCannotRevertNewCacheTarget() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let oldSize = CGSize(width: 360, height: 360)
        let newSize = CGSize(width: 480, height: 480)
        let finalData = Data([9])
        try await completeFinal(
            identifier: "asset",
            data: finalData,
            targetPixelSize: newSize,
            loader: loader,
            adapter: adapter
        )
        let gate = ThumbnailNonCooperativeGate()
        let cancelledRequest = Task {
            await gate.wait()
            return await loader.updates(
                for: "asset",
                targetPixelSize: oldSize
            )
        }
        await gate.waitUntilEntered()

        cancelledRequest.cancel()
        await gate.release()
        _ = await cancelledRequest.value

        let requestCount = await adapter.requestCount
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: newSize
        )
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(cachedData, finalData)
    }

    func testNilViewportStopsCurrentRange() async throws {
        let adapter = ThumbnailAdapterProbe()
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["a", "b"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: targetPixelSize
            )
        )
        await loader.updatePreheat(nil)

        let stops = await adapter.stops
        XCTAssertEqual(
            stops,
            [
                ThumbnailCacheCall(
                    identifiers: ["a", "b"],
                    targetPixelSize: targetPixelSize
                )
            ]
        )
    }

    func testInvalidateCancelsDirectStopsMatchingPreheatAndClearsEverySize() async throws {
        let adapter = ThumbnailAdapterProbe(delaysRequestIDs: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: targetPixelSize
        )
        let requestID = try await adapter.requestID(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        await adapter.emit(
            requestID: requestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let preview = try await next("preview before invalidation", from: updates)
        XCTAssertEqual(
            preview,
            AlbumThumbnailUpdate(data: Data([1]), quality: .preview)
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["asset", "keep"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: targetPixelSize
            )
        )
        await loader.invalidate(["asset"])
        let terminal = try await next("invalidation terminal", from: updates)
        XCTAssertNil(terminal)
        await adapter.releaseRequestIDs()
        try await adapter.waitForCancellations(1)

        let cancellations = await adapter.cancelledRequestIDs
        let stops = await adapter.stops
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(cancellations, [requestID])
        XCTAssertEqual(
            stops.last,
            ThumbnailCacheCall(
                identifiers: ["asset"],
                targetPixelSize: targetPixelSize
            )
        )
        XCTAssertNil(cachedData)
    }

    func testInvalidateQueuesStopBeforeCancellationReentrancyCanRestartPreheat() async throws {
        let adapter = ThumbnailAdapterProbe(blocksCancellations: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let viewport = AlbumThumbnailViewport(
            orderedIdentifiers: ["asset"],
            visibleRange: 0..<1,
            itemsPerViewport: 1,
            targetPixelSize: CGSize(width: 360, height: 360)
        )
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: viewport.targetPixelSize
        )
        _ = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: viewport.targetPixelSize
        )
        await loader.updatePreheat(viewport)

        let invalidation = Task { await loader.invalidate(["asset"]) }
        try await adapter.waitForCancellationEntries(1)
        await loader.updatePreheat(viewport)
        await adapter.releaseCancellations()
        _ = try await boundedValue("invalidation completion", of: invalidation)
        await loader.updatePreheat(viewport)

        let operations = await adapter.cacheOperations
        XCTAssertEqual(
            operations,
            [
                .start(.init(
                    identifiers: ["asset"],
                    targetPixelSize: viewport.targetPixelSize
                )),
                .stop(.init(
                    identifiers: ["asset"],
                    targetPixelSize: viewport.targetPixelSize
                )),
                .start(.init(
                    identifiers: ["asset"],
                    targetPixelSize: viewport.targetPixelSize
                ))
            ]
        )
    }

    func testSameViewportRebuildsAfterMemoryWarning() async throws {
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
        let adapter = ThumbnailAdapterProbe(delaysRequestIDs: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let targetPixelSize = CGSize(width: 360, height: 360)
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        let updates = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: targetPixelSize
        )
        let requestID = try await adapter.requestID(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        await adapter.emit(
            requestID: requestID,
            result: AlbumThumbnailPhotoKitResult(
                data: Data([1]),
                isDegraded: true,
                isCancelled: false,
                hasError: false
            )
        )
        let preview = try await next("preview before reset", from: updates)
        XCTAssertEqual(
            preview,
            AlbumThumbnailUpdate(data: Data([1]), quality: .preview)
        )
        await loader.updatePreheat(
            AlbumThumbnailViewport(
                orderedIdentifiers: ["preheat"],
                visibleRange: 0..<1,
                itemsPerViewport: 1,
                targetPixelSize: targetPixelSize
            )
        )
        await loader.reset()
        let terminal = try await next("reset terminal", from: updates)
        XCTAssertNil(terminal)
        await adapter.releaseRequestIDs()
        try await adapter.waitForCancellations(1)

        let cancellations = await adapter.cancelledRequestIDs
        let stopAllCount = await adapter.stopAllCount
        let cachedData = await loader.bestAvailableData(
            for: "asset",
            targetPixelSize: targetPixelSize
        )
        XCTAssertEqual(cancellations, [requestID])
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertNil(cachedData)
    }

    func testResetQueuesStopAllBeforeCancellationReentrancyCanRestartPreheat() async throws {
        let adapter = ThumbnailAdapterProbe(blocksCancellations: true)
        let loader = AlbumThumbnailLoader(adapter: adapter)
        let viewport = AlbumThumbnailViewport(
            orderedIdentifiers: ["asset"],
            visibleRange: 0..<1,
            itemsPerViewport: 1,
            targetPixelSize: CGSize(width: 360, height: 360)
        )
        let stream = await loader.updates(
            for: "asset",
            targetPixelSize: viewport.targetPixelSize
        )
        _ = ThumbnailUpdateProbe(stream)
        try await adapter.waitForRequest(
            identifier: "asset",
            targetPixelSize: viewport.targetPixelSize
        )
        await loader.updatePreheat(viewport)

        let reset = Task { await loader.reset() }
        try await adapter.waitForCancellationEntries(1)
        await loader.updatePreheat(viewport)
        await adapter.releaseCancellations()
        _ = try await boundedValue("reset completion", of: reset)
        await loader.updatePreheat(viewport)

        let operations = await adapter.cacheOperations
        XCTAssertEqual(
            operations,
            [
                .start(.init(
                    identifiers: ["asset"],
                    targetPixelSize: viewport.targetPixelSize
                )),
                .stopAll,
                .start(.init(
                    identifiers: ["asset"],
                    targetPixelSize: viewport.targetPixelSize
                ))
            ]
        )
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
    private var cacheOperationsBlocking: Bool
    private let blocksCancellations: Bool
    private var cacheOperationsReleased = false
    private var cacheOperationEntries = 0
    private var cancellationsReleased = false
    private var cancellationEntries = 0
    private(set) var cancelledRequestIDs: [Int32] = []
    private(set) var starts: [ThumbnailCacheCall] = []
    private(set) var stops: [ThumbnailCacheCall] = []
    private(set) var stopAllCount = 0
    private(set) var cacheOperations: [ThumbnailCacheOperation] = []

    init(
        delaysRequestIDs: Bool = false,
        blocksCacheOperations: Bool = false,
        blocksCancellations: Bool = false
    ) {
        self.delaysRequestIDs = delaysRequestIDs
        cacheOperationsBlocking = blocksCacheOperations
        self.blocksCancellations = blocksCancellations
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

    func cancelImageRequest(_ requestID: Int32) async {
        cancelledRequestIDs.append(requestID)
        cancelledRequestIDSet.insert(requestID)
        await blockCancellationIfNeeded()
    }

    func startCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async {
        let call = ThumbnailCacheCall(
            identifiers: identifiers,
            targetPixelSize: targetPixelSize
        )
        starts.append(call)
        cacheOperations.append(.start(call))
        await blockCacheOperationIfNeeded()
    }

    func stopCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async {
        let call = ThumbnailCacheCall(
            identifiers: identifiers,
            targetPixelSize: targetPixelSize
        )
        stops.append(call)
        cacheOperations.append(.stop(call))
        await blockCacheOperationIfNeeded()
    }

    func stopCachingImagesForAllAssets() async {
        stopAllCount += 1
        cacheOperations.append(.stopAll)
        await blockCacheOperationIfNeeded()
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

    func requestID(
        for identifier: String,
        targetPixelSize: CGSize
    ) throws -> Int32 {
        guard let requestID = requests.first(where: {
            $0.value.identifier == identifier
                && $0.value.targetPixelSize == targetPixelSize
        })?.key else {
            throw ThumbnailTestError.missingRequest(identifier)
        }
        return requestID
    }

    func waitForRequest(
        identifier: String,
        targetPixelSize: CGSize
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !requests.values.contains(where: {
            $0.identifier == identifier && $0.targetPixelSize == targetPixelSize
        }) {
            guard clock.now < deadline else {
                throw ThumbnailTestError.timedOut("request for \(identifier)")
            }
            try await Task.sleep(for: .milliseconds(1))
        }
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

    func waitForCacheOperationEntries(_ count: Int) async throws {
        try await waitForEffect("\(count) cache operation entries") {
            cacheOperationEntries >= count
        }
    }

    func releaseCacheOperations() {
        cacheOperationsReleased = true
        cacheOperationsBlocking = false
    }

    func suspendCacheOperations() {
        cacheOperationsReleased = false
        cacheOperationsBlocking = true
    }

    func waitForCancellationEntries(_ count: Int) async throws {
        try await waitForEffect("\(count) cancellation entries") {
            cancellationEntries >= count
        }
    }

    func releaseCancellations() {
        cancellationsReleased = true
    }

    private func waitForEffect(
        _ label: String,
        predicate: () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !predicate() {
            guard clock.now < deadline else {
                throw ThumbnailTestError.timedOut(label)
            }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    private func blockCacheOperationIfNeeded() async {
        guard cacheOperationsBlocking else { return }
        cacheOperationEntries += 1
        while !cacheOperationsReleased {
            do {
                try await Task.sleep(for: .milliseconds(1))
            } catch {
                return
            }
        }
    }

    private func blockCancellationIfNeeded() async {
        guard blocksCancellations else { return }
        cancellationEntries += 1
        while !cancellationsReleased {
            do {
                try await Task.sleep(for: .milliseconds(1))
            } catch {
                return
            }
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

private enum ThumbnailCacheOperation: Equatable, Sendable {
    case start(ThumbnailCacheCall)
    case stop(ThumbnailCacheCall)
    case stopAll
}

private enum ThumbnailTestError: Error {
    case timedOut(String)
    case missingRequest(String)
}

private actor AsyncCompletionProbe {
    private(set) var isComplete = false

    func markComplete() {
        isComplete = true
    }

    func waitUntilComplete(for duration: Duration) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: duration)
        while !isComplete, clock.now < deadline {
            do {
                try await Task.sleep(for: .milliseconds(1))
            } catch {
                return isComplete
            }
        }
        return isComplete
    }
}

private actor ThumbnailNonCooperativeGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let waiters = entryWaiters
            entryWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
    }

    func waitUntilEntered() async {
        guard continuation == nil else { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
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

private func completeFinal(
    identifier: String,
    data: Data,
    targetPixelSize: CGSize,
    loader: AlbumThumbnailLoader,
    adapter: ThumbnailAdapterProbe
) async throws {
    let stream = await loader.updates(
        for: identifier,
        targetPixelSize: targetPixelSize
    )
    let updates = ThumbnailUpdateProbe(stream)
    try await adapter.waitForRequest(
        identifier: identifier,
        targetPixelSize: targetPixelSize
    )
    let requestID = try await adapter.requestID(
        for: identifier,
        targetPixelSize: targetPixelSize
    )
    await adapter.emit(
        requestID: requestID,
        result: AlbumThumbnailPhotoKitResult(
            data: data,
            isDegraded: false,
            isCancelled: false,
            hasError: false
        )
    )
    let final = try await next("final for \(identifier)", from: updates)
    XCTAssertEqual(
        final,
        AlbumThumbnailUpdate(data: data, quality: .final)
    )
    let terminal = try await next("terminal for \(identifier)", from: updates)
    XCTAssertNil(terminal)
}
