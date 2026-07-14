import CoreMedia
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class AnalysisProgressPresentationTests: XCTestCase {
    func testStatusAndReliableCounts() {
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .active,
                phase: .downloadingSource,
                failure: nil
            ),
            "downloading"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .active,
                phase: .detectingBallHits,
                failure: nil
            ),
            "analyzing"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .downloadingSource,
                failure: .download
            ),
            "download failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .preparingVideo,
                failure: .preparing
            ),
            "preparing failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .creatingClips,
                failure: .analysis
            ),
            "analysis failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .completed,
                phase: .finalizingResults,
                failure: nil
            ),
            "complete"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.reliableCounts(phase: .creatingClips, hits: 9, clips: 4),
            .init(hits: 9, clips: 0)
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.reliableCounts(phase: .generatingSummary, hits: 9, clips: 4),
            .init(hits: 9, clips: 4)
        )
    }

    func testPercentFloorsAndClamps() {
        XCTAssertEqual(AnalysisProgressPresentation.percent(-0.1), 0)
        XCTAssertEqual(AnalysisProgressPresentation.percent(0.999), 99)
        XCTAssertEqual(AnalysisProgressPresentation.percent(1.1), 100)
    }

    func testStageStatesKeepPreparingLoadingDuringSourceAcquisition() {
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .active, phase: .downloadingSource),
            [.loading, .inactive, .inactive, .inactive, .inactive]
        )
    }

    func testStageStatesRetainCompletedRowsAndFailedCurrentRow() {
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .failed, phase: .generatingSummary),
            [.completed, .completed, .completed, .failed, .inactive]
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .completed, phase: .finalizingResults),
            Array(repeating: .completed, count: 5)
        )
    }

    func testOnlyPhotoAssetRetryWithDeniedPermissionRequiresAlert() {
        XCTAssertTrue(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .photoAsset,
                authorization: .denied
            )
        )
        XCTAssertFalse(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .photoAsset,
                authorization: .limited
            )
        )
        XCTAssertFalse(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .localFile,
                authorization: .denied
            )
        )
    }

    func testRingFloorsAndKeepsCenterlineDotAtEndpoints() {
        XCTAssertEqual(AnalysisProgressPresentation.percent(0.999), 99)
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 1))
        XCTAssertFalse(AnalysisProgressRing.shouldShowProgressArc(for: 0))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressArc(for: 0.001))
        XCTAssertEqual(AnalysisProgressRing.progressCenterlineRadius(for: 210), 99)
    }

    func testRingUsesOneClampedValueForAllRenderedProgress() {
        let zero = AnalysisProgressRing.renderedProgress(for: 0)
        XCTAssertEqual(AnalysisProgressRing.renderedProgress(for: -0.1), zero)
        XCTAssertEqual(zero.fraction, 0)
        XCTAssertEqual(zero.percent, 0)
        XCTAssertFalse(zero.showsArc)
        XCTAssertTrue(zero.showsDot)

        let one = AnalysisProgressRing.renderedProgress(for: 1)
        XCTAssertEqual(AnalysisProgressRing.renderedProgress(for: 1.1), one)
        XCTAssertEqual(one.fraction, 1)
        XCTAssertEqual(one.percent, 100)
        XCTAssertTrue(one.showsArc)
        XCTAssertTrue(one.showsDot)
    }

    @MainActor
    func testActualRetryControlInvokesRetryForAllowedFailedSession() async throws {
        let fixture = try await makeUploadFixture(sourceAvailability: .localFile)
        defer { fixture.removeFiles() }
        let interactions = UploadInteractionSpy(authorization: .denied)
        let retryController = UploadAnalysisView.RetryController(interactions: interactions.value)
        let hosted = HostedView(
            rootView: UploadAnalysisView(
                sessionID: fixture.session.id,
                coordinator: fixture.coordinator,
                flow: HomeAnalysisFlow(),
                retryController: retryController
            )
        )

        let retry = try hosted.button(label: "Retry analysis")
        XCTAssertEqual(interactions.retrySessionIDs, [])
        retry.sendActions(for: .touchUpInside)
        hosted.flush()
        XCTAssertEqual(interactions.retrySessionIDs, [fixture.session.id])
        XCTAssertEqual(interactions.openSettingsSessionIDs, [])
        XCTAssertNil(hosted.controller.presentedViewController)
    }

    @MainActor
    func testDeniedPhotoAssetRetryPresentsExactAlertAndCancelDoesNotRetry() async throws {
        let fixture = try await makeUploadFixture(sourceAvailability: .photoAsset)
        defer { fixture.removeFiles() }
        let interactions = UploadInteractionSpy(authorization: .denied)
        let retryController = UploadAnalysisView.RetryController(interactions: interactions.value)
        let hosted = HostedView(
            rootView: UploadAnalysisView(
                sessionID: fixture.session.id,
                coordinator: fixture.coordinator,
                flow: HomeAnalysisFlow(),
                retryController: retryController
            )
        )

        let retry = try hosted.button(label: "Retry analysis")
        retry.sendActions(for: .touchUpInside)
        let alert = try hosted.alert()
        XCTAssertEqual(alert.title, "Photos Access Required")
        XCTAssertEqual(alert.message, "Allow photo library access in Settings to choose videos.")
        XCTAssertEqual(alert.actions.count, 2)
        XCTAssertEqual(alert.actions.first { $0.title == "Cancel" }?.style, .cancel)
        XCTAssertEqual(alert.actions.first { $0.title == "Open Settings" }?.style, .default)
        XCTAssertEqual(interactions.retrySessionIDs, [])

        let cancel = try XCTUnwrap(
            retryController.permissionAlertActions.first { $0.id == .cancel }
        )
        XCTAssertEqual(cancel.title, "Cancel")
        XCTAssertEqual(cancel.role, .cancel)
        cancel.perform()
        hosted.flush()
        XCTAssertEqual(interactions.retrySessionIDs, [])
        XCTAssertEqual(interactions.openSettingsSessionIDs, [])
    }

    @MainActor
    func testOpenSettingsAndForegroundReturnDoNotRetry() async throws {
        let fixture = try await makeUploadFixture(sourceAvailability: .photoAsset)
        defer { fixture.removeFiles() }
        let interactions = UploadInteractionSpy(authorization: .denied)
        let retryController = UploadAnalysisView.RetryController(interactions: interactions.value)
        let phase = ScenePhaseDriver(.background)
        let upload = UploadAnalysisView(
            sessionID: fixture.session.id,
            coordinator: fixture.coordinator,
            flow: HomeAnalysisFlow(),
            retryController: retryController
        )
        let hosted = HostedView(rootView: ScenePhaseView(driver: phase, content: upload))

        let retry = try hosted.button(label: "Retry analysis")
        retry.sendActions(for: .touchUpInside)
        _ = try hosted.alert()
        let openSettings = try XCTUnwrap(
            retryController.permissionAlertActions.first { $0.id == .openSettings }
        )
        XCTAssertEqual(openSettings.title, "Open Settings")
        XCTAssertNil(openSettings.role)
        openSettings.perform()
        hosted.flush()
        XCTAssertEqual(interactions.openSettingsSessionIDs, [fixture.session.id])
        XCTAssertEqual(interactions.retrySessionIDs, [])

        phase.value = .active
        hosted.flush()
        XCTAssertEqual(interactions.retrySessionIDs, [])
    }

    @MainActor
    func testActualRetryControlHasTwentyTwoPointHitFrame() throws {
        let hosted = HostedView(rootView: AnalysisRetryButton(action: {}).fixedSize())
        let retry = try hosted.button(label: "Retry analysis")
        retry.layoutIfNeeded()

        XCTAssertEqual(retry.bounds.width, 22, accuracy: 0.5)
        XCTAssertEqual(retry.bounds.height, 22, accuracy: 0.5)
        let imageView = try XCTUnwrap(retry.imageView)
        XCTAssertEqual(imageView.frame.width, 16, accuracy: 0.5)
        XCTAssertEqual(imageView.frame.height, 16, accuracy: 0.5)
        XCTAssertNotNil(retry.hitTest(CGPoint(x: 1, y: 1), with: nil))
    }

    @MainActor
    private func makeUploadFixture(
        sourceAvailability: AnalysisSourceAvailability
    ) async throws -> UploadFixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let session = makeFailedSession(sourceAvailability: sourceAvailability)
        let store = AnalysisSessionStore(rootURL: root)
        _ = try await store.createProvisional(session)
        let userCore = UserCore()
        await userCore.update(user: User(id: session.ownerUserID))
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { _, _, _, _ in }
        )
        await coordinator.reload()
        return UploadFixture(root: root, session: session, coordinator: coordinator)
    }

    private func makeFailedSession(
        sourceAvailability: AnalysisSourceAvailability
    ) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: "test-user",
            title: "Morning Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .failed,
            phase: .preparingVideo,
            failureKind: .preparing,
            sourceAvailability: sourceAvailability,
            sourceAssetIdentifier: sourceAvailability == .photoAsset ? "photo-asset" : nil,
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
            errorMessage: "failed",
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )
    }
}

