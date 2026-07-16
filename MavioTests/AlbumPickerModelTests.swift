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

    func testAuthorizedLoadUsesAuthorizationWithoutRequestingOrEagerAssetDetailWork() async throws {
        let videos = (0..<300).map { video(String($0)) }
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: videos
        )
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)

        await model.load()

        XCTAssertEqual(model.videos.count, 300)
        let updateRequests = await loader.updateRequests
        let availabilityCallCount = await service.availabilityRequestCount
        XCTAssertTrue(updateRequests.isEmpty)
        XCTAssertEqual(availabilityCallCount, 0)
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

    func testRefreshInvalidatesRemovedAssetsBeforePublishingNewVideos() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("1")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()

        await service.replaceVideos([video("2")])
        try await waitUntil { await loader.invalidations.count == 1 }

        XCTAssertEqual(model.videos.map(\.id), ["1"])
        let invalidations = await loader.invalidations
        XCTAssertEqual(invalidations, [Set(["1"])])

        await loader.resumeInvalidations()
        try await waitUntil { model.videos.map(\.id) == ["2"] }
    }

    func testFailedRefreshDoesNotInvalidateOrPublish() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("1")])
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        await service.setVideosSuspended(true)

        await service.replaceVideos([video("2")])
        await service.waitForPendingVideos(1)
        await service.failVideos()

        await service.replaceVideos([video("3")])
        try await waitUntil { await service.pendingVideoCount == 1 }

        XCTAssertEqual(model.videos.map(\.id), ["1"])
        let invalidations = await loader.invalidations
        XCTAssertTrue(invalidations.isEmpty)

        await service.setVideosSuspended(false)
        await service.completeVideos()
        try await waitUntil { model.videos.map(\.id) == ["3"] }
    }

    func testNewerRefreshCannotRestoreAnIdentifierWithoutReinvalidatingPriorCommit() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("A")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        model.select(video("A"))

        await service.replaceVideos([video("B")])
        try await waitUntil { await loader.invalidations.count == 1 }

        await service.setVideos([video("A")])
        let restoringRefresh = Task { await model.load() }
        try await waitUntil { await service.videoCallCount == 3 }

        await loader.resumeInvalidations()
        try await waitUntil { await loader.invalidations.count == 2 }
        await loader.resumeInvalidations()
        await restoringRefresh.value
        try await waitUntil { model.videos.map(\.id) == ["A"] }

        let invalidations = await loader.invalidations
        XCTAssertEqual(invalidations, [Set(["A"]), Set(["B"])])
        XCTAssertEqual(model.selectedID, "A")
    }

    func testCancelledCommittingRestorationPreservesSelectionThroughPublish() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("A")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        model.select(video("A"))

        await service.replaceVideos([video("B")])
        try await waitUntil { await loader.invalidations.count == 1 }

        await service.setVideos([video("A")])
        let restoringRefresh = Task { await model.load() }
        try await waitUntil { await service.videoCallCount == 3 }

        await loader.resumeInvalidations()
        try await waitUntil { await loader.invalidations.count == 2 }
        restoringRefresh.cancel()
        await Task { @MainActor in await Task.yield() }.value
        await loader.resumeInvalidations()
        await restoringRefresh.value
        try await waitUntil { model.videos.map(\.id) == ["A"] }

        XCTAssertEqual(model.selectedID, "A")
        let invalidations = await loader.invalidations
        XCTAssertEqual(invalidations, [Set(["A"]), Set(["B"])])
    }

    func testFailedNewerRefreshLetsPriorCommitReconcileRemovedSelection() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("A")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        model.select(video("A"))

        await service.replaceVideos([video("B")])
        try await waitUntil { await loader.invalidations.count == 1 }

        await service.setVideosSuspended(true)
        let failedRefresh = Task { await model.load() }
        await service.waitForPendingVideos(1)
        await service.failVideos()
        await failedRefresh.value

        await loader.resumeInvalidations()
        try await waitUntil { model.videos.map(\.id) == ["B"] }

        XCTAssertNil(model.selectedID)
        let invalidations = await loader.invalidations
        XCTAssertEqual(invalidations, [Set(["A"])])
    }

    func testCancelledNewerRefreshSettlesBeforeNoncooperativeFetchReturns() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("A")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        model.select(video("A"))

        await service.replaceVideos([video("B")])
        try await waitUntil { await loader.invalidations.count == 1 }

        await service.setVideosSuspended(true)
        let cancelledRefresh = Task { await model.load() }
        await service.waitForPendingVideos(1)
        cancelledRefresh.cancel()
        await loader.resumeInvalidations()
        try await waitUntil { model.videos.map(\.id) == ["B"] }
        let selectionBeforeFetchReturned = model.selectedID

        await service.completeVideos()
        await cancelledRefresh.value

        XCTAssertNil(selectionBeforeFetchReturned)
        XCTAssertNil(model.selectedID)
    }

    func testCancellationAfterInvalidationStartsStillPublishesCoherentGrid() async throws {
        let service = AlbumPickerFakeService(authorization: .authorized, videos: [video("A")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()

        await service.setVideos([video("B")])
        let refresh = Task { await model.load() }
        try await waitUntil { await loader.invalidations.count == 1 }

        refresh.cancel()
        await loader.resumeInvalidations()
        await refresh.value

        XCTAssertEqual(model.videos.map(\.id), ["B"])
        let invalidations = await loader.invalidations
        XCTAssertEqual(invalidations, [Set(["A"])])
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

    func testGridMetricsNormalizeTargetAndViewportCount() {
        let metrics = AlbumGridMetrics(
            cellPointSide: 100,
            viewportHeight: 250,
            columnCount: 3,
            displayScale: 2
        )

        XCTAssertEqual(metrics.targetPixelSize, CGSize(width: 200, height: 200))
        XCTAssertEqual(metrics.itemsPerViewport, 9)
    }

    func testGridMetricsRejectInvalidAndOverflowingValues() {
        XCTAssertNil(AlbumGridMetrics(
            cellPointSide: 0,
            viewportHeight: 100,
            columnCount: 3,
            displayScale: 2
        ).itemsPerViewport)
        XCTAssertNil(AlbumGridMetrics(
            cellPointSide: 1,
            viewportHeight: .greatestFiniteMagnitude,
            columnCount: Int.max,
            displayScale: 1
        ).itemsPerViewport)
        XCTAssertNil(AlbumGridMetrics(
            cellPointSide: .greatestFiniteMagnitude,
            viewportHeight: 100,
            columnCount: 3,
            displayScale: .greatestFiniteMagnitude
        ).targetPixelSize)
    }

    func testMountedTokensProduceOneViewportFromCurrentSortedIdentifiers() async throws {
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [video("a"), video("b"), video("c")]),
            thumbnailLoader: loader
        )
        await model.load()
        await loader.clearRecordedViewports()

        model.updateGridMetrics(.init(
            cellPointSide: 120,
            viewportHeight: 240,
            columnCount: 3,
            displayScale: 3
        ))
        model.cellDidAppear(
            token: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            identifier: "b"
        )
        model.cellDidAppear(
            token: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            identifier: "c"
        )
        try await waitUntil { await loader.lastViewport()?.visibleRange == 1..<3 }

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

        try await waitUntil { await loader.lastViewport()?.visibleRange == 0..<1 }
    }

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
        try await waitUntil { await loader.viewportCallCount > 0 }
        await loader.clearRecordedViewports()
        let token = UUID()

        model.cellDidAppear(token: token, identifier: "a")
        model.cellDidAppear(token: token, identifier: "a")

        try await waitUntil { await loader.recordedViewports().compactMap { $0 }.count == 1 }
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
        try await waitUntil { await loader.lastViewport() != nil }

        await model.endAlbum()
        await loader.clearRecordedViewports()
        model.updateGridMetrics(.init(
            cellPointSide: 120,
            viewportHeight: 120,
            columnCount: 3,
            displayScale: 3
        ))

        let resetCount = await loader.resetCount
        let viewportCallCount = await loader.viewportCallCount
        let viewport = await loader.lastViewport()
        XCTAssertEqual(resetCount, 1)
        XCTAssertEqual(viewportCallCount, 0)
        XCTAssertNil(viewport)
        XCTAssertNil(model.targetPixelSize)
    }

    func testEndAlbumMakesResetTerminalAcrossAnInFlightViewportUpdate() async throws {
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [video("a")]),
            thumbnailLoader: loader
        )
        await model.load()
        try await waitUntil { await loader.viewportCallCount == 1 }
        model.updateGridMetrics(.init(
            cellPointSide: 120,
            viewportHeight: 120,
            columnCount: 1,
            displayScale: 3
        ))
        try await waitUntil { await loader.viewportCallCount == 2 }
        await loader.clearRecordedEvents()
        await loader.setViewportUpdatesSuspended(true)
        let originalToken = UUID()
        model.cellDidAppear(token: originalToken, identifier: "a")
        try await waitUntil { await loader.pendingViewportUpdateCount == 1 }

        let ending = Task { await model.endAlbum() }
        try await waitUntil { model.targetPixelSize == nil }
        model.updateGridMetrics(.init(
            cellPointSide: 80,
            viewportHeight: 160,
            columnCount: 2,
            displayScale: 3
        ))
        model.cellDidAppear(token: UUID(), identifier: "a")

        await loader.resumeViewportUpdates()
        await ending.value
        await loader.resumeViewportUpdates()

        let events = await loader.recordedEvents()
        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(events.first?.kind, .viewportStarted)
        XCTAssertEqual(events.dropFirst().first?.kind, .viewportFinished)
        XCTAssertEqual(events.last?.kind, .reset)
        XCTAssertNil(model.targetPixelSize)

        let callCountAfterReset = await loader.viewportCallCount
        model.updateGridMetrics(.init(
            cellPointSide: 100,
            viewportHeight: 100,
            columnCount: 1,
            displayScale: 3
        ))
        model.cellDidAppear(token: UUID(), identifier: "a")
        let callCountAfterCallbacks = await loader.viewportCallCount
        XCTAssertEqual(callCountAfterCallbacks, callCountAfterReset)
        XCTAssertNil(model.targetPixelSize)
    }

    func testEndAlbumInvalidatesNoncooperativeFetchBeforeItCanPublish() async throws {
        let service = AlbumPickerFakeService(
            authorization: .authorized,
            videos: [video("late")]
        )
        await service.setVideosSuspended(true)
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)

        let loading = Task { await model.load() }
        try await waitUntil { await service.pendingVideoCount == 1 }
        await model.endAlbum()
        let eventsAtReset = await loader.recordedEvents()
        XCTAssertEqual(eventsAtReset.last?.kind, .reset)

        await service.completeVideos()
        await loading.value

        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertNil(model.selectedID)
        let subscriberCount = await service.changeSubscriberCount
        XCTAssertEqual(subscriberCount, 0)
        let eventsAfterFetch = await loader.recordedEvents()
        XCTAssertEqual(eventsAfterFetch, eventsAtReset)
    }

    func testExplicitLoadStartsFreshViewportLifecycleAfterEndAlbum() async throws {
        let service = AlbumPickerFakeService(videos: [video("a")])
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        await model.endAlbum()
        await loader.clearRecordedViewports()
        await service.setVideos([video("b")])

        await model.load()
        model.updateGridMetrics(.init(
            cellPointSide: 100,
            viewportHeight: 100,
            columnCount: 1,
            displayScale: 3
        ))
        model.cellDidAppear(token: UUID(), identifier: "b")

        try await waitUntil { await loader.lastViewport()?.visibleRange == 0..<1 }
        XCTAssertEqual(model.videos.map(\.id), ["b"])
        XCTAssertEqual(model.targetPixelSize, CGSize(width: 300, height: 300))
    }

    func testDeniedSettingsTeardownWaitsForIrreversibleRefreshAndClearsItsCommit() async throws {
        let service = AlbumPickerFakeService(videos: [video("a")])
        let loader = AlbumPickerFakeLoader(suspendedInvalidations: true)
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        try await waitUntil { await service.changeSubscriberCount == 1 }
        try await waitUntil { model.videos.map(\.id) == ["a"] }
        await loader.clearRecordedEvents()

        await service.replaceVideos([video("b")])
        try await waitUntil { await loader.invalidations.count == 1 }
        model.openSettings()
        await service.setAuthorization(.denied)
        let returning = Task { await model.handleSettingsReturn() }

        try await waitUntil { model.videos.isEmpty }
        await loader.resumeInvalidations()
        let result = await returning.value
        try await waitUntil { await service.changeTerminationCount == 1 }

        XCTAssertEqual(result, .home)
        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertNil(model.selectedID)
        let events = await loader.recordedEvents()
        XCTAssertEqual(events.map(\.kind), [
            .invalidationStarted,
            .invalidationFinished,
            .reset
        ])
    }

    func testDeniedSettingsReturnClearsStateAndTearsDownAlbum() async throws {
        let service = AlbumPickerFakeService(videos: [video("a")])
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        let selected = try XCTUnwrap(model.videos.first)
        model.select(selected)
        model.updateGridMetrics(.init(
            cellPointSide: 120,
            viewportHeight: 120,
            columnCount: 1,
            displayScale: 3
        ))
        model.cellDidAppear(token: UUID(), identifier: "a")
        try await waitUntil { await loader.lastViewport() != nil }
        model.openSettings()
        await service.setAuthorization(.denied)

        let result = await model.handleSettingsReturn()

        XCTAssertEqual(result, .home)
        XCTAssertTrue(model.videos.isEmpty)
        XCTAssertNil(model.selectedID)
        XCTAssertNil(model.targetPixelSize)
        let resetCount = await loader.resetCount
        XCTAssertEqual(resetCount, 1)
    }

    func testDuplicateServiceIdentifiersDoNotTrapViewportIndexRebuild() async throws {
        let duplicate = video("duplicate")
        let loader = AlbumPickerFakeLoader()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [duplicate, duplicate]),
            thumbnailLoader: loader
        )

        await model.load()
        model.updateGridMetrics(.init(
            cellPointSide: 120,
            viewportHeight: 120,
            columnCount: 1,
            displayScale: 3
        ))
        model.cellDidAppear(token: UUID(), identifier: "duplicate")

        try await waitUntil { await loader.lastViewport() != nil }
        let viewportValue = await loader.lastViewport()
        let viewport = try XCTUnwrap(viewportValue)
        XCTAssertEqual(viewport.orderedIdentifiers, ["duplicate", "duplicate"])
        XCTAssertEqual(viewport.visibleRange, 0..<1)
    }

    func testSubmitQueriesSharedLoaderWithSelectedIDAndCurrentTarget() async {
        let thumbnail = Data([7, 8, 9])
        let selected = video("selected")
        let loader = AlbumPickerFakeLoader(bestData: thumbnail)
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected]),
            thumbnailLoader: loader
        )
        await model.load()
        model.updateGridMetrics(AlbumGridMetrics(
            cellPointSide: 120,
            viewportHeight: 600,
            columnCount: 3,
            displayScale: 3
        ))
        model.select(selected)

        let result = await model.submit { video, data in
            XCTAssertEqual(video.id, selected.id)
            XCTAssertEqual(data, thumbnail)
            return UUID()
        }

        XCTAssertNotNil(result)
        let queries = await loader.bestQueries
        XCTAssertEqual(
            queries,
            [AlbumPickerBestQuery(
                identifier: selected.id,
                targetPixelSize: CGSize(width: 360, height: 360)
            )]
        )
    }

    func testSubmitWithInvalidMetricsPassesNilWithoutQueryingLoader() async {
        let selected = video("selected")
        let loader = AlbumPickerFakeLoader(bestData: Data([1]))
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected]),
            thumbnailLoader: loader
        )
        await model.load()
        model.updateGridMetrics(AlbumGridMetrics(
            cellPointSide: 0,
            viewportHeight: 600,
            columnCount: 3,
            displayScale: 3
        ))
        model.select(selected)

        let result = await model.submit { _, data in
            XCTAssertNil(data)
            return UUID()
        }

        XCTAssertNotNil(result)
        let queries = await loader.bestQueries
        XCTAssertTrue(queries.isEmpty)
    }

    func testSubmitWithoutGridMetricsPassesNilWithoutQueryingLoader() async {
        let selected = video("selected")
        let loader = AlbumPickerFakeLoader(bestData: Data([1]))
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected]),
            thumbnailLoader: loader
        )
        await model.load()
        model.select(selected)

        let result = await model.submit { _, data in
            XCTAssertNil(data)
            return UUID()
        }

        XCTAssertNotNil(result)
        let queries = await loader.bestQueries
        XCTAssertTrue(queries.isEmpty)
    }

    func testSubmitWithValidMetricsPassesNilOnCacheMiss() async {
        let selected = video("selected")
        let loader = AlbumPickerFakeLoader(bestData: nil)
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected]),
            thumbnailLoader: loader
        )
        await model.load()
        model.updateGridMetrics(AlbumGridMetrics(
            cellPointSide: 100,
            viewportHeight: 600,
            columnCount: 3,
            displayScale: 2
        ))
        model.select(selected)

        let result = await model.submit { _, data in
            XCTAssertNil(data)
            return UUID()
        }

        XCTAssertNotNil(result)
        let queryCount = await loader.bestQueries.count
        XCTAssertEqual(queryCount, 1)
    }

    func testRapidSubmitStaysSingleEntryWhileAwaitingLoader() async throws {
        let selected = video("selected")
        let loader = AlbumPickerFakeLoader(suspendsBestQuery: true)
        let counter = AlbumPickerSubmissionCounter()
        let model = AlbumPickerModel(
            service: AlbumPickerFakeService(videos: [selected]),
            thumbnailLoader: loader
        )
        await model.load()
        model.updateGridMetrics(AlbumGridMetrics(
            cellPointSide: 100,
            viewportHeight: 600,
            columnCount: 3,
            displayScale: 2
        ))
        model.select(selected)

        let first = Task { await model.submit { video, data in await counter.submit(video.id, data) } }
        try await waitUntil { await loader.bestQueries.count == 1 }
        let second = await model.submit { video, data in await counter.submit(video.id, data) }

        XCTAssertNil(second)
        let queryCount = await loader.bestQueries.count
        let submissionCountBeforeLoader = await counter.count
        XCTAssertEqual(queryCount, 1)
        XCTAssertEqual(submissionCountBeforeLoader, 0)

        await loader.completeBestQuery(with: Data([4]))
        await counter.waitForSubmissions(1)
        await counter.completeNext()
        let firstResult = await first.value
        let finalSubmissionCount = await counter.count
        let submissions = await counter.submissions
        XCTAssertNotNil(firstResult)
        XCTAssertEqual(finalSubmissionCount, 1)
        XCTAssertEqual(submissions, [
            AlbumPickerSubmission(identifier: selected.id, thumbnail: Data([4]))
        ])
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
        changeContinuation.onTermination = { [signals] _ in
            signals.record(.changeTermination)
        }
    }

    var requestAuthorizationCallCount: Int { signals.count(.authorizationRequest) }
    var videoCallCount: Int { signals.count(.videoRequest) }
    var pendingAuthorizationCount: Int { authorizationContinuations.count }
    var pendingAuthorizationRequestCount: Int { authorizationRequestContinuations.count }
    var pendingVideoCount: Int { videoContinuations.count }
    var changeSubscriberCount: Int { signals.count(.changeSubscriber) }
    var changeTerminationCount: Int { signals.count(.changeTermination) }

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

    func availability(identifier: String) -> PhotoLibraryAvailability {
        availabilityRequestCount += 1
        return .unknown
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

    func setVideos(_ videos: [PhotoLibraryVideo]) {
        videoValues = PhotoLibraryVideo.sorted(videos)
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

    func waitForChangeSubscribers(_ count: Int) async {
        await signals.wait(for: .changeSubscriber, count: count)
    }

}

private struct AlbumPickerBestQuery: Equatable, Sendable {
    let identifier: String
    let targetPixelSize: CGSize
}

private enum AlbumPickerLoaderEventKind: Equatable, Sendable {
    case viewportStarted
    case viewportFinished
    case invalidationStarted
    case invalidationFinished
    case reset
}

private struct AlbumPickerLoaderEvent: Equatable, Sendable {
    let kind: AlbumPickerLoaderEventKind
    let viewport: AlbumThumbnailViewport?
}

private actor AlbumPickerFakeLoader: AlbumThumbnailLoading {
    private var bestData: Data?
    private let suspendedInvalidations: Bool
    private let suspendsBestQuery: Bool
    private var invalidationResumers: [CheckedContinuation<Void, Never>] = []
    private var bestQueryContinuations: [CheckedContinuation<Data?, Never>] = []
    private var viewportUpdatesAreSuspended = false
    private var viewportUpdateResumers: [CheckedContinuation<Void, Never>] = []
    private var events: [AlbumPickerLoaderEvent] = []

    private(set) var updateRequests: [AlbumThumbnailKey] = []
    private(set) var invalidations: [Set<String>] = []
    private(set) var bestQueries: [AlbumPickerBestQuery] = []
    private(set) var viewports: [AlbumThumbnailViewport?] = []
    private(set) var memoryWarningCount = 0
    private(set) var resetCount = 0

    init(
        bestData: Data? = nil,
        suspendedInvalidations: Bool = false,
        suspendsBestQuery: Bool = false
    ) {
        self.bestData = bestData
        self.suspendedInvalidations = suspendedInvalidations
        self.suspendsBestQuery = suspendsBestQuery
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

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async {
        viewports.append(viewport)
        events.append(.init(kind: .viewportStarted, viewport: viewport))
        if viewportUpdatesAreSuspended {
            await withCheckedContinuation { viewportUpdateResumers.append($0) }
        }
        events.append(.init(kind: .viewportFinished, viewport: viewport))
    }

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data? {
        bestQueries.append(.init(identifier: identifier, targetPixelSize: targetPixelSize))
        guard suspendsBestQuery else { return bestData }
        return await withCheckedContinuation { bestQueryContinuations.append($0) }
    }

    func invalidate(_ identifiers: Set<String>) async {
        invalidations.append(identifiers)
        events.append(.init(kind: .invalidationStarted, viewport: nil))
        if suspendedInvalidations {
            await withCheckedContinuation { invalidationResumers.append($0) }
        }
        events.append(.init(kind: .invalidationFinished, viewport: nil))
    }

    func handleMemoryWarning() {
        memoryWarningCount += 1
    }

    func reset() {
        resetCount += 1
        events.append(.init(kind: .reset, viewport: nil))
    }

    func resumeInvalidations() {
        let continuations = invalidationResumers
        invalidationResumers.removeAll()
        continuations.forEach { $0.resume() }
    }

    func setViewportUpdatesSuspended(_ value: Bool) {
        viewportUpdatesAreSuspended = value
    }

    func resumeViewportUpdates() {
        viewportUpdatesAreSuspended = false
        let continuations = viewportUpdateResumers
        viewportUpdateResumers.removeAll()
        continuations.forEach { $0.resume() }
    }

    func completeBestQuery(with data: Data?) {
        guard !bestQueryContinuations.isEmpty else { return }
        bestData = data
        bestQueryContinuations.removeFirst().resume(returning: data)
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

    var pendingViewportUpdateCount: Int {
        viewportUpdateResumers.count
    }

    func recordedEvents() -> [AlbumPickerLoaderEvent] {
        events
    }

    func clearRecordedEvents() {
        events.removeAll()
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
    case changeSubscriber
    case changeTermination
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
