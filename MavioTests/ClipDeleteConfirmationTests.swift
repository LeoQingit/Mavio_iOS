import CoreGraphics
import CoreMedia
import XCTest
@testable import Mavio

@MainActor
final class ClipDeleteConfirmationTests: XCTestCase {
    func testDestructiveConfirmationCarriesCallerProvidedCopy() {
        let confirmation = DestructiveConfirmationView(
            title: "Delete Account?",
            message: "This permanently deletes your account and app-owned account data.",
            confirmTitle: "Delete",
            onConfirm: {},
            onCancel: {}
        )

        XCTAssertEqual(confirmation.title, "Delete Account?")
        XCTAssertEqual(
            confirmation.message,
            "This permanently deletes your account and app-owned account data."
        )
        XCTAssertEqual(confirmation.confirmTitle, "Delete")
    }

    func testDeletionRequestUsesSingularCopyForSingleAndOneItemBulkRequests() {
        let id = UUID()

        for request in [ClipDeletionRequest.single(id), .bulk([id])] {
            XCTAssertEqual(request.title, "Delete this clip?")
            XCTAssertEqual(
                request.message,
                "This clip will be permanently removed from this session."
            )
            XCTAssertEqual(request.clipIDs, [id])
        }
    }

    func testDeletionRequestUsesPluralCopyAndPreservesBulkOrder() {
        let first = UUID()
        let second = UUID()
        let request = ClipDeletionRequest.bulk([second, first])

        XCTAssertEqual(request.title, "Delete selected clips?")
        XCTAssertEqual(
            request.message,
            "These clips will be permanently removed from this session."
        )
        XCTAssertEqual(request.clipIDs, [second, first])
    }

    func testConfirmationLayoutMatchesApprovedLanhuGeometryAndMotion() {
        XCTAssertEqual(ClipDeleteConfirmationLayout.cardSize, CGSize(width: 283, height: 226))
        XCTAssertEqual(ClipDeleteConfirmationLayout.cardCornerRadius, 24)
        XCTAssertEqual(ClipDeleteConfirmationLayout.cardBorderWidth, 1)
        XCTAssertEqual(ClipDeleteConfirmationLayout.contentInset, 24)
        XCTAssertEqual(ClipDeleteConfirmationLayout.deleteButtonSize, CGSize(width: 235, height: 52))
        XCTAssertEqual(ClipDeleteConfirmationLayout.deleteButtonCornerRadius, 26)
        XCTAssertEqual(ClipDeleteConfirmationLayout.backgroundBlurRadius, 8)
        XCTAssertEqual(ClipDeleteConfirmationLayout.backdropOpacity, 0.6)
        XCTAssertEqual(ClipDeleteConfirmationLayout.initialScale, 0.96)
        XCTAssertEqual(ClipDeleteConfirmationLayout.animationDuration, 0.2)
    }

