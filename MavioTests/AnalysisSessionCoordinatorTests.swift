import CoreMedia
import Foundation
import MavioVideoClipper
import XCTest
@testable import Mavio

@MainActor
final class AnalysisSessionCoordinatorTests: XCTestCase {
    func testCreateProvisionalSessionPersistsManifestBeforeSourceExists() async throws {
        let fixture = try await makeProvisionalFixture()
        let asset = PhotoLibraryVideo(
            id: "photo-asset",
            creationDate: Date(timeIntervalSince1970: 2_000),
            duration: 42
        )

        let id = try await fixture.coordinator.createProvisionalSession(
            asset: asset,
            thumbnailData: nil
        )

        let session = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(session.ownerUserID, "user-a")
        XCTAssertEqual(session.sourceAvailability, .photoAsset)
        XCTAssertEqual(session.sourceAssetIdentifier, asset.id)
        XCTAssertEqual(session.sourceByteCount, 0)
        XCTAssertEqual(session.originalDuration.cmTime.seconds, 42, accuracy: 0.001)
        XCTAssertEqual(session.createdAt, asset.creationDate)
        XCTAssertEqual(session.sourceFileName, "source.mov")
        XCTAssertEqual(session.cardThumbnailFileName, "session.png")
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
    }

    func testCreateProvisionalSessionReturnsBeforeThumbnailPreparationCompletes() async throws {
        let gate = ThumbnailDataGate()
        let fixture = try await makeProvisionalFixture(
            thumbnailDataPreparation: { data in await gate.prepare(data) }
        )

        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: Data([7, 8, 9])
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        await gate.waitUntilStarted()

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.id, id)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )

        await gate.release()
        try await waitUntil {
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        }
    }

    func testStaleIdentityCannotWriteDeferredThumbnail() async throws {
        let gate = ThumbnailDataGate()
        let fixture = try await makeProvisionalFixture(
            thumbnailDataPreparation: { data in await gate.prepare(data) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: Data([1])
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        await gate.waitUntilStarted()

        await fixture.userCore.update(user: User(id: "user-b"))
        await gate.release()
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.thumbnails.appendingPathComponent("session.png").path
            )
        )
    }

    func testPhotoAssetPreparationInstallsSourceAndTransitionsManifestBeforeAnalysis() async throws {
        let runner = AnalysisStartProbe()
        let modificationDate = Date(timeIntervalSince1970: 3_000)
        let fixture = try await makeProvisionalFixture(
            source: SuccessfulCoordinatorPhotoSource(data: Data([1, 2, 3, 4])),
            validator: CoordinatorVideoValidator(
                duration: CMTime(seconds: 24, preferredTimescale: 600),
                byteCount: 4,
                modificationDate: modificationDate
            ),
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        try await waitUntil { await runner.invocationCount == 1 }

        let session = try await fixture.store.load(id: id, ownerUserID: "user-a")
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3, 4]))
        XCTAssertEqual(session.sourceAvailability, .localFile)
        XCTAssertNil(session.sourceAssetIdentifier)
        XCTAssertEqual(session.sourceByteCount, 4)
        XCTAssertEqual(session.sourceModificationDate, modificationDate)
        XCTAssertEqual(session.originalDuration.cmTime.seconds, 24, accuracy: 0.001)
        XCTAssertEqual(session.phase, .detectingBallHits)
        XCTAssertEqual(session.overallFraction, 0.20, accuracy: 0.000_001)
        await runner.release()
    }

    func testPhotoAssetPreparationFailureRetainsPreparingFailureManifest() async throws {
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            source: FailingCoordinatorPhotoSource(),
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "missing", creationDate: nil, duration: 10),
            thumbnailData: nil
        )

        fixture.coordinator.enterSession(id)
        try await waitUntil { await fixture.coordinator.session(id: id)?.state == .failed }

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.state, .failed)
        XCTAssertEqual(persisted.phase, .preparingVideo)
        XCTAssertEqual(persisted.failureKind, .preparing)
        XCTAssertEqual(persisted.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted.sourceAssetIdentifier, "missing")
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testIdentityChangeDuringPreparationCannotInstallSourceOrStartAnalysis() async throws {
        let source = GatedCoordinatorPhotoSource()
        let runner = AnalysisStartProbe()
        let fixture = try await makeProvisionalFixture(
            source: source,
            runner: { source, _, _, _ in try await runner.run(sourceURL: source) }
        )
        let id = try await fixture.coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 10),
            thumbnailData: nil
        )
        let paths = try await fixture.store.paths(id: id, ownerUserID: "user-a")
        fixture.coordinator.enterSession(id)
        await source.waitUntilStarted()

        await fixture.userCore.update(user: User(id: "user-b"))
        await source.release()
        try await Task.sleep(for: .milliseconds(100))

        let persisted = try await fixture.store.load(id: id, ownerUserID: "user-a")
        XCTAssertEqual(persisted.sourceAvailability, .photoAsset)
        XCTAssertEqual(persisted.sourceAssetIdentifier, "asset")
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
        let invocationCount = await runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    func testAnalyzerProgressMapsTwentyFortySixtyEightyOneHundredAndFiltersPreparing() async throws {
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()

        await probe.emit(stage: .preparingVideo, fraction: 1)
        try await waitUntil {
            await fixture.coordinator.session(id: fixture.session.id)?.overallFraction == 0.20
        }
        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.phase, .detectingBallHits)

        for (stage, phase, expected) in [
            (TennisVideoAnalysisStage.detectingBallHits, AnalysisPhase.detectingBallHits, 0.40),
            (.creatingClips, .creatingClips, 0.60),
            (.generatingSummary, .generatingSummary, 0.80),
            (.finalizingResults, .finalizingResults, 1.00)
        ] {
            await probe.emit(stage: stage, fraction: 1)
            try await waitUntil {
                guard let actual = await fixture.coordinator.session(
                    id: fixture.session.id
                )?.overallFraction else { return false }
                return abs(actual - expected) < 0.000_001
            }
            let current = fixture.coordinator.session(id: fixture.session.id)
            XCTAssertEqual(current?.phase, phase)
            XCTAssertEqual(current?.stageFraction, 1)
        }
        await probe.release()
    }

    func testStaleAnalyzerCallbackCannotCommitProgress() async throws {
        let probe = ProgressAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, callbacks in
            try await probe.run(callbacks: callbacks)
        }
        fixture.coordinator.enterSession(fixture.session.id)
        await probe.waitUntilStarted()
        await fixture.userCore.update(user: User(id: "user-b"))

        await probe.emit(stage: .finalizingResults, fraction: 1)
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.overallFraction, 0.20)
        await probe.release()
    }

    func testStaleIdentityDoesNotMarkAnalysisFailed() async throws {
        let fixture = try await makeFixture { _, _, _, _ in
            throw AnalysisSessionCoordinatorError.staleUser
        }

        fixture.coordinator.startAnalysis(sessionID: fixture.session.id)
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.state, .active)
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(persisted.state, .active)
    }

    func testCancelledTaskCannotClearAReplacementTask() async throws {
        let probe = SuspendedAnalysisProbe()
        let fixture = try await makeFixture { _, _, _, _ in
            try await probe.run()
        }

        fixture.coordinator.startAnalysis(sessionID: fixture.session.id)
        try await waitUntil { await probe.invocationCount == 1 }

        fixture.coordinator.pauseForBackground()
        fixture.coordinator.resumeAnalysis(sessionID: fixture.session.id)
        try await waitUntil { await probe.invocationCount == 2 }

        await probe.release(index: 0)
        try await Task.sleep(for: .milliseconds(50))
        fixture.coordinator.resumeAnalysis(sessionID: fixture.session.id)
        try await Task.sleep(for: .milliseconds(50))

        let invocationCount = await probe.invocationCount
        XCTAssertEqual(invocationCount, 2)
        fixture.coordinator.pauseForBackground()
        await probe.releaseAll()
    }

    func testDeleteClipRemovesDerivedFilesBeforePersistingClipDeletion() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
            ),
            memberHitIDs: [],
            thumbnailFileName: "clip.png",
            cachedExportFileName: "clip.mov"
        )
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        await fixture.coordinator.reload()

        let paths = try await fixture.store.paths(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        let cachedExportURL = paths.exports.appendingPathComponent(clip.cachedExportFileName!)
        try Data([1]).write(to: thumbnailURL)
        try Data([2]).write(to: cachedExportURL)

        _ = try await fixture.coordinator.deleteClip(
            sessionID: session.id,
            clipID: clip.id
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: thumbnailURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cachedExportURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        let persisted = try await fixture.store.load(
            id: session.id,
            ownerUserID: session.ownerUserID
        )
        XCTAssertTrue(persisted.clips.isEmpty)
    }

    func testDeleteClipKeepsRecordAndDerivedFilesWhenIdentityIsStale() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = makeClip()
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        await fixture.coordinator.reload()
        let paths = try await fixture.store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        let cachedExportURL = paths.exports.appendingPathComponent(try XCTUnwrap(clip.cachedExportFileName))
        try Data([1]).write(to: thumbnailURL)
        try Data([2]).write(to: cachedExportURL)
        await fixture.userCore.clearSession()

        do {
            _ = try await fixture.coordinator.deleteClip(sessionID: session.id, clipID: clip.id)
            XCTFail("A stale identity must not delete clip media")
        } catch {
            XCTAssertTrue(FileManager.default.fileExists(atPath: thumbnailURL.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: cachedExportURL.path))
            let persisted = try await fixture.store.load(
                id: session.id,
                ownerUserID: session.ownerUserID
            )
            XCTAssertEqual(persisted.clips.map(\.id), [clip.id])
        }
    }

    func testReloadRecoversStagedMediaStillReferencedByManifest() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let clip = makeClip()
        var session = fixture.session
        session.clips = [clip]
        try await fixture.store.save(session, expectedOwnerUserID: session.ownerUserID)
        let paths = try await fixture.store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let thumbnailURL = paths.thumbnails.appendingPathComponent(clip.thumbnailFileName)
        try Data([1]).write(to: thumbnailURL)
        let staging = paths.directory
            .appendingPathComponent(".clip-deletion-test", isDirectory: true)
            .appendingPathComponent("thumbnails", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stagedThumbnail = staging.appendingPathComponent(clip.thumbnailFileName)
        try FileManager.default.moveItem(at: thumbnailURL, to: stagedThumbnail)

        await fixture.coordinator.reload()

        XCTAssertTrue(FileManager.default.fileExists(atPath: thumbnailURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.deletingLastPathComponent().path))
    }

    func testReloadRemovesStagedMediaNoLongerReferencedByManifest() async throws {
        let fixture = try await makeFixture { _, _, _, _ in }
        let paths = try await fixture.store.paths(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        let staging = paths.directory
            .appendingPathComponent(".clip-deletion-test", isDirectory: true)
            .appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stagedExport = staging.appendingPathComponent("orphan.mov")
        try Data([2]).write(to: stagedExport)

        await fixture.coordinator.reload()

        XCTAssertFalse(FileManager.default.fileExists(atPath: stagedExport.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.deletingLastPathComponent().path))
    }

    private func makeFixture(
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        session: AnalysisSession,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let session = makeSession(owner: "user-a")
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: source)
        _ = try await store.create(session, sourceURL: source)
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: runner
        )
        await coordinator.reload()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, session, root, userCore)
    }

    private func makeProvisionalFixture(
        source: any PhotoLibraryVideoServing = SuccessfulCoordinatorPhotoSource(),
        validator: any VideoValidating = CoordinatorVideoValidator(),
        thumbnailDataPreparation: @escaping AnalysisSessionCoordinator.ThumbnailDataPreparation = { $0 },
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner = { _, _, _, _ in }
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        root: URL,
        userCore: UserCore
    ) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            sourcePreparationService: VideoSourcePreparationService(
                source: source,
                validator: validator
            ),
            thumbnailDataPreparation: thumbnailDataPreparation,
            analysisRunner: runner
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (coordinator, store, root, userCore)
    }

    private func makeClip() -> AnalysisSessionClip {
        AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
            ),
            memberHitIDs: [],
            thumbnailFileName: "clip.png",
            cachedExportFileName: "clip.mov"
        )
    }

    private func makeSession(owner: String) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: owner,
            title: "Morning Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Preparing video",
            stageFraction: 0,
            overallFraction: 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @Sendable () async -> Bool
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

