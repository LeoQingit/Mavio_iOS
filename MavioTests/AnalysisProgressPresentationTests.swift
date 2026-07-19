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

    @MainActor
    func testSessionMissingUploadRendersTheFivePreparingStages() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let sessionID = UUID()
        let hosted = HostedView(
            height: 400,
            rootView: UploadAnalysisView(
                sessionID: sessionID,
                coordinator: AnalysisSessionCoordinator(
                    store: AnalysisSessionStore(rootURL: root),
                    userCore: UserCore()
                ),
                flow: HomeAnalysisFlow()
            )
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .active, phase: .preparingVideo),
            [.loading, .inactive, .inactive, .inactive, .inactive]
        )
        await hosted.refresh()
        let expectedContentHeight = UploadAnalysisView.Metrics.sessionTopPadding
            + UploadAnalysisView.Metrics.sessionHeight
            + UploadAnalysisView.Metrics.progressTopPadding
            + UploadAnalysisView.Metrics.progressSize
            + UploadAnalysisView.Metrics.statsTopPadding
            + UploadAnalysisView.Metrics.statsHeight
            + UploadAnalysisView.Metrics.stagesTopPadding
            + AnalysisStageList.height
            + UploadAnalysisView.Metrics.bottomPadding
        XCTAssertEqual(
            try XCTUnwrap(hosted.tallestScrollContentHeight()),
            expectedContentHeight,
            accuracy: 1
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

    func testStageLeadingIconsSwitchOnlyWhenTheirStatusCompletes() {
        let defaultIcons = [
            MavioUI.Assets.iconAnalysisStepPreparing,
            MavioUI.Assets.iconAnalysisStepDetectingBallHits,
            MavioUI.Assets.iconAnalysisStepCreatingClips,
            MavioUI.Assets.iconAnalysisStepGeneratingSummary,
            MavioUI.Assets.iconAnalysisStepFinalizingResults
        ]
        let completedIcons = [
            MavioUI.Assets.iconAnalysisStepPreparing,
            MavioUI.Assets.iconAnalysisStepDetectingBallHitsComplete,
            MavioUI.Assets.iconAnalysisStepCreatingClipsComplete,
            MavioUI.Assets.iconAnalysisStepGeneratingSummaryComplete,
            MavioUI.Assets.iconAnalysisStepFinalizingResultsComplete
        ]

        for index in defaultIcons.indices {
            XCTAssertEqual(
                AnalysisStageList.leadingIconName(at: index, for: .inactive),
                defaultIcons[index]
            )
            XCTAssertEqual(
                AnalysisStageList.leadingIconName(at: index, for: .completed),
                completedIcons[index]
            )
        }

        let nonCompletedStates: [AnalysisProgressPresentation.StageState] = [
            .inactive,
            .loading,
            .failed
        ]
        for state in nonCompletedStates {
            XCTAssertEqual(
                AnalysisStageList.leadingIconName(at: 0, for: state),
                MavioUI.Assets.iconAnalysisStepPreparing
            )
            XCTAssertTrue(AnalysisStageList.leadingIconUsesTemplate(at: 0, for: state))
        }
        XCTAssertEqual(
            AnalysisStageList.leadingIconName(at: 0, for: .completed),
            MavioUI.Assets.iconAnalysisStepPreparing
        )
        XCTAssertFalse(AnalysisStageList.leadingIconUsesTemplate(at: 0, for: .completed))
        for index in 1..<defaultIcons.count {
            for state in nonCompletedStates {
                XCTAssertEqual(
                    AnalysisStageList.leadingIconName(at: index, for: state),
                    defaultIcons[index]
                )
                XCTAssertFalse(AnalysisStageList.leadingIconUsesTemplate(at: index, for: state))
            }
            XCTAssertFalse(AnalysisStageList.leadingIconUsesTemplate(at: index, for: .completed))
        }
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
        XCTAssertEqual(AnalysisProgressRing.progressCenterlineRadius(for: 210), 105)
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
    func testActualRetryControlStartsCoordinatorRetryExactlyOnceForAllowedFailedSession() async throws {
        let fixture = try await makeUploadFixture(
            sourceAvailability: .localFile,
            authorization: .denied
        )
        defer { fixture.finish() }
        let hosted = HostedView(
            rootView: UploadAnalysisView(
                sessionID: fixture.session.id,
                coordinator: fixture.coordinator,
                flow: HomeAnalysisFlow()
            )
        )

        let retry = try hosted.button(label: "Retry analysis")
        let initialInvocationCount = fixture.runner.invocationCount
        XCTAssertEqual(initialInvocationCount, 0)
        retry.sendActions(for: .touchUpInside)
        await fixture.runner.waitUntilStarted()

        let startedInvocationCount = fixture.runner.invocationCount
        XCTAssertEqual(startedInvocationCount, 1)
        XCTAssertNil(hosted.controller.presentedViewController)

        fixture.runner.finish()
        await fixture.coordinator.waitForAnalysisWorker(sessionID: fixture.session.id)
        let finalInvocationCount = fixture.runner.invocationCount
        XCTAssertEqual(finalInvocationCount, 1)
    }

    @MainActor
    func testDeniedPhotoAssetRetryPresentsExactAlertWithoutStartingRetry() async throws {
        let fixture = try await makeUploadFixture(
            sourceAvailability: .photoAsset,
            authorization: .denied
        )
        defer { fixture.finish() }
        let hosted = HostedView(
            rootView: UploadAnalysisView(
                sessionID: fixture.session.id,
                coordinator: fixture.coordinator,
                flow: HomeAnalysisFlow()
            )
        )

        let retry = try hosted.button(label: "Retry analysis")
        retry.sendActions(for: .touchUpInside)
        let alert = try await hosted.alert()
        XCTAssertEqual(alert.title, "Photos Access Required")
        XCTAssertEqual(alert.message, "Allow photo library access in Settings to choose videos.")
        XCTAssertEqual(alert.actions.count, 2)
        XCTAssertEqual(alert.actions.first { $0.title == "Cancel" }?.style, .cancel)
        XCTAssertEqual(alert.actions.first { $0.title == "Open Settings" }?.style, .default)

        await fixture.coordinator.waitForScheduling()
        let invocationCount = fixture.runner.invocationCount
        XCTAssertEqual(invocationCount, 0)
        XCTAssertEqual(fixture.settingsOpener.openedURLs, [])
        alert.dismiss(animated: false)
    }

    @MainActor
    func testPermissionAlertCancelActionDoesNotRetry() async throws {
        let fixture = try await makeUploadFixture(
            sourceAvailability: .photoAsset,
            authorization: .denied
        )
        defer { fixture.finish() }
        let actions = UploadPermissionAlertActions(
            sessionID: fixture.session.id,
            coordinator: fixture.coordinator
        )

        actions.perform(.cancel)
        await fixture.coordinator.waitForScheduling()

        XCTAssertEqual(fixture.runner.invocationCount, 0)
        XCTAssertEqual(fixture.settingsOpener.openedURLs, [])
    }

    @MainActor
    func testOpenSettingsAndForegroundReturnDoNotRetry() async throws {
        let fixture = try await makeUploadFixture(
            sourceAvailability: .photoAsset,
            authorization: .denied
        )
        defer { fixture.finish() }
        let phase = ScenePhaseDriver(.background)
        let actions = UploadPermissionAlertActions(
            sessionID: fixture.session.id,
            coordinator: fixture.coordinator
        )
        let hosted = HostedView(rootView: ScenePhaseView(driver: phase, content: actions))

        actions.perform(.openSettings)
        await fixture.coordinator.waitForScheduling()

        XCTAssertEqual(
            fixture.settingsOpener.openedURLs,
            [try XCTUnwrap(URL(string: UIApplication.openSettingsURLString))]
        )
        let invocationCountAfterOpeningSettings = fixture.runner.invocationCount
        XCTAssertEqual(invocationCountAfterOpeningSettings, 0)

        phase.value = .active
        hosted.layout()
        await fixture.coordinator.waitForScheduling()
        let invocationCountAfterForegroundReturn = fixture.runner.invocationCount
        XCTAssertEqual(invocationCountAfterForegroundReturn, 0)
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
        sourceAvailability: AnalysisSourceAvailability,
        authorization: PhotoLibraryAuthorization
    ) async throws -> UploadFixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let session = makeFailedSession(sourceAvailability: sourceAvailability)
        let store = AnalysisSessionStore(rootURL: root)
        _ = try await store.createProvisional(session)
        let userCore = UserCore()
        await userCore.update(user: User(id: session.ownerUserID))
        let runner = UploadAnalysisRunnerBarrier()
        let settingsOpener = SettingsOpenerSpy()
        let coordinator = AnalysisSessionCoordinator(
            store: store,
            userCore: userCore,
            analysisRunner: { _, _, _, _ in await runner.run() },
            photoLibraryAuthorization: { authorization },
            settingsURLOpener: settingsOpener.open
        )
        await coordinator.reload()
        coordinator.enterSession(session.id)
        await coordinator.waitForScheduling()
        return UploadFixture(
            root: root,
            session: session,
            coordinator: coordinator,
            runner: runner,
            settingsOpener: settingsOpener
        )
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
    let runner: UploadAnalysisRunnerBarrier
    let settingsOpener: SettingsOpenerSpy

    func finish() {
        runner.finish()
        try? FileManager.default.removeItem(at: root)
    }
}

private final class UploadAnalysisRunnerBarrier: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []
    private var isFinished = false

    var invocationCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedInvocationCount
    }

    func run() async {
        let waiters = recordInvocation()
        waiters.forEach { $0.resume() }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if isFinished {
                    lock.unlock()
                    continuation.resume()
                } else {
                    finishWaiters.append(continuation)
                    lock.unlock()
                }
            }
        } onCancel: {
            finish()
        }
    }

    private func recordInvocation() -> [CheckedContinuation<Void, Never>] {
        lock.lock()
        storedInvocationCount += 1
        let waiters = startWaiters
        startWaiters.removeAll()
        lock.unlock()
        return waiters
    }

    func waitUntilStarted() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if storedInvocationCount > 0 || isFinished {
                    lock.unlock()
                    continuation.resume()
                } else {
                    startWaiters.append(continuation)
                    lock.unlock()
                }
            }
        } onCancel: {
            finish()
        }
    }

    func finish() {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        isFinished = true
        let waiters = startWaiters + finishWaiters
        startWaiters.removeAll()
        finishWaiters.removeAll()
        lock.unlock()
        waiters.forEach { $0.resume() }
    }
}

