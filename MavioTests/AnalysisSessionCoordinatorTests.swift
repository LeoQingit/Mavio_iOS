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

        XCTAssertEqual(fixture.coordinator.session(id: fixture.session.id)?.state, .analyzing)
        let persisted = try await fixture.store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        XCTAssertEqual(persisted.state, .analyzing)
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

    private func makeFixture(
        runner: @escaping AnalysisSessionCoordinator.AnalysisRunner
    ) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        store: AnalysisSessionStore,
        session: AnalysisSession,
        root: URL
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
        return (coordinator, store, session, root)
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
            state: .preparing,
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