private actor SuspendedAnalysisProbe {
    private(set) var invocationCount = 0
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]

    func run() async throws {
        let index = invocationCount
        invocationCount += 1
        await withCheckedContinuation { continuation in
            continuations[index] = continuation
        }
        try Task.checkCancellation()
    }

    func release(index: Int) {
        continuations.removeValue(forKey: index)?.resume()
    }

    func releaseAll() {
        let pending = continuations.values
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }
}

private actor ThumbnailDataGate {
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func prepare(_ data: Data?) async -> Data? {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        return data
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private struct SuccessfulCoordinatorPhotoSource: PhotoLibraryVideoServing {
    let data: Data

    init(data: Data = Data([1, 2, 3])) {
        self.data = data
    }

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        try data.write(to: destinationURL)
        await progress(1)
    }
}

private struct FailingCoordinatorPhotoSource: PhotoLibraryVideoServing {
    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .unknown }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        throw PhotoLibraryVideoServiceError.assetNotFound
    }
}

private actor GatedCoordinatorPhotoSource: PhotoLibraryVideoServing {
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    nonisolated func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        try Data([1, 2, 3]).write(to: destinationURL)
        await progress(1)
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private struct CoordinatorVideoValidator: VideoValidating {
    let duration: CMTime
    let byteCount: Int64
    let modificationDate: Date

    init(
        duration: CMTime = CMTime(seconds: 10, preferredTimescale: 600),
        byteCount: Int64 = 3,
        modificationDate: Date = Date(timeIntervalSince1970: 1_000)
    ) {
        self.duration = duration
        self.byteCount = byteCount
        self.modificationDate = modificationDate
    }

    func validate(_ url: URL) async throws -> PreparedVideoSource {
        PreparedVideoSource(
            temporaryURL: url,
            duration: duration,
            byteCount: byteCount,
            modificationDate: modificationDate
        )
    }
}

private actor AnalysisStartProbe {
    private(set) var invocationCount = 0
    private var continuation: CheckedContinuation<Void, Never>?

    func run(sourceURL: URL) async throws {
        invocationCount += 1
        await withCheckedContinuation { continuation = $0 }
        try Task.checkCancellation()
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor ProgressAnalysisProbe {
    private var callbacks: AnalysisSessionCoordinator.AnalysisCallbacks?
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func run(callbacks: AnalysisSessionCoordinator.AnalysisCallbacks) async throws {
        self.callbacks = callbacks
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        try Task.checkCancellation()
    }

    func waitUntilStarted() async {
        if callbacks != nil { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func emit(stage: TennisVideoAnalysisStage, fraction: Double) {
        callbacks?.progress(
            TennisVideoAnalysisProgress(
                stage: stage,
                stageFraction: fraction,
                detectedHitCount: 0,
                clipCount: 0
            )
        )
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}