    func testSingleDeleteTapPresentsConfirmationWithoutDeleting() async throws {
        let fixture = try await makeFixture()
        let target = try XCTUnwrap(fixture.clips.first)
        fixture.model.mainPlayer.controlsVisible = false

        fixture.model.deleteCurrentClip()

        XCTAssertEqual(fixture.model.pendingDeletionRequest, .single(target.id))
        XCTAssertTrue(fixture.model.isDeletionConfirmationBlocking)
        XCTAssertTrue(fixture.model.mainPlayer.controlsVisible)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.sessionID)?.clips.count, 2)
    }

    func testCancelBulkConfirmationPreservesModeAndSelection() async throws {
        let fixture = try await makeFixture()
        fixture.model.enterMultiSelect()
        fixture.clips.forEach(fixture.model.toggleSelection)

        fixture.model.deleteSelectedClips()
        XCTAssertEqual(
            fixture.model.pendingDeletionRequest,
            .bulk(fixture.clips.map(\.id))
        )

        fixture.model.cancelPendingDeletion()

        XCTAssertNil(fixture.model.pendingDeletionRequest)
        XCTAssertTrue(fixture.model.isDeletionConfirmationBlocking)
        XCTAssertTrue(fixture.model.isMultiSelect)
        XCTAssertEqual(fixture.model.selectedClipIDs, Set(fixture.clips.map(\.id)))

        try await waitUntil { !fixture.model.isDeletionConfirmationBlocking }
        XCTAssertEqual(fixture.coordinator.session(id: fixture.sessionID)?.clips.count, 2)
    }

    func testConfirmSingleDeletionDispatchesCapturedTargetAfterDismissal() async throws {
        let fixture = try await makeFixture()
        let target = try XCTUnwrap(fixture.clips.first)
        fixture.model.deleteCurrentClip()

        fixture.model.confirmPendingDeletion()

        XCTAssertNil(fixture.model.pendingDeletionRequest)
        XCTAssertTrue(fixture.model.isDeletionConfirmationBlocking)
        XCTAssertEqual(fixture.coordinator.session(id: fixture.sessionID)?.clips.count, 2)

        try await waitUntil(timeout: .seconds(3)) {
            fixture.coordinator.session(id: fixture.sessionID)?.clips.count == 1
        }
        XCTAssertFalse(
            fixture.coordinator.session(id: fixture.sessionID)?.clips.contains { $0.id == target.id } ?? true
        )
    }

    func testConfirmOneItemBulkDeletionRetainsBulkSemantics() async throws {
        let fixture = try await makeFixture()
        let target = try XCTUnwrap(fixture.clips.first)
        fixture.model.enterMultiSelect()
        fixture.model.toggleSelection(target)
        fixture.model.deleteSelectedClips()

        XCTAssertEqual(fixture.model.pendingDeletionRequest?.title, "Delete this clip?")
        fixture.model.confirmPendingDeletion()

        try await waitUntil(timeout: .seconds(3)) {
            fixture.coordinator.session(id: fixture.sessionID)?.clips.count == 1
        }
        XCTAssertTrue(fixture.model.isMultiSelect)
        XCTAssertTrue(fixture.model.selectedClipIDs.isEmpty)
    }

    func testConfirmMultiClipBulkDeletionDispatchesCapturedOrderedTargets() async throws {
        let fixture = try await makeFixture(clipCount: 3)
        let first = fixture.clips[0]
        let untouched = fixture.clips[1]
        let third = fixture.clips[2]
        fixture.model.enterMultiSelect()
        fixture.model.toggleSelection(third)
        fixture.model.toggleSelection(first)

        fixture.model.deleteSelectedClips()

        XCTAssertEqual(fixture.model.pendingDeletionRequest, .bulk([first.id, third.id]))
        fixture.model.confirmPendingDeletion()

        try await waitUntil(timeout: .seconds(3)) {
            fixture.coordinator.session(id: fixture.sessionID)?.clips.count == 1
        }
        XCTAssertEqual(
            fixture.coordinator.session(id: fixture.sessionID)?.clips.map(\.id),
            [untouched.id]
        )
        XCTAssertTrue(fixture.model.isMultiSelect)
    }

    private func makeFixture(clipCount: Int = 2) async throws -> (
        coordinator: AnalysisSessionCoordinator,
        model: ClipsFeatureModel,
        clips: [AnalysisSessionClip],
        sessionID: UUID
    ) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("clip-delete-confirmation-\(UUID().uuidString)", isDirectory: true)
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        await userCore.update(user: User(id: "clip-delete-user"))

        let clips = (0..<clipCount).map { index in
            makeClip(order: index + 1, start: Double(index * 2))
        }
        let session = makeSession(clips: clips)
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: source)
        _ = try await store.create(session, sourceURL: source)

        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { _, _, _, _ in }
        )
        await coordinator.reload()
        let paths = try await store.paths(id: session.id, ownerUserID: session.ownerUserID)
        let model = ClipsFeatureModel(sessionID: session.id, coordinator: coordinator, paths: paths)
        addTeardownBlock {
            model.stop()
            try? FileManager.default.removeItem(at: root)
        }
        return (coordinator, model, clips, session.id)
    }

    private func makeClip(order: Int, start: Double) -> AnalysisSessionClip {
        AnalysisSessionClip(
            id: UUID(),
            displayOrder: order,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(
                    start: CMTime(seconds: start, preferredTimescale: 600),
                    duration: CMTime(seconds: 1, preferredTimescale: 600)
                )
            ),
            memberHitIDs: [],
            thumbnailFileName: "clip-\(order).png",
            cachedExportFileName: nil
        )
    }

    private func makeSession(clips: [AnalysisSessionClip]) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: "clip-delete-user",
            title: "Deletion Test",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .completed,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: 0,
            detectedClipCount: clips.count,
            hits: [],
            clips: clips,
            keepRanges: clips.map(\.sourceRange),
            removedRanges: [],
            activeDuration: PersistedMediaTime(CMTime(seconds: 2, preferredTimescale: 600)),
            deadDuration: PersistedMediaTime(CMTime(seconds: 8, preferredTimescale: 600)),
            reviewReductionFraction: 0.8,
            errorMessage: nil,
            selectedClipID: clips.first?.id,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: clips.count
        )
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition() {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
