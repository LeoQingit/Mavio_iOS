#if DEBUG
import CoreMedia
import SwiftUI

struct UIValidationDebugFixtureConfiguration: Equatable, Sendable {
    enum Scenario: String, Equatable, Sendable {
        case toastTour = "toast-tour"
        case clipsTransactions = "clips-transactions"
        case clipsSwipeBack = "clips-swipe-back"
        case uploadStates = "upload-states"
    }

    let scenario: Scenario

    init?(arguments: [String]) {
        guard arguments.contains("--ui-validation-fixture"),
              let flag = arguments.firstIndex(of: "--ui-validation-scenario"),
              arguments.indices.contains(flag + 1),
              let scenario = Scenario(rawValue: arguments[flag + 1]) else { return nil }
        self.scenario = scenario
    }
}

@MainActor
struct UIValidationDebugFixtureView: View {
    private enum ToastPage: Int, CaseIterable {
        case landing, login, signUp, forgotPassword, verification, signUpSuccess
        case home, upload, clips, credits, profile
    }

    let configuration: UIValidationDebugFixtureConfiguration
    @State private var coordinator: AnalysisSessionCoordinator
    @State private var flow = HomeAnalysisFlow()
    @StateObject private var authenticationModel: AuthenticationFlowModel
    @StateObject private var sessionState: AppSessionViewState
    @State private var toastPage = ToastPage.landing
    @State private var toast: ClipsToastState?
    @State private var feedbackPresenter = ClipsTaskFeedbackPresenter()
    @State private var taskQueue: ClipTaskQueue
    @State private var showsDeleteConfirmation = false
    @State private var showsFullScreenPlayback = false
    @State private var hasSeededClipsSwipeBack = false

    private let paths: AnalysisSessionPaths
    private let completedSession: AnalysisSession

    init(configuration: UIValidationDebugFixtureConfiguration) {
        self.configuration = configuration
        let session = Self.makeCompletedSession()
        let paths = Self.makePaths(sessionID: session.id)
        let coordinator = AnalysisSessionCoordinator()
        coordinator.installUIValidationFixture(session: session, paths: paths)
        _coordinator = State(initialValue: coordinator)
        _authenticationModel = StateObject(wrappedValue: AuthenticationFlowModel(
            onToast: { _, _ in },
            onAuthenticated: {}
        ))
        _sessionState = StateObject(wrappedValue: AppSessionViewState())
        let taskItems = session.clips.map(Self.taskItem)
        let taskItemsByID = Dictionary(uniqueKeysWithValues: taskItems.map { ($0.clipID, $0) })
        _taskQueue = State(initialValue: ClipTaskQueue(
            executor: UIValidationClipTaskExecutor(),
            resolveItems: { clipIDs in
                clipIDs.compactMap { taskItemsByID[$0] }
            }
        ))
        completedSession = session
        self.paths = paths
    }

    var body: some View {
        Group {
            switch configuration.scenario {
            case .toastTour:
                toastTour
            case .clipsTransactions:
                clipsTransactions
            case .clipsSwipeBack:
                clipsSwipeBack
            case .uploadStates:
                uploadStates
            }
        }
        .accessibilityIdentifier("ui-validation-\(configuration.scenario.rawValue)")
    }

    private var toastTour: some View {
        ZStack {
            toastPageView
                .id(toastPage)

            if let toast {
                MavioToastOverlay(text: toast.copy, style: toast.style)
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: MavioToastMotion.fadeDuration), value: toast?.id)
        .task { await runToastTour() }
    }

    @ViewBuilder
    private var toastPageView: some View {
        switch toastPage {
        case .landing:
            LoginRegistrationView()
        case .login:
            LoginView(flowModel: authenticationModel)
        case .signUp:
            SignUpView(flowModel: authenticationModel)
        case .forgotPassword:
            ForgotPasswordView(flowModel: authenticationModel)
        case .verification:
            VerificationCodeView(flowModel: authenticationModel, onGetStarted: {})
        case .signUpSuccess:
            SignUpSuccessView(flowModel: authenticationModel)
        case .home:
            HomeView(coordinator: coordinator, flow: flow)
        case .upload:
            UploadAnalysisView(
                sessionID: completedSession.id,
                coordinator: coordinator,
                flow: flow
            )
        case .clips:
            ClipsView(
                sessionID: completedSession.id,
                coordinator: coordinator,
                flow: flow
            )
        case .credits:
            CreditsView()
        case .profile:
            ProfileView(sessionState: sessionState, coordinator: coordinator)
        }
    }

