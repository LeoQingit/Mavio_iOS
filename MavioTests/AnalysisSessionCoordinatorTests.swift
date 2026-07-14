import CoreMedia
import Foundation
import XCTest
@testable import Mavio

@MainActor
final class AnalysisSessionCoordinatorTests: XCTestCase {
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