private struct UploadFixture {
    let root: URL
    let session: AnalysisSession
    let coordinator: AnalysisSessionCoordinator

    func removeFiles() {
        try? FileManager.default.removeItem(at: root)
    }
}

@MainActor
private final class UploadInteractionSpy {
    let authorization: PhotoLibraryAuthorization
    private(set) var retrySessionIDs: [UUID] = []
    private(set) var openSettingsSessionIDs: [UUID] = []

    init(authorization: PhotoLibraryAuthorization) {
        self.authorization = authorization
    }

    var value: UploadAnalysisView.Interactions {
        UploadAnalysisView.Interactions(
            authorization: { self.authorization },
            retrySession: { self.retrySessionIDs.append($0) },
            openSettings: { self.openSettingsSessionIDs.append($0) }
        )
    }
}

@MainActor
private final class ScenePhaseDriver: ObservableObject {
    @Published var value: ScenePhase

    init(_ value: ScenePhase) {
        self.value = value
    }
}

private struct ScenePhaseView<Content: View>: View {
    @ObservedObject var driver: ScenePhaseDriver
    let content: Content

    var body: some View {
        content.environment(\.scenePhase, driver.value)
    }
}

@MainActor
private final class HostedView {
    let window: UIWindow
    let controller: UIViewController

    init<Content: View>(rootView: Content) {
        let controller = UIHostingController(rootView: rootView)
        let frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            window = UIWindow(windowScene: scene)
            window.frame = frame
        } else {
            window = UIWindow(frame: frame)
        }
        self.controller = controller
        self.window = window
        window.rootViewController = controller
        window.makeKeyAndVisible()
        flush()
    }

    func flush() {
        window.setNeedsLayout()
        window.layoutIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    }

    func alert() throws -> UIAlertController {
        flush()
        return try XCTUnwrap(controller.presentedViewController as? UIAlertController)
    }

    func button(label: String) throws -> UIButton {
        flush()
        return try XCTUnwrap(descendants(of: controller.view).first {
            ($0 as? UIButton)?.accessibilityLabel == label
        } as? UIButton)
    }

    private func descendants(of view: UIView) -> [UIView] {
        view.subviews + view.subviews.flatMap(descendants)
    }
}