    private var uploadStates: some View {
        UploadAnalysisView(
            sessionID: completedSession.id,
            coordinator: coordinator,
            flow: flow
        )
        .task { await runUploadStates() }
    }

    private var clipsTransactions: some View {
        ZStack {
            ClipsView(
                sessionID: completedSession.id,
                coordinator: coordinator,
                flow: flow
            )
            .blur(
                radius: showsFullScreenPlayback || showsDeleteConfirmation
                    ? ClipDeleteConfirmationLayout.backgroundBlurRadius
                    : 0
            )
            .zIndex(ClipsLayer.content.rawValue)

            ClipsTaskFeedbackOverlay(
                presenter: feedbackPresenter,
                thumbnail: { _ in
                    ZStack {
                        Color.black
                        Image(MavioUI.Assets.iconClipEmptyVideo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                    }
                },
                onCloseActive: {
                    Task { await taskQueue.stopCurrent() }
                },
                onRetryFailed: taskQueue.retryFailed,
                onCloseFailed: taskQueue.abandonFailed
            )
            .zIndex(ClipsLayer.feedback.rawValue)

            if showsFullScreenPlayback {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    FullScreenPlaybackView(
                        request: .clip(completedSession.clips[1]),
                        session: completedSession,
                        sourceURL: paths.source,
                        onDismiss: { showsFullScreenPlayback = false },
                        onFailure: {},
                        preparesPlayback: false
                    )
                }
                .transition(.opacity)
                .zIndex(ClipsLayer.fullScreenPlayer.rawValue)
            }

            if showsDeleteConfirmation {
                ZStack {
                    Color.black
                        .opacity(ClipDeleteConfirmationLayout.backdropOpacity)
                        .ignoresSafeArea()
                    ClipDeleteConfirmationView(
                        request: .single(completedSession.clips[0].id),
                        onDelete: { showsDeleteConfirmation = false },
                        onCancel: { showsDeleteConfirmation = false }
                    )
                }
                .transition(.opacity)
                .zIndex(ClipsLayer.confirmation.rawValue)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showsFullScreenPlayback)
        .animation(.easeInOut(duration: 0.2), value: showsDeleteConfirmation)
        .task { await runClipsTransactions() }
    }

    private var clipsSwipeBack: some View {
        @Bindable var flow = flow
        return NavigationStack(path: $flow.path) {
            Text("Clips swipe-back root")
                .accessibilityIdentifier("clips-swipe-back-root")
                .interactiveSwipeBack()
                .navigationDestination(for: HomeRoute.self) { route in
                    if case .clips(let sessionID) = route {
                        ClipsView(
                            sessionID: sessionID,
                            coordinator: coordinator,
                            flow: flow
                        )
                    }
                }
        }
        .task {
            guard !hasSeededClipsSwipeBack else { return }
            hasSeededClipsSwipeBack = true
            flow.showClips(completedSession.id)
        }
    }

    private func runToastTour() async {
        while !Task.isCancelled {
            for page in ToastPage.allCases {
                toast = nil
                toastPage = page
                guard await pause(.milliseconds(500)) else { return }
                toast = .failure("Something went wrong")
                guard await pause(.milliseconds(1_600)) else { return }
                toast = .success("Action completed")
                guard await pause(.milliseconds(1_600)) else { return }
            }
        }
    }

    private func runUploadStates() async {
        while !Task.isCancelled {
            for session in Self.uploadStateSessions(from: completedSession) {
                coordinator.installUIValidationFixture(session: session, paths: paths)
                guard await pause(.milliseconds(1_800)) else { return }
            }
        }
    }

    private func runClipsTransactions() async {
        let clips = completedSession.clips
        taskQueue.onEvent = { event in
            feedbackPresenter.consume(event)
        }
        while !Task.isCancelled {
            await taskQueue.stopAll()
            feedbackPresenter.clear()
            showsDeleteConfirmation = false
            showsFullScreenPlayback = false

            let download = ClipTaskBatch(operation: .download, clipIDs: clips.map(\.id))
            guard taskQueue.enqueue(download) else { return }
            guard await pause(.milliseconds(2_800)) else { return }
            showsDeleteConfirmation = true
            guard await pause(.milliseconds(1_500)) else { return }
            showsDeleteConfirmation = false
            let delete = ClipTaskBatch(operation: .delete, clipIDs: [clips[0].id])
            guard taskQueue.enqueue(delete) else { return }
            guard await pause(.milliseconds(6_800)) else { return }

            taskQueue.retryFailed()
            guard await pause(.milliseconds(5_000)) else { return }

            let stitch = ClipTaskBatch(
                operation: .stitch,
                clipIDs: clips.map(\.id),
                aggregateDuration: 32
            )
            guard taskQueue.enqueue(stitch) else { return }
            guard await pause(.milliseconds(5_000)) else { return }

            let covered = ClipTaskBatch(operation: .download, clipIDs: [clips[1].id])
            guard taskQueue.enqueue(covered) else { return }
            guard await pause(.milliseconds(900)) else { return }
            showsFullScreenPlayback = true
            guard await pause(.milliseconds(3_000)) else { return }
            showsFullScreenPlayback = false
            guard await pause(.milliseconds(3_800)) else { return }
            taskQueue.abandonFailed()
            guard await pause(.milliseconds(1_000)) else { return }
        }
    }

    private func pause(_ duration: Duration) async -> Bool {
        do {
            try await Task.sleep(for: duration)
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    private static func makePaths(sessionID: UUID) -> AnalysisSessionPaths {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-ui-validation-\(sessionID.uuidString)")
        return AnalysisSessionPaths(
            directory: directory,
            manifest: directory.appendingPathComponent("manifest.json"),
            source: directory.appendingPathComponent("source.mov"),
            thumbnails: directory.appendingPathComponent("thumbnails"),
            exports: directory.appendingPathComponent("exports"),
            checkpoint: directory.appendingPathComponent("checkpoint.json")
        )
    }

    private static func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: 600)
    }

    private static func range(_ start: Double, _ duration: Double) -> PersistedMediaTimeRange {
        PersistedMediaTimeRange(CMTimeRange(start: time(start), duration: time(duration)))
    }

    private static func makeCompletedSession() -> AnalysisSession {
        let hitIDs = (1...6).map {
            UUID(uuidString: String(format: "20000000-0000-0000-0000-%012d", $0))!
        }
        let clips = [
            AnalysisSessionClip(
                id: UUID(uuidString: "30000000-0000-0000-0000-000000000001")!,
                displayOrder: 1,
                sourceRange: range(8, 9),
                memberHitIDs: Array(hitIDs[0...1]),
                thumbnailFileName: "clip-1.png",
                cachedExportFileName: nil
            ),
            AnalysisSessionClip(
                id: UUID(uuidString: "30000000-0000-0000-0000-000000000002")!,
                displayOrder: 2,
                sourceRange: range(31, 12),
                memberHitIDs: Array(hitIDs[2...4]),
                thumbnailFileName: "clip-2.png",
                cachedExportFileName: nil
            ),
            AnalysisSessionClip(
                id: UUID(uuidString: "30000000-0000-0000-0000-000000000003")!,
                displayOrder: 3,
                sourceRange: range(61, 11),
                memberHitIDs: [hitIDs[5]],
                thumbnailFileName: "clip-3.png",
                cachedExportFileName: nil
            )
        ]
        let hits = hitIDs.enumerated().map { index, id in
            AnalysisSessionHit(
                id: id,
                timeRange: range(Double(index * 10 + 9), 0.1),
                confidence: 0.98,
                label: "hit"
            )
        }
        return AnalysisSession(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
            ownerUserID: "ui-validation",
            title: "Sunday Morning Session",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 12_000_000,
            sourceModificationDate: Date(timeIntervalSince1970: 1_700_000_000),
            originalDuration: PersistedMediaTime(time(90)),
            analysisOptionsVersion: 1,
            state: .completed,
            phase: .finalizingResults,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: hits.count,
            detectedClipCount: clips.count,
            hits: hits,
            clips: clips,
            keepRanges: clips.map(\.sourceRange),
            removedRanges: [range(0, 8), range(17, 14), range(43, 18), range(72, 18)],
            activeDuration: PersistedMediaTime(time(32)),
            deadDuration: PersistedMediaTime(time(58)),
            reviewReductionFraction: 58 / 90,
            errorMessage: nil,
            selectedClipID: clips[0].id,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 3
        )
    }

    private static func uploadStateSessions(from completed: AnalysisSession) -> [AnalysisSession] {
        func state(
            _ sessionState: AnalysisSessionState,
            _ phase: AnalysisPhase,
            _ progress: Double,
            failure: AnalysisFailureKind? = nil
        ) -> AnalysisSession {
            var value = completed
            value.state = sessionState
            value.phase = phase
            value.failureKind = failure
            value.stageName = phase.rawValue
            value.stageFraction = progress
            value.overallFraction = progress
            value.detectedHitCount = Int((progress * 18).rounded())
            value.detectedClipCount = Int((progress * 7).rounded())
            value.errorMessage = failure.map { "Fixture \($0.rawValue) failure" }
            return value
        }
        return [
            state(.active, .downloadingSource, 0.05),
            state(.paused, .downloadingSource, 0.12),
            state(.failed, .downloadingSource, 0.12, failure: .download),
            state(.active, .preparingVideo, 0.18),
            state(.failed, .preparingVideo, 0.18, failure: .preparing),
            state(.active, .detectingBallHits, 0.36),
            state(.active, .creatingClips, 0.56),
            state(.paused, .creatingClips, 0.56),
            state(.failed, .creatingClips, 0.56, failure: .analysis),
            state(.active, .generatingSummary, 0.74),
            state(.active, .finalizingResults, 0.91),
            completed
        ]
    }

    private static func taskItem(_ clip: AnalysisSessionClip) -> ClipTaskItem {
        ClipTaskItem(
            clipID: clip.id,
            displayOrder: clip.displayOrder,
            title: String(format: "Clip %02d", clip.displayOrder),
            duration: CMTimeGetSeconds(clip.sourceRange.cmTimeRange.duration),
            thumbnailURL: nil
        )
    }
}

@MainActor
private final class UIValidationClipTaskExecutor: ClipTaskExecuting {
    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void,
        committed: @escaping @Sendable ([UUID]) async -> Void
    ) async -> ClipTaskExecutionResult {
        switch batch.operation {
        case .download where items.count > 1:
            guard await report(0.25, after: .milliseconds(800), to: progress),
                  await report(0.34, after: .milliseconds(800), to: progress),
                  await report(0.72, after: .milliseconds(800), to: progress),
                  await wait(.milliseconds(3_000))
            else { return cancelledResult(for: batch) }
            return .init(succeededIDs: batch.clipIDs, failedIDs: [])

        case .download:
            guard await report(0.40, after: .milliseconds(400), to: progress),
                  await wait(.milliseconds(4_900))
            else { return cancelledResult(for: batch) }
            return .init(succeededIDs: [], failedIDs: batch.clipIDs)

        case .delete where batch.id == batch.originalBatchID:
            guard await report(0.45, after: .milliseconds(1_500), to: progress),
                  await wait(.milliseconds(1_500))
            else { return cancelledResult(for: batch) }
            return .init(succeededIDs: [], failedIDs: batch.clipIDs)

        case .delete:
            guard await report(0.78, after: .milliseconds(900), to: progress),
                  await wait(.milliseconds(900))
            else { return cancelledResult(for: batch) }
            return .init(succeededIDs: batch.clipIDs, failedIDs: [])

        case .stitch:
            guard await report(0.58, after: .milliseconds(900), to: progress),
                  await wait(.milliseconds(900))
            else { return cancelledResult(for: batch) }
            return .init(succeededIDs: batch.clipIDs, failedIDs: [])
        }
    }

    func cancelCurrent() async {}

    private func report(
        _ value: Double,
        after duration: Duration,
        to callback: @escaping @Sendable (Double) async -> Void
    ) async -> Bool {
        guard await wait(duration) else { return false }
        await callback(value)
        return true
    }

    private func wait(_ duration: Duration) async -> Bool {
        do {
            try await Task.sleep(for: duration)
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    private func cancelledResult(for batch: ClipTaskBatch) -> ClipTaskExecutionResult {
        .init(succeededIDs: [], failedIDs: batch.clipIDs)
    }
}
#endif