@MainActor
private final class SettingsOpenerSpy {
    private(set) var openedURLs: [URL] = []

    func open(_ url: URL) {
        openedURLs.append(url)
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

    init<Content: View>(height: CGFloat = 844, rootView: Content) {
        let controller = UIHostingController(rootView: rootView)
        let frame = CGRect(x: 0, y: 0, width: 390, height: height)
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
        layout()
    }

    func layout() {
        window.setNeedsLayout()
        window.layoutIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    func refresh() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { [self] in
                layout()
                continuation.resume()
            }
        }
    }

    func alert() async throws -> UIAlertController {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { [self] in
                layout()
                continuation.resume()
            }
        }
        let alert = try XCTUnwrap(controller.presentedViewController as? UIAlertController)
        if let transitionCoordinator = alert.transitionCoordinator {
            await withCheckedContinuation { continuation in
                let registered = transitionCoordinator.animate(alongsideTransition: nil) { _ in
                    continuation.resume()
                }
                if !registered { continuation.resume() }
            }
        }
        alert.view.layoutIfNeeded()
        return alert
    }

    func button(label: String) throws -> UIButton {
        layout()
        return try XCTUnwrap(descendants(of: controller.view).first {
            ($0 as? UIButton)?.accessibilityLabel == label
        } as? UIButton)
    }

    func tallestScrollContentHeight() -> CGFloat? {
        layout()
        return descendants(of: controller.view)
            .compactMap { ($0 as? UIScrollView)?.contentSize.height }
            .max()
    }

    private func descendants(of view: UIView) -> [UIView] {
        view.subviews + view.subviews.flatMap(descendants)
    }
}
