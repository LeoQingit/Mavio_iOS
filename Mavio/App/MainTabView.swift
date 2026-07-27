import SwiftUI
import UIKit

enum ProfileRoute: Hashable {
    case credits
}

@MainActor
private final class MainTabRuntime: ObservableObject {
    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow
    let recordingFlow: RecordingFlow
    let recordingIntegration: RecordingIntegrationController
    let recordingTaskOwner = MainTabRecordingTaskOwner()
    let sessionDeletionFailureFeedback = MainTabSessionDeletionFailureFeedback()

    init(
        userCore: UserCore = .shared,
        analysisSessionStore: AnalysisSessionStore = AnalysisSessionStore()
    ) {
        let coordinator = AnalysisSessionCoordinator(
            store: analysisSessionStore,
            userCore: userCore
        )
        let flow = HomeAnalysisFlow()
        let recordingFlow = RecordingFlow(userCore: userCore)
        let cameraFactory = ProductionCameraViewModelFactory(
            coordinator: coordinator,
            releaseIdleTimer: { recordingFlow.releaseIdleTimer() }
        )
        self.coordinator = coordinator
        self.flow = flow
        self.recordingFlow = recordingFlow
        recordingIntegration = RecordingIntegrationController(
            flow: recordingFlow,
            identityProvider: {
                await userCore.currentIdentity()
            },
            cameraFactory: { configuration, orientation, identity in
                cameraFactory.make(
                    configuration: configuration,
                    orientation: orientation,
                    identity: identity
                )
            },
            beginRecordedPreparation: { preparation in
                try await coordinator.beginRecordedSourcePreparation(preparation)
            },
            showHome: { flow.showHome() },
            showUpload: { flow.showAnalysis($0) },
            presentToast: { _ in },
            coordinatorDidEnterBackground: { coordinator.pauseForBackground() },
            coordinatorDidBecomeActive: { coordinator.resumeAfterBackground() }
        )
    }
}

struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase

    enum Metrics {
        static let tabBarHeight: CGFloat = 56
        static let tabIconSize: CGFloat = 18
        static let tabLabelTopPadding: CGFloat = 5
        static let tabLabelHeight: CGFloat = 12
        static let tabBorderOpacity: Double = 0.05
        static let tabFillOpacity: Double = 0.9
        static let analysisCompletionHold: Duration = .milliseconds(600)

        static func tabBarTotalHeight(safeAreaBottom: CGFloat) -> CGFloat {
            tabBarHeight + safeAreaBottom
        }
    }

    enum Copy {
        static let home = "Home"
        static let profile = "Profile"
    }

    enum Tab: Hashable {
        case home
        case profile
    }

    enum CreditsNoticeDestination: Equatable {
        case none
        case present
        case pushProfile
    }

    @State private var selectedTab: Tab = .home
    @ObservedObject private var sessionState: AppSessionViewState
    @StateObject private var runtime: MainTabRuntime
    @State private var analysisCompletionTask: Task<Void, Never>?
    @State private var analysisCompletionSessionID: UUID?
    @State private var analysisCompletionGeneration: UInt64 = 0
    @State private var accountActionGeneration: UInt64 = 0
    @State private var profilePath: [ProfileRoute] = []
    @State private var creditsIsPresented = false
    @ObservedObject private var logoutConfirmation: MainTabLogoutConfirmation
    @ObservedObject private var accountDeletionConfirmation: MainTabAccountDeletionConfirmation
    @ObservedObject private var sessionDeletionConfirmation: MainTabSessionDeletionConfirmation
    private let creditsNoticePresentationRequestGeneration: UInt64

    private var coordinator: AnalysisSessionCoordinator { runtime.coordinator }
    private var flow: HomeAnalysisFlow { runtime.flow }
    private var recordingFlow: RecordingFlow { runtime.recordingFlow }
    private var recordingIntegration: RecordingIntegrationController {
        runtime.recordingIntegration
    }
    private var recordingTaskOwner: MainTabRecordingTaskOwner { runtime.recordingTaskOwner }
    private var sessionDeletionFailureFeedback: MainTabSessionDeletionFailureFeedback {
        runtime.sessionDeletionFailureFeedback
    }

    static func shouldShowTabBar(
        selectedTab: Tab,
        homePathIsEmpty: Bool,
        profilePathIsEmpty: Bool,
        isDestructiveConfirmationPresented: Bool = false
    ) -> Bool {
        guard !isDestructiveConfirmationPresented else { return false }
        return switch selectedTab {
        case .home:
            homePathIsEmpty
        case .profile:
            profilePathIsEmpty
        }
    }

    static func creditsNoticeDestination(
        selectedTab: Tab,
        profilePath: [ProfileRoute],
        isPresented: Bool
    ) -> CreditsNoticeDestination {
        guard !isPresented else { return .none }
        switch selectedTab {
        case .home:
            return .present
        case .profile:
            return profilePath.last == .credits ? .none : .pushProfile
        }
    }

    @MainActor
    init() {
        self.init(sessionState: AppSessionViewState())
    }

    @MainActor
    init(
        sessionState: AppSessionViewState,
        userCore: UserCore = .shared,
        analysisSessionStore: AnalysisSessionStore = AnalysisSessionStore(),
        creditsNoticePresentationRequestGeneration: UInt64 = 0
    ) {
        self.init(
            sessionState: sessionState,
            userCore: userCore,
            analysisSessionStore: analysisSessionStore,
            logoutConfirmation: MainTabLogoutConfirmation(),
            accountDeletionConfirmation: MainTabAccountDeletionConfirmation(),
            sessionDeletionConfirmation: MainTabSessionDeletionConfirmation(),
            creditsNoticePresentationRequestGeneration:
                creditsNoticePresentationRequestGeneration
        )
    }

    @MainActor
    init(
        sessionState: AppSessionViewState,
        userCore: UserCore = .shared,
        analysisSessionStore: AnalysisSessionStore = AnalysisSessionStore(),
        logoutConfirmation: MainTabLogoutConfirmation,
        accountDeletionConfirmation: MainTabAccountDeletionConfirmation,
        sessionDeletionConfirmation: MainTabSessionDeletionConfirmation,
        creditsNoticePresentationRequestGeneration: UInt64 = 0
    ) {
        _sessionState = ObservedObject(wrappedValue: sessionState)
        _logoutConfirmation = ObservedObject(wrappedValue: logoutConfirmation)
        _accountDeletionConfirmation = ObservedObject(
            wrappedValue: accountDeletionConfirmation
        )
        _sessionDeletionConfirmation = ObservedObject(
            wrappedValue: sessionDeletionConfirmation
        )
        self.creditsNoticePresentationRequestGeneration =
            creditsNoticePresentationRequestGeneration
        _runtime = StateObject(
            wrappedValue: MainTabRuntime(
                userCore: userCore,
                analysisSessionStore: analysisSessionStore
            )
        )
    }

    var body: some View {
        lifecycleView
    }

    private var mainContent: some View {
        @Bindable var flow = flow
        return LogoutConfirmationLayer(
            isPresented: logoutConfirmation.isPresented,
            onConfirm: {
                logoutConfirmation.confirm(
                    currentIdentity: sessionState.currentIdentity,
                    isLoggingOut: sessionState.isLoggingOut
                ) { identity in
                    Task { @MainActor in await performLogout(expectedIdentity: identity) }
                }
            },
            onCancel: { logoutConfirmation.cancel() }
        ) {
            AccountDeletionConfirmationLayer(
                isPresented: accountDeletionConfirmation.isPresented,
                onConfirm: {
                    accountDeletionConfirmation.confirm(
                        currentIdentity: sessionState.currentIdentity,
                        isDeletingAccount: sessionState.isDeletingAccount
                    ) { identity in
                        Task { @MainActor in await performDeleteAccount(expectedIdentity: identity) }
                    }
                },
                onCancel: {
                    accountDeletionConfirmation.cancel()
                }
            ) {
                SessionDeletionConfirmationLayer(
                    isPresented: sessionDeletionConfirmation.isPresented,
                    onConfirm: {
                        sessionDeletionConfirmation.confirm(
                            currentIdentity: sessionState.currentIdentity
                        ) { request in
                            Task { @MainActor in await performDeleteSession(request) }
                        }
                    },
                    onCancel: { sessionDeletionConfirmation.cancel() }
                ) {
                ZStack {
                GeometryReader { geometry in
                    ZStack(alignment: .bottom) {
                        TabView(selection: $selectedTab) {
                            NavigationStack(path: $flow.path) {
                                HomeView(
                                    sessionState: sessionState,
                                    coordinator: coordinator,
                                    flow: flow,
                                    onUpload: startUpload,
                                    onRecord: startHomeRecording,
                                    onCredits: presentCreditsIfNeeded,
                                    onOpenSession: openSession,
                                    onRequestDeleteSession: requestDeleteSession
                                )
                                .interactiveSwipeBack()
                                .navigationDestination(for: HomeRoute.self) { route in
                                    switch route {
                                    case .videoPicker:
                                        VideoPickerView(coordinator: coordinator, flow: flow)
                                    case .analysis(let id):
                                        UploadAnalysisView(
                                            sessionID: id,
                                            coordinator: coordinator,
                                            flow: flow
                                        )
                                    case .clips(let id):
                                        ClipsView(
                                            sessionID: id,
                                            coordinator: coordinator,
                                            flow: flow,
                                            noticeCoordinator: sessionState.creditsNoticeCoordinator
                                        )
                                    }
                                }
                            }
                            .tag(Tab.home)
                            .toolbar(.hidden, for: .tabBar)

                            NavigationStack(path: $profilePath) {
                                ProfileRootView(
                                    sessionState: sessionState,
                                    coordinator: coordinator,
                                    onRecordingTips: startProfileRecording,
                                    onLogout: {
                                        guard let identity = sessionState.currentIdentity else {
                                            return
                                        }
                                        accountDeletionConfirmation.cancel()
                                        sessionDeletionConfirmation.cancel()
                                        logoutConfirmation.present(identity: identity)
                                    },
                                    onRequestDeleteAccount: {
                                        guard let identity = sessionState.currentIdentity else { return }
                                        logoutConfirmation.cancel()
                                        sessionDeletionConfirmation.cancel()
                                        accountDeletionConfirmation.present(identity: identity)
                                    }
                                )
                                .interactiveSwipeBack()
                                .navigationDestination(for: ProfileRoute.self) { route in
                                    switch route {
                                    case .credits:
                                        CreditsView(
                                            sessionState: sessionState,
                                            navigationControl: .back
                                        )
                                    }
                                }
                            }
                            .tag(Tab.profile)
                            .preferredColorScheme(.dark)
                            .toolbar(.hidden, for: .tabBar)
                        }
                        if MainTabView.shouldShowTabBar(
                            selectedTab: selectedTab,
                            homePathIsEmpty: flow.path.isEmpty,
                            profilePathIsEmpty: profilePath.isEmpty,
                            isDestructiveConfirmationPresented:
                                logoutConfirmation.isPresented
                                || accountDeletionConfirmation.isPresented
                                || sessionDeletionConfirmation.isPresented
                        ) {
                            tabBar(safeAreaBottom: geometry.safeAreaInsets.bottom)
                        }
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                    .background(MavioUI.Colors.background.ignoresSafeArea())
                }

                if recordingFlow.isFullscreenPresented {
                    RecordingFlowView(
                        flow: recordingFlow,
                        cameraViewModel: recordingIntegration.cameraViewModel,
                        cameraHandlesScenePhase: false,
                        onAction: runRecordingViewAction,
                        onCameraOutput: cameraOutputHandler(
                            for: recordingIntegration.cameraViewModel
                        )
                    )
                        .zIndex(1)
                }

                if let toast = recordingIntegration.presentedToast {
                    MavioToastOverlay(text: toast, style: toastStyle(for: toast))
                        .transition(.opacity)
                        .zIndex(2)
                }
            }
            }
            }
        }
        .animation(
            .easeInOut(duration: ClipDeleteConfirmationLayout.animationDuration),
            value: logoutConfirmation.isPresented
        )
        .animation(
            .easeInOut(duration: ClipDeleteConfirmationLayout.animationDuration),
            value: accountDeletionConfirmation.isPresented
        )
        .animation(
            .easeInOut(duration: ClipDeleteConfirmationLayout.animationDuration),
            value: sessionDeletionConfirmation.isPresented
        )
    }

    private var sessionObservedView: some View {
        mainContent
        .fullScreenCover(isPresented: $creditsIsPresented) {
            CreditsView(
                sessionState: sessionState,
                navigationControl: .close
            )
        }
        .animation(
            .easeInOut(duration: MavioToastMotion.fadeDuration),
            value: recordingIntegration.presentedToast
        )
        .task {
            if sessionState.currentIdentity != nil {
                await coordinator.reload()
            }
            await MainTabRecordingPresentationAction.perform(
                coordinator: coordinator,
                flow: flow,
                present: { recordingIntegration.present($0) }
            )
            #if DEBUG
            if let rawID = ProcessInfo.processInfo.environment["MAVIO_DEBUG_CLIPS_SESSION_ID"],
               let sessionID = UUID(uuidString: rawID) {
                runOwnedAction(tab: .home, homePath: flow.path) {
                    guard coordinator.session(id: sessionID) != nil else { return }
                    flow.showClips(sessionID)
                }
            }
            #endif
        }
        .onChange(of: coordinator.completedSessionID) { _, sessionID in
            guard let sessionID else { return }
            _ = coordinator.consumeCompletedSessionID()
            analysisCompletionTask?.cancel()
            analysisCompletionGeneration &+= 1
            let generation = analysisCompletionGeneration
            analysisCompletionSessionID = sessionID
            analysisCompletionTask = Task { @MainActor in
                defer {
                    if analysisCompletionGeneration == generation {
                        analysisCompletionTask = nil
                        analysisCompletionSessionID = nil
                    }
                }
                await MainTabCompletionNavigation.perform(
                    sessionID: sessionID,
                    session: { coordinator.session(id: $0) },
                    navigate: { flow.showClipsAfterCompletion($0) }
                )
            }
        }
        .onChange(of: accountDeletionConfirmation.isPresented) { _, _ in
            releaseSessionDeletionFailureFeedbackIfPossible()
        }
        .onChange(of: logoutConfirmation.isPresented) { _, _ in
            releaseSessionDeletionFailureFeedbackIfPossible()
        }
        .onChange(of: sessionDeletionConfirmation.isPresented) { _, _ in
            releaseSessionDeletionFailureFeedbackIfPossible()
        }
        .onChange(of: coordinator.recordingPresentationSessionID) { _, _ in
            Task { @MainActor in
                await MainTabRecordingPresentationAction.perform(
                    coordinator: coordinator,
                    flow: flow,
                    present: { recordingIntegration.present($0) }
                )
            }
        }
        .onChange(of: flow.path) { previous, current in
            accountActionGeneration &+= 1
            handleRouteTransition(from: previous, to: current)
            updateSupportedOrientation()
        }
        .onChange(of: selectedTab) {
            accountActionGeneration &+= 1
            updateSupportedOrientation()
        }
        .onChange(of: sessionState.currentIdentity) { previous, current in
            currentIdentityChanged(from: previous, to: current)
        }
        .onChange(of: profilePath) {
            accountActionGeneration &+= 1
        }
        .onChange(of: creditsNoticePresentationRequestGeneration) {
            openCreditsFromNotice()
        }
    }

    private var recordingObservedView: some View {
        sessionObservedView
        .onChange(of: recordingFlow.route) {
            updateSupportedOrientation()
            recordingIntegration.recordingRouteChanged(recordingFlow.route)
        }
        .onChange(of: recordingFlow.cameraReadyAttempt) {
            Task { @MainActor in
                await recordingIntegration.synchronizeCameraRoute()
            }
        }
        .onChange(of: recordingFlow.output) {
            guard let disposition = recordingIntegration.consumeFlowOutput() else { return }
            selectedTab = disposition.source == .home ? .home : .profile
            if let presentation = disposition.presentation {
                flow.showHome()
                recordingIntegration.present(presentation)
            }
        }
        .onChange(of: recordingFlow.isFullscreenPresented) { _, isPresented in
            sessionState.creditsNoticeCoordinator.setBlocker(
                .recording,
                isBlocked: isPresented
            )
        }
    }

    private var lifecycleView: some View {
        recordingObservedView
        .onChange(of: scenePhase) { _, phase in
            let applicationPhase = recordingApplicationPhase(phase)
            recordingIntegration.applicationPhaseChanged(applicationPhase)
            if applicationPhase == .active {
                recordingTaskOwner.resumeAfterSettingsWhenCurrentCompletes(recordingFlow)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            recordCurrentLandscapeOrientation()
        }
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            recordCurrentLandscapeOrientation()
            updateSupportedOrientation()
            sessionState.creditsNoticeCoordinator.setBlocker(
                .recording,
                isBlocked: recordingFlow.isFullscreenPresented
            )
        }
        .onDisappear {
            sessionState.creditsNoticeCoordinator.setBlocker(.recording, isBlocked: false)
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
            analysisCompletionTask?.cancel()
            analysisCompletionGeneration &+= 1
            analysisCompletionTask = nil
            analysisCompletionSessionID = nil
            sessionDeletionFailureFeedback.clear()
            recordingTaskOwner.cancel()
            accountActionGeneration &+= 1
            Task { @MainActor in await recordingIntegration.cancel() }
        }
        .overlay {
            if let alert = recordingFlow.permissionAlert {
                MavioDialogView(
                    title: alert.title,
                    message: alert.message,
                    primaryTitle: alert.settingsButtonTitle,
                    onPrimary: {
                        runRecordingAction {
                            await recordingFlow.respondToPermissionAlert(.openSettings)
                        }
                    },
                    secondaryTitle: alert.cancelButtonTitle,
                    onSecondary: {
                        runRecordingAction {
                            await recordingFlow.respondToPermissionAlert(.cancel)
                        }
                    }
                )
            }
        }
    }

    private func toastStyle(for toast: String) -> MavioToastStyle {
        toast == CameraToast.recordingStopped.rawValue ? .success : .warning
    }

    private func presentCreditsIfNeeded() {
        guard !creditsIsPresented else { return }
        creditsIsPresented = true
    }

    private func openCreditsFromNotice() {
        switch Self.creditsNoticeDestination(
            selectedTab: selectedTab,
            profilePath: profilePath,
            isPresented: creditsIsPresented
        ) {
        case .none:
            break
        case .present:
            creditsIsPresented = true
        case .pushProfile:
            profilePath.append(.credits)
        }
    }

    private func recordCurrentLandscapeOrientation() {
        guard let orientation = RecordingLandscapeOrientation(
            deviceOrientation: UIDevice.current.orientation
        ) else {
            return
        }
        recordingFlow.recordRecentLandscape(orientation)
    }

    private func handleRouteTransition(from previous: [HomeRoute], to current: [HomeRoute]) {
        if MainTabToastRoutePolicy.shouldDismissRecordingToast(entering: current) {
            recordingIntegration.dismissToast()
        }

        let previousID = analysisSessionID(in: previous)
        let currentID = analysisSessionID(in: current)
        guard previousID != currentID else { return }

        if let currentID {
            coordinator.enterSession(currentID)
        }
        if let previousID {
            coordinator.leaveSession(previousID, destination: .home)
        }
    }

    private func updateSupportedOrientation() {
        MainTabOrientationPolicy.update(
            for: flow.path,
            isHomeSelected: selectedTab == .home,
            recordingIsFullscreen: recordingFlow.isFullscreenPresented
        )
    }

    private func runRecordingAction(
        _ action: @escaping @MainActor () async -> Void
    ) {
        recordingTaskOwner.run(action)
    }

    private func runOwnedAction(
        tab: Tab,
        homePath: [HomeRoute]? = nil,
        profilePath: [ProfileRoute]? = nil,
        requiresWrite: Bool = true,
        _ action: @escaping @MainActor () async -> Void
    ) {
        let context = MainTabAccountActionContext(
            generation: accountActionGeneration,
            tab: tab,
            homePath: homePath,
            profilePath: profilePath
        )
        Task { @MainActor in
            let identity = await sessionState.admitAccountAction(requiresWrite: requiresWrite) {
                context.isCurrent(
                    generation: accountActionGeneration,
                    selectedTab: selectedTab,
                    homePath: flow.path,
                    profilePath: self.profilePath
                )
            }
            guard identity != nil else { return }
            guard context.isCurrent(
                generation: accountActionGeneration,
                selectedTab: selectedTab,
                homePath: flow.path,
                profilePath: self.profilePath
            ) else {
                return
            }
            await action()
        }
    }

    private func startUpload() {
        runOwnedAction(tab: .home, homePath: flow.path) {
            flow.showPicker()
        }
    }

    private func startHomeRecording() {
        runOwnedAction(tab: .home, homePath: flow.path) {
            await recordingFlow.start(source: .home)
        }
    }

    private func startProfileRecording() {
        runOwnedAction(tab: .profile, profilePath: profilePath) {
            await recordingFlow.start(source: .profile)
        }
    }

    private func performLogout(expectedIdentity: UserSessionIdentity) async {
        guard sessionState.currentIdentity == expectedIdentity else { return }
        let flow = flow
        let recordingTaskOwner = recordingTaskOwner
        let recordingIntegration = recordingIntegration
        let coordinator = coordinator
        await MainTabLogoutAction.perform(
            sessionState: sessionState,
            completeAccountExit: {
                flow.showHome()
                recordingTaskOwner.cancel()
                analysisCompletionTask?.cancel()
                analysisCompletionGeneration &+= 1
                analysisCompletionTask = nil
                analysisCompletionSessionID = nil
                await recordingIntegration.cancel()
                await coordinator.pauseForRetiredLogout(
                    capturedIdentity: expectedIdentity
                )
            }
        )
    }

    private func performDeleteAccount(expectedIdentity: UserSessionIdentity) async {
        let flow = flow
        let recordingTaskOwner = recordingTaskOwner
        let recordingIntegration = recordingIntegration
        let coordinator = coordinator
        await sessionState.deleteAccount(
            confirmed: true,
            expectedIdentity: expectedIdentity,
            completeAccountExit: {
                flow.showHome()
                recordingTaskOwner.cancel()
                analysisCompletionTask?.cancel()
                analysisCompletionGeneration &+= 1
                analysisCompletionTask = nil
                analysisCompletionSessionID = nil
                await recordingIntegration.cancel()
                await coordinator.pauseForRetiredLogout(capturedIdentity: expectedIdentity)
            }
        )
    }

    private func openSession(_ session: AnalysisSession) {
        runOwnedAction(tab: .home, homePath: flow.path, requiresWrite: false) {
            guard coordinator.session(id: session.id) != nil else { return }
            flow.showSession(
                session.id,
                state: session.state,
                hasClips: !session.clips.isEmpty
            )
        }
    }

    private func requestDeleteSession(_ session: AnalysisSession) {
        guard !logoutConfirmation.isPresented,
              !accountDeletionConfirmation.isPresented,
              let identity = sessionState.currentIdentity else { return }
        if analysisCompletionSessionID == session.id {
            analysisCompletionTask?.cancel()
            analysisCompletionGeneration &+= 1
            analysisCompletionTask = nil
            analysisCompletionSessionID = nil
        }
        Task { @MainActor in
            guard let request = await coordinator.deletionRequest(
                for: session.id,
                identity: identity
            ),
            sessionState.currentIdentity == identity,
            coordinator.session(id: session.id) != nil,
            !logoutConfirmation.isPresented,
            !accountDeletionConfirmation.isPresented else { return }
            accountDeletionConfirmation.cancel()
            sessionDeletionConfirmation.present(request)
        }
    }

    private func performDeleteSession(_ request: AnalysisSessionDeletionRequest) async {
        defer { sessionDeletionConfirmation.deletionDidFinish(request.id) }
        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { try await coordinator.deleteSession(request) },
            currentIdentity: { sessionState.currentIdentity },
            sessionExists: { coordinator.session(id: request.id) != nil },
            presentWarning: { _ in
                sessionDeletionFailureFeedback.deletionFailed(
                    request,
                    isBlocked: destructiveConfirmationIsPresented,
                    currentIdentity: sessionState.currentIdentity,
                    sessionExists: { coordinator.session(id: $0) != nil },
                    presentWarning: {
                        sessionState.presentToast(text: $0, style: .warning)
                    }
                )
            }
        )
    }

    private var destructiveConfirmationIsPresented: Bool {
        logoutConfirmation.isPresented
            || accountDeletionConfirmation.isPresented
            || sessionDeletionConfirmation.isPresented
    }

    private func releaseSessionDeletionFailureFeedbackIfPossible() {
        sessionDeletionFailureFeedback.releaseIfPossible(
            isBlocked: destructiveConfirmationIsPresented,
            currentIdentity: sessionState.currentIdentity,
            sessionExists: { coordinator.session(id: $0) != nil },
            presentWarning: { sessionState.presentToast(text: $0, style: .warning) }
        )
    }

    private func currentIdentityChanged(
        from previous: UserSessionIdentity?,
        to current: UserSessionIdentity?
    ) {
        sessionDeletionFailureFeedback.identityDidChange(to: current)
        if current == nil || (previous != nil && previous != current) {
            accountActionGeneration &+= 1
            flow.showHome()
            profilePath.removeAll()
            coordinator.hidePublishedAccountState()
        }
        Task { @MainActor in
            if current == nil {
                await coordinator.identityDidDisappear()
            } else if previous != nil, previous != current {
                await coordinator.identityDidDisappear()
                guard sessionState.currentIdentity == current else { return }
                await coordinator.reload()
            } else {
                await coordinator.reload()
            }
        }
    }

    private func runRecordingViewAction(_ action: RecordingFlowViewAction) {
        runRecordingAction {
            switch action {
            case .closeGuide:
                await recordingFlow.closeGuide()
            case .skipGuide:
                await recordingFlow.skipGuide()
            case .advanceGuide:
                await recordingFlow.advanceGuide()
            case .backGuide:
                await recordingFlow.backGuide()
            }
        }
    }

    private func cameraOutputHandler(
        for model: CameraViewModel?
    ) -> (CameraNavigationOutput) -> Void {
        { output in
            guard let model else { return }
            Task { @MainActor in
                await recordingIntegration.handleCameraOutput(output, from: model)
            }
        }
    }

    private func recordingApplicationPhase(_ phase: ScenePhase) -> RecordingApplicationPhase {
        switch phase {
        case .active: .active
        case .inactive: .inactive
        case .background: .background
        @unknown default: .inactive
        }
    }

    private func analysisSessionID(in path: [HomeRoute]) -> UUID? {
        guard let route = path.last, case .analysis(let id) = route else { return nil }
        return id
    }

    private func tabBar(safeAreaBottom: CGFloat) -> some View {
        HStack(spacing: 0) {
            tabButton(
                tab: .home,
                title: Copy.home,
                selectedIcon: MavioUI.Assets.iconTabHomeSelected,
                unselectedIcon: MavioUI.Assets.iconTabHome
            )

            tabButton(
                tab: .profile,
                title: Copy.profile,
                selectedIcon: MavioUI.Assets.iconTabProfileSelected,
                unselectedIcon: MavioUI.Assets.iconTabProfile
            )
        }
        .frame(height: Metrics.tabBarHeight, alignment: .top)
        .padding(.bottom, safeAreaBottom)
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.tabBarTotalHeight(safeAreaBottom: safeAreaBottom), alignment: .top)
        .background {
            Rectangle()
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(Metrics.tabFillOpacity))
        }
        .overlay {
            Rectangle()
                .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func tabButton(tab: Tab, title: String, selectedIcon: String, unselectedIcon: String) -> some View {
        let isSelected = selectedTab == tab

        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 0) {
                Image(isSelected ? selectedIcon : unselectedIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.tabIconSize, height: Metrics.tabIconSize)

                Text(title)
                    .font(MavioUI.Typography.inter(10))
                    .foregroundStyle(isSelected ? MavioUI.Colors.primary : Color.white.opacity(0.5))
                    .frame(height: Metrics.tabLabelHeight)
                    .padding(.top, Metrics.tabLabelTopPadding)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Metrics.tabBarHeight, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(
            tab == .profile ? "mavio.tab.main.profile" : "mavio.tab.main.home"
        )
    }
}

struct MainTabAccountActionContext: Equatable {
    let generation: UInt64
    let tab: MainTabView.Tab
    let homePath: [HomeRoute]?
    let profilePath: [ProfileRoute]?

    func isCurrent(
        generation: UInt64,
        selectedTab: MainTabView.Tab,
        homePath: [HomeRoute],
        profilePath: [ProfileRoute]
    ) -> Bool {
        self.generation == generation
            && tab == selectedTab
            && (self.homePath.map { $0 == homePath } ?? true)
            && (self.profilePath.map { $0 == profilePath } ?? true)
    }
}

@MainActor
final class MainTabRecordingTaskOwner {
    private var currentTask: Task<Void, Never>?
    private var currentIdentity: UInt?
    private var followUpTask: Task<Void, Never>?
    private var followUpIdentity: UInt?
    private var generation: UInt = 0
    private var identitySequence: UInt = 0

    var hasCurrentAction: Bool {
        currentTask != nil || followUpTask != nil
    }

    func run(_ action: @escaping @MainActor () async -> Void) {
        guard currentTask == nil, followUpTask == nil else { return }
        generation &+= 1
        let taskGeneration = generation
        let taskIdentity = nextIdentity()
        currentIdentity = taskIdentity
        currentTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                finishCurrent(identity: taskIdentity, generation: taskGeneration)
            }
            guard !Task.isCancelled,
                  generation == taskGeneration,
                  currentIdentity == taskIdentity else {
                return
            }
            await action()
        }
    }

    func runAfterCurrent(_ action: @escaping @MainActor () async -> Void) {
        guard followUpTask == nil else { return }
        let predecessor = currentTask
        let taskGeneration = generation
        let taskIdentity = nextIdentity()
        followUpIdentity = taskIdentity
        followUpTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                finishFollowUp(identity: taskIdentity, generation: taskGeneration)
            }
            await predecessor?.value
            guard !Task.isCancelled,
                  generation == taskGeneration,
                  followUpIdentity == taskIdentity else {
                return
            }
            await action()
        }
    }

    func resumeAfterSettingsWhenCurrentCompletes(
        _ flow: RecordingFlow,
        completion: @escaping @MainActor () -> Void = {}
    ) {
        runAfterCurrent {
            await flow.resumeAfterSettings()
            completion()
        }
    }

    func cancel() {
        generation &+= 1
        currentTask?.cancel()
        currentTask = nil
        currentIdentity = nil
        followUpTask?.cancel()
        followUpTask = nil
        followUpIdentity = nil
    }

    private func nextIdentity() -> UInt {
        identitySequence &+= 1
        return identitySequence
    }

    private func finishCurrent(identity: UInt, generation taskGeneration: UInt) {
        guard generation == taskGeneration, currentIdentity == identity else { return }
        currentTask = nil
        currentIdentity = nil
    }

    private func finishFollowUp(identity: UInt, generation taskGeneration: UInt) {
        guard generation == taskGeneration, followUpIdentity == identity else { return }
        followUpTask = nil
        followUpIdentity = nil
    }
}

@MainActor
enum MainTabLogoutAction {
    typealias SessionClear = @MainActor () async -> Void

    static func perform(
        sessionState: AppSessionViewState,
        completeAccountExit: @escaping @MainActor () async -> Void
    ) async {
        await sessionState.logout(completeAccountExit: completeAccountExit)
    }

    // Compatibility seam retained for focused recording integration tests.
    static func perform(
        coordinator: AnalysisSessionCoordinator,
        clearSession: @escaping SessionClear,
        onLogout: @escaping @MainActor () -> Void
    ) async {
        await coordinator.pauseForLogout()
        await clearSession()
        onLogout()
    }
}

enum MainTabToastRoutePolicy {
    static func shouldDismissRecordingToast(entering path: [HomeRoute]) -> Bool {
        guard case .clips? = path.last else { return false }
        return true
    }
}

@MainActor
enum MainTabRecordingPresentationAction {
    static func perform(
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        present: @MainActor (CameraToast) -> Void
    ) async {
        guard let sessionID = coordinator.recordingPresentationSessionID,
              let presentation = await coordinator.consumeRecordingPresentation(
                for: sessionID
              ) else {
            return
        }
        if presentation == .recordingFailed { flow.showHome() }
        present(presentation)
    }
}

@MainActor
enum MainTabOrientationPolicy {
    static func update(
        for path: [HomeRoute],
        isHomeSelected: Bool,
        recordingIsFullscreen: Bool
    ) {
        guard !recordingIsFullscreen else { return }
        if isHomeSelected, case .clips? = path.last {
            RecordingSupportedOrientationLock.mask = nil
        } else {
            RecordingSupportedOrientationLock.mask = .portrait
        }
    }
}

@MainActor
enum MainTabCompletionNavigation {
    typealias Hold = @MainActor (Duration) async throws -> Void

    static func perform(
        sessionID: UUID,
        hold: Hold = { try await Task.sleep(for: $0) },
        session: (UUID) -> AnalysisSession?,
        navigate: (UUID) -> Void
    ) async {
        do {
            try await hold(MainTabView.Metrics.analysisCompletionHold)
        } catch {
            return
        }
        guard let session = session(sessionID), canNavigate(to: session) else { return }
        navigate(sessionID)
    }

    static func canNavigate(to session: AnalysisSession) -> Bool {
        session.state == .completed && !session.clips.isEmpty
    }
}

@MainActor
enum MainTabSessionDeletionAction {
    static func perform(
        request: AnalysisSessionDeletionRequest,
        delete: () async throws -> Void,
        currentIdentity: () -> UserSessionIdentity?,
        sessionExists: () -> Bool,
        presentWarning: (String) -> Void
    ) async {
        do {
            try await delete()
        } catch {
            guard currentIdentity() == request.identity, sessionExists() else { return }
            presentWarning(MainTabSessionDeletionConfirmation.Copy.failureToast)
        }
    }
}

@MainActor
final class MainTabSessionDeletionFailureFeedback {
    private var pendingRequest: AnalysisSessionDeletionRequest?

    func deletionFailed(
        _ request: AnalysisSessionDeletionRequest,
        isBlocked: Bool,
        currentIdentity: UserSessionIdentity?,
        sessionExists: (UUID) -> Bool,
        presentWarning: (String) -> Void
    ) {
        pendingRequest = request
        releaseIfPossible(
            isBlocked: isBlocked,
            currentIdentity: currentIdentity,
            sessionExists: sessionExists,
            presentWarning: presentWarning
        )
    }

    func releaseIfPossible(
        isBlocked: Bool,
        currentIdentity: UserSessionIdentity?,
        sessionExists: (UUID) -> Bool,
        presentWarning: (String) -> Void
    ) {
        guard !isBlocked, let request = pendingRequest else { return }
        pendingRequest = nil
        guard request.identity == currentIdentity,
              sessionExists(request.id) else { return }
        presentWarning(MainTabSessionDeletionConfirmation.Copy.failureToast)
    }

    func identityDidChange(to identity: UserSessionIdentity?) {
        guard pendingRequest?.identity != identity else { return }
        clear()
    }

    func clear() {
        pendingRequest = nil
    }
}

@MainActor
final class MainTabSessionDeletionConfirmation: ObservableObject {
    enum Copy {
        static let title = "Delete this session?"
        static let message = "This permanently deletes this session and all its clips."
        static let confirm = "Delete"
        static let cancel = "Cancel"
        static let failureToast = "Couldn't delete session. Try again."
    }

    @Published private(set) var presentedRequest: AnalysisSessionDeletionRequest?
    private var deletingSessionIDs: Set<UUID> = []

    var isPresented: Bool { presentedRequest != nil }

    func present(_ request: AnalysisSessionDeletionRequest) {
        guard presentedRequest == nil,
              !deletingSessionIDs.contains(request.id) else { return }
        presentedRequest = request
    }

    func cancel() {
        presentedRequest = nil
    }

    func identityDidChange(to identity: UserSessionIdentity?) {
        guard presentedRequest?.identity != identity else { return }
        cancel()
    }

    func confirm(
        currentIdentity: UserSessionIdentity?,
        onDelete: (AnalysisSessionDeletionRequest) -> Void
    ) {
        guard let request = presentedRequest,
              request.identity == currentIdentity else {
            cancel()
            return
        }
        cancel()
        guard deletingSessionIDs.insert(request.id).inserted else { return }
        onDelete(request)
    }

    func deletionDidFinish(_ sessionID: UUID) {
        deletingSessionIDs.remove(sessionID)
    }
}

@MainActor
final class MainTabAccountDeletionConfirmation: ObservableObject {
    @Published private(set) var presentedIdentity: UserSessionIdentity?

    var isPresented: Bool { presentedIdentity != nil }

    func present(identity: UserSessionIdentity?) {
        presentedIdentity = identity
    }

    func cancel() {
        presentedIdentity = nil
    }

    func identityDidChange(to identity: UserSessionIdentity?) {
        guard presentedIdentity != identity else { return }
        cancel()
    }

    func confirm(
        currentIdentity: UserSessionIdentity?,
        isDeletingAccount: Bool,
        onDelete: (UserSessionIdentity) -> Void
    ) {
        guard let presentedIdentity,
              presentedIdentity == currentIdentity else {
            cancel()
            return
        }
        cancel()
        guard !isDeletingAccount else { return }
        onDelete(presentedIdentity)
    }

    func confirm(
        currentIdentity: UserSessionIdentity?,
        isLoggingOut: Bool,
        onLogout: (UserSessionIdentity) -> Void
    ) {
        confirm(
            currentIdentity: currentIdentity,
            isDeletingAccount: isLoggingOut,
            onDelete: onLogout
        )
    }

    static func shouldShowTabBar(
        selectedTab: MainTabView.Tab,
        homePathIsEmpty: Bool,
        profilePathIsEmpty: Bool,
        isPresented: Bool
    ) -> Bool {
        !isPresented && MainTabView.shouldShowTabBar(
            selectedTab: selectedTab,
            homePathIsEmpty: homePathIsEmpty,
            profilePathIsEmpty: profilePathIsEmpty
        )
    }

}

typealias MainTabLogoutConfirmation = MainTabAccountDeletionConfirmation

struct LogoutConfirmationLayer<Background: View>: View {
    let isPresented: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let background: Background

    init(
        isPresented: Bool,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder background: () -> Background
    ) {
        self.isPresented = isPresented
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.background = background()
    }

    var body: some View {
        DestructiveConfirmationLayer(
            isPresented: isPresented,
            title: ProfileView.Copy.logoutConfirmationTitle,
            message: ProfileView.Copy.logoutConfirmationMessage,
            confirmTitle: ProfileView.Copy.logoutConfirmationAction,
            backdropAccessibilityIdentifier: "mavio.logout.backdrop",
            onConfirm: onConfirm,
            onCancel: onCancel
        ) { background }
    }
}

struct AccountDeletionConfirmationLayer<Background: View>: View {
    let isPresented: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let background: Background

    init(
        isPresented: Bool,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder background: () -> Background
    ) {
        self.isPresented = isPresented
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.background = background()
    }

    var body: some View {
        DestructiveConfirmationLayer(
            isPresented: isPresented,
            title: ProfileView.Copy.deleteConfirmationTitle,
            message: ProfileView.Copy.deleteConfirmationMessage,
            confirmTitle: ProfileView.Copy.deleteConfirmationAction,
            backdropAccessibilityIdentifier: "mavio.account-deletion.backdrop",
            onConfirm: onConfirm,
            onCancel: onCancel
        ) { background }
    }
}

struct SessionDeletionConfirmationLayer<Background: View>: View {
    let isPresented: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let background: Background

    init(
        isPresented: Bool,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder background: () -> Background
    ) {
        self.isPresented = isPresented
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.background = background()
    }

    var body: some View {
        DestructiveConfirmationLayer(
            isPresented: isPresented,
            title: MainTabSessionDeletionConfirmation.Copy.title,
            message: MainTabSessionDeletionConfirmation.Copy.message,
            confirmTitle: MainTabSessionDeletionConfirmation.Copy.confirm,
            backdropAccessibilityIdentifier: "mavio.session-deletion.backdrop",
            onConfirm: onConfirm,
            onCancel: onCancel
        ) { background }
    }
}

private struct DestructiveConfirmationLayer<Background: View>: View {
    let isPresented: Bool
    let title: String
    let message: String
    let confirmTitle: String
    let backdropAccessibilityIdentifier: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let background: Background

    init(
        isPresented: Bool,
        title: String,
        message: String,
        confirmTitle: String,
        backdropAccessibilityIdentifier: String,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder background: () -> Background
    ) {
        self.isPresented = isPresented
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.backdropAccessibilityIdentifier = backdropAccessibilityIdentifier
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.background = background()
    }

    var body: some View {
        ZStack {
            background
                .blur(
                    radius: isPresented ? ClipDeleteConfirmationLayout.backgroundBlurRadius : 0
                )
                .allowsHitTesting(!isPresented)
                .accessibilityHidden(isPresented)

            if isPresented {
                ZStack {
                    Color.black
                        .opacity(ClipDeleteConfirmationLayout.backdropOpacity)
                        .ignoresSafeArea()
                        .accessibilityIdentifier(backdropAccessibilityIdentifier)

                    DestructiveConfirmationView(
                        title: title,
                        message: message,
                        confirmTitle: confirmTitle,
                        onConfirm: onConfirm,
                        onCancel: onCancel
                    )
                    .transition(
                        .opacity.combined(
                            with: .scale(scale: ClipDeleteConfirmationLayout.initialScale)
                        )
                    )
                }
                .transition(.opacity)
            }
        }
    }
}

private struct ProfileRootView: View {
    @ObservedObject var sessionState: AppSessionViewState
    let coordinator: AnalysisSessionCoordinator
    let onRecordingTips: () -> Void
    let onLogout: @MainActor () async -> Void
    let onRequestDeleteAccount: () -> Void

    var body: some View {
        ProfileView(
            sessionState: sessionState,
            coordinator: coordinator,
            onRecordingTips: onRecordingTips,
            onLogout: onLogout,
            onRequestDeleteAccount: onRequestDeleteAccount
        )
    }
}

enum ProfileInviteCopyAction {
    static let successMessage = "Copied successfully"

    @discardableResult
    static func perform(
        inviteCode: String,
        write: (String) -> Void,
        presentSuccess: (String) -> Void
    ) -> Bool {
        guard !inviteCode.isEmpty else { return false }
        write(inviteCode)
        presentSuccess(successMessage)
        return true
    }
}

struct ProfileView: View {
    @ObservedObject private var sessionState: AppSessionViewState
    private let coordinator: AnalysisSessionCoordinator
    private let onRecordingTips: () -> Void
    private let onLogout: @MainActor () async -> Void
    private let onRequestDeleteAccount: () -> Void
    @State private var isLoggingOut = false

    @MainActor
    init(
        sessionState: AppSessionViewState,
        coordinator: AnalysisSessionCoordinator,
        onRecordingTips: @escaping () -> Void = {},
        onLogout: @escaping @MainActor () async -> Void = {},
        onRequestDeleteAccount: @escaping () -> Void = {}
    ) {
        _sessionState = ObservedObject(wrappedValue: sessionState)
        self.coordinator = coordinator
        self.onRecordingTips = onRecordingTips
        self.onLogout = onLogout
        self.onRequestDeleteAccount = onRequestDeleteAccount
    }

    @MainActor
    init(
        onRecordingTips: @escaping () -> Void = {},
        onLogout: @escaping @MainActor () async -> Void = {},
        onRequestDeleteAccount: @escaping () -> Void = {}
    ) {
        let sessionState = AppSessionViewState()
        _sessionState = ObservedObject(wrappedValue: sessionState)
        coordinator = AnalysisSessionCoordinator()
        self.onRecordingTips = onRecordingTips
        self.onLogout = onLogout
        self.onRequestDeleteAccount = onRequestDeleteAccount
    }

    enum Metrics {
        static let horizontalPadding: CGFloat = 24
        static let avatarOuterSize: CGFloat = 48
        static let avatarInnerSize: CGFloat = 40
        static let avatarStrokeWidth: CGFloat = 1
        static let headerTextLeadingPadding: CGFloat = 12
        static let headerTextVerticalSpacing: CGFloat = 6
        static let betaIconSize: CGFloat = 12
        static let betaIconTextSpacing: CGFloat = 4
        static let statsTopPadding: CGFloat = 24
        static let cardCornerRadius: CGFloat = 12
        static let statsCardHeight: CGFloat = 84
        static let cardSpacing: CGFloat = 12
        static let cardFillOpacity: Double = 0.9
        static let cardBorderOpacity: Double = 0.05
        static let statsDividerHeight: CGFloat = 30
        static let creditsTopContentPadding: CGFloat = 12
        static let creditsHorizontalContentPadding: CGFloat = 16
        static let creditsHeaderIconSpacing: CGFloat = 6
        static let creditsInfoIconSize: CGFloat = 14
        static let creditsSparklesIconSize: CGFloat = 16
        static let creditsValueIconSpacing: CGFloat = 4
        static let creditsValueHeight: CGFloat = 27
        static let creditsHitHeight: CGFloat = 44
        static let creditsHitHorizontalExpansion: CGFloat = 10
        static let creditsHitVerticalExpansion: CGFloat =
            (creditsHitHeight - creditsValueHeight) / 2
        static let inviteCardTopPadding: CGFloat = 12
        static let inviteCardHeight: CGFloat = 68
        static let inviteCardCornerRadius: CGFloat = 12
        static let inviteIconSize: CGFloat = 16
        static let inviteIconTextSpacing: CGFloat = 6
        static let inviteTopPadding: CGFloat = 13
        static let inviteCodeTopPadding: CGFloat = 8
        static let inviteButtonWidth: CGFloat = 72
        static let inviteButtonHeight: CGFloat = 32
        static let inviteButtonCornerRadius: CGFloat = 8
        static let inviteButtonTrailingPadding: CGFloat = 16
        static let inviteButtonIconSize: CGFloat = 12
        static let inviteButtonIconTextSpacing: CGFloat = 6
        static let creditsDescriptionTopPadding: CGFloat = 12
        static let creditsDescriptionLineSpacing: CGFloat = 4
        static let creditsBottomPadding: CGFloat = 16
        static let settingsCardHeight: CGFloat = 116
        static let settingsRowHeight: CGFloat = 58
        static let settingsIconContainerSize: CGFloat = 30
        static let settingsIconContainerCornerRadius: CGFloat = 8
        static let settingsIconSize: CGFloat = 18
        static let settingsIconTitleSpacing: CGFloat = 12
        static let disclosureSize: CGFloat = 14
        static let settingsDividerHeight: CGFloat = 1
        static let logoutButtonHeight: CGFloat = 48
        static let logoutButtonCornerRadius: CGFloat = 12
        static let logoutIconSize: CGFloat = 16
        static let logoutIconTextSpacing: CGFloat = 6
        static let deleteAccountTitleLineHeight: CGFloat = 16
        static let deleteAccountHitPadding: CGFloat = 8
        static let deleteAccountTopSpacing: CGFloat = 24
        static let tabBarBottomPadding: CGFloat = 56
    }

    private var account: CurrentUserPresentation {
        sessionState.accountPresentation(sessions: coordinator.sessions)
    }

    enum Copy {
        static let betaMember = "Beta Member"
        static let avatarAccessibility = "Profile avatar"
        static let copyInviteAccessibility = "Copy invite code"
        static let sessionsLabel = "Sessions"
        static let clipsLabel = "Clips made"
        static let reviewLabel = "Review saved"
        static let creditsTitle = "Your Credits"
        static let inviteLabel = "INVITE CODE"
        static let copy = "Copy"
        static let creditsDescription = "Earn 100 credits for every friend who joins with your code."
        static let highlightedCreditsText = "100 credits"
        static let recordingTips = "Recording tips"
        static let about = "About Volosophy"
        static let aboutURL = URL(string: "https://volosophy.ai")!
        static let version = "v0.1"
        static let logout = "Log out"
        static let logoutConfirmationTitle = "Log out?"
        static let logoutConfirmationMessage = "Are you sure you want to log out?"
        static let logoutConfirmationAction = "Log out"
        static let deleteAccount = "Delete Account"
        static let deleteConfirmationTitle = "Delete Account?"
        static let deleteConfirmationMessage =
            "This permanently deletes your account and app-owned account data."
        static let deleteConfirmationAction = "Delete"
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                            .padding(
                                .top,
                                MavioUI.Layout.topPadding(safeAreaTop: geometry.safeAreaInsets.top)
                            )

                        statsCard
                            .padding(.top, Metrics.statsTopPadding)

                        creditsCard
                            .padding(.top, Metrics.cardSpacing)

                        settingsCard
                            .padding(.top, Metrics.cardSpacing)

                        logoutButton
                            .padding(.top, Metrics.cardSpacing)

                        deleteAccountButton
                            .padding(.top, Metrics.deleteAccountTopSpacing - Metrics.deleteAccountHitPadding)
                            .padding(
                                .bottom,
                                MainTabView.Metrics.tabBarTotalHeight(safeAreaBottom: geometry.safeAreaInsets.bottom)
                            )
                    }
                    .padding(.horizontal, Metrics.horizontalPadding)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(MavioUI.Colors.background.ignoresSafeArea())
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mavio.profile.main.screen")
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(spacing: Metrics.headerTextLeadingPadding) {
            ZStack {
                Circle()
                    .stroke(
                        MavioUI.Colors.primary.opacity(0.2),
                        lineWidth: Metrics.avatarStrokeWidth
                    )
                    .frame(width: Metrics.avatarOuterSize, height: Metrics.avatarOuterSize)

                avatar
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.avatarAccessibility)

            VStack(alignment: .leading, spacing: Metrics.headerTextVerticalSpacing) {
                Text(account.username)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.title, weight: .medium))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
                    .accessibilityIdentifier("mavio.profile.main.username")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: 24)

                HStack(spacing: Metrics.betaIconTextSpacing) {
                    Image(MavioUI.Assets.iconBetaMember)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.betaIconSize, height: Metrics.betaIconSize)

                    Text(Copy.betaMember)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                        .foregroundStyle(Color(red: 216 / 255, green: 255 / 255, blue: 61 / 255))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(height: 12)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statsCard: some View {
        HStack(spacing: 0) {
            statColumn(value: String(account.sessions), label: Copy.sessionsLabel)

            statsDivider

            statColumn(value: String(account.clips), label: Copy.clipsLabel)

            statsDivider

            statColumn(value: account.reviewSavedText, label: Copy.reviewLabel)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.statsCardHeight)
        .background(ProfileCardBackground(cornerRadius: Metrics.cardCornerRadius))
    }

    private func statColumn(value: String, label: String) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(MavioUI.Typography.sansation(20, weight: .bold))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 22)

            Text(label)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                .foregroundStyle(MavioUI.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 13)
        }
        .frame(maxWidth: .infinity)
    }

    private var statsDivider: some View {
        Rectangle()
            .fill(Color(red: 0.13, green: 0.13, blue: 0.14))
            .frame(width: 1, height: Metrics.statsDividerHeight)
    }

    private var creditsCard: some View {
        VStack(spacing: 0) {
            creditsHeader

            inviteCodeCard
                .padding(.top, Metrics.inviteCardTopPadding)

            creditsDescription
                .padding(.top, Metrics.creditsDescriptionTopPadding)
        }
        .padding(.top, Metrics.creditsTopContentPadding)
        .padding(.horizontal, Metrics.creditsHorizontalContentPadding)
        .padding(.bottom, Metrics.creditsBottomPadding)
        .frame(maxWidth: .infinity)
        .background(ProfileCardBackground(cornerRadius: Metrics.cardCornerRadius))
    }

    private var creditsHeader: some View {
        HStack(spacing: 0) {
            Text(Copy.creditsTitle)
                .font(MavioUI.Typography.inter(
                    MavioUI.Typography.Size.subheadline,
                    weight: .medium
                ))
                .foregroundStyle(MavioUI.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 15)

            Image(MavioUI.Assets.iconInfoMuted)
                .resizable()
                .scaledToFit()
                .frame(
                    width: Metrics.creditsInfoIconSize,
                    height: Metrics.creditsInfoIconSize
                )
                .padding(
                    .leading,
                    Metrics.creditsHeaderIconSpacing
                )

            Spacer(minLength: 0)

            NavigationLink(value: ProfileRoute.credits) {
                HStack(spacing: 0) {
                    Image(MavioUI.Assets.iconCreditsSparkles)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.creditsSparklesIconSize,
                            height: Metrics.creditsSparklesIconSize
                        )

                    Text(account.balanceText)
                        .font(MavioUI.Typography.sansation(
                            24,
                            weight: .bold
                        ))
                        .foregroundStyle(MavioUI.Colors.primary)
                        .lineLimit(1)
                        .frame(height: Metrics.creditsValueHeight)
                        .padding(
                            .leading,
                            Metrics.creditsValueIconSpacing
                        )

                    Image(MavioUI.Assets.iconRowDisclosure)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.disclosureSize,
                            height: Metrics.disclosureSize
                        )
                        .padding(
                            .leading,
                            Metrics.creditsValueIconSpacing
                        )
                }
                .padding(
                    .horizontal,
                    Metrics.creditsHitHorizontalExpansion
                )
                .frame(height: Metrics.creditsHitHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .horizontal,
                -Metrics.creditsHitHorizontalExpansion
            )
            .padding(
                .vertical,
                -Metrics.creditsHitVerticalExpansion
            )
        }
        .frame(maxWidth: .infinity)
    }

    private var inviteCodeCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Metrics.inviteIconTextSpacing) {
                    Image(MavioUI.Assets.iconInviteCodeGiftMuted)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.inviteIconSize, height: Metrics.inviteIconSize)

                    Text(Copy.inviteLabel)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption, weight: .medium))
                        .foregroundStyle(MavioUI.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(height: 14)
                }

                Text(account.inviteCode)
                    .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.headline, weight: .bold))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(height: 20)
                    .padding(.top, Metrics.inviteCodeTopPadding)
            }
            .padding(.leading, Metrics.creditsHorizontalContentPadding)

            Spacer(minLength: 0)

            if let inviteCode = account.inviteCopyValue {
                Button {
                    ProfileInviteCopyAction.perform(
                        inviteCode: inviteCode,
                        write: { UIPasteboard.general.string = $0 },
                        presentSuccess: {
                            sessionState.presentToast(text: $0, style: .success)
                        }
                    )
                } label: {
                    HStack(spacing: Metrics.inviteButtonIconTextSpacing) {
                        Image(MavioUI.Assets.iconCopy)
                            .resizable()
                            .scaledToFit()
                            .frame(width: Metrics.inviteButtonIconSize, height: Metrics.inviteButtonIconSize)

                        Text(Copy.copy)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption, weight: .semibold))
                            .foregroundStyle(MavioUI.Colors.buttonText)
                            .lineLimit(1)
                            .frame(height: 15)
                    }
                    .frame(width: Metrics.inviteButtonWidth, height: Metrics.inviteButtonHeight)
                    .background {
                        RoundedRectangle(cornerRadius: Metrics.inviteButtonCornerRadius)
                            .fill(MavioUI.Colors.primary)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: Metrics.inviteButtonCornerRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.copyInviteAccessibility)
                .padding(.trailing, Metrics.inviteButtonTrailingPadding)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.inviteCardHeight)
        .background {
            RoundedRectangle(cornerRadius: Metrics.inviteCardCornerRadius)
                .fill(Color(red: 0.05, green: 0.05, blue: 0.06))
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let initial = account.avatarInitial {
            ZStack {
                Circle()
                    .fill(Color(
                        red: 216 / 255,
                        green: 255 / 255,
                        blue: 61 / 255
                    ))

                Text(initial)
                    .font(MavioUI.Typography.inter(24, weight: .semibold))
                    .foregroundStyle(MavioUI.Colors.buttonText)
                    .lineLimit(1)
            }
            .frame(width: Metrics.avatarInnerSize, height: Metrics.avatarInnerSize)
            .clipShape(Circle())
        } else {
            Image(account.avatarAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: Metrics.avatarInnerSize, height: Metrics.avatarInnerSize)
                .clipShape(Circle())
        }
    }

    private var creditsDescription: some View {
        Text(creditsDescriptionText)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
            .foregroundStyle(MavioUI.Colors.textSecondary)
            .lineSpacing(Metrics.creditsDescriptionLineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var creditsDescriptionText: AttributedString {
        var text = AttributedString(Copy.creditsDescription)
        if let range = text.range(of: Copy.highlightedCreditsText) {
            text[range].foregroundColor = MavioUI.Colors.textPrimary
        }
        return text
    }

    private var settingsCard: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Button(action: onRecordingTips) {
                    ProfileSettingsRow(
                        iconName: MavioUI.Assets.iconRecordingTips,
                        title: Copy.recordingTips
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Link(destination: Copy.aboutURL) {
                    ProfileSettingsRow(
                        iconName: MavioUI.Assets.iconAboutInfo,
                        title: Copy.about,
                        trailingText: Copy.version
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mavio.profile.main.about")
            }

            Rectangle()
                .fill(Color(red: 0.13, green: 0.13, blue: 0.14))
                .frame(height: Metrics.settingsDividerHeight)
                .padding(.leading, Metrics.creditsHorizontalContentPadding + Metrics.settingsIconContainerSize + Metrics.settingsIconTitleSpacing)
                .padding(.trailing, Metrics.creditsHorizontalContentPadding)
                .offset(y: Metrics.settingsRowHeight)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.settingsCardHeight)
        .background(ProfileCardBackground(cornerRadius: Metrics.cardCornerRadius))
    }

    private var logoutButton: some View {
        Button {
            guard !isLoggingOut, !sessionState.isLoggingOut else { return }
            isLoggingOut = true
            Task { @MainActor in
                await onLogout()
                isLoggingOut = false
            }
        } label: {
            HStack(spacing: Metrics.logoutIconTextSpacing) {
                Image(MavioUI.Assets.iconLogout)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.logoutIconSize, height: Metrics.logoutIconSize)

                Text(Copy.logout)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                    .foregroundStyle(Color(red: 0.29, green: 0.29, blue: 0.34))
                    .lineLimit(1)
                    .frame(height: 16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Metrics.logoutButtonHeight)
            .background {
                RoundedRectangle(cornerRadius: Metrics.logoutButtonCornerRadius)
                    .fill(Color(red: 0.07, green: 0.07, blue: 0.08).opacity(0.5))
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.logoutButtonCornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mavio.profile.main.logout")
        .disabled(isLoggingOut || sessionState.isLoggingOut)
    }

    private var deleteAccountButton: some View {
        let canRequestAccountDeletion = Self.canRequestAccountDeletion(
            identity: sessionState.currentIdentity,
            isDeletingAccount: sessionState.isDeletingAccount,
            isLoggingOut: sessionState.isLoggingOut,
            isLocallyLoggingOut: isLoggingOut
        )

        return Button(role: .destructive) {
            guard canRequestAccountDeletion else { return }
            onRequestDeleteAccount()
        } label: {
            Text(Copy.deleteAccount)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(Color(red: 74 / 255, green: 74 / 255, blue: 87 / 255).opacity(0.6))
                .frame(height: Metrics.deleteAccountTitleLineHeight)
                .padding(Metrics.deleteAccountHitPadding)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(canRequestAccountDeletion ? 1 : 0.5)
        .disabled(!canRequestAccountDeletion)
    }

    static func canRequestAccountDeletion(
        identity: UserSessionIdentity?,
        isDeletingAccount: Bool,
        isLoggingOut: Bool,
        isLocallyLoggingOut: Bool
    ) -> Bool {
        identity != nil && !isDeletingAccount && !isLoggingOut && !isLocallyLoggingOut
    }
}

private struct ProfileCardBackground: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(ProfileView.Metrics.cardFillOpacity))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(ProfileView.Metrics.cardBorderOpacity),
                                Color.white.opacity(0)
                            ],
                            startPoint: .top,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
    }
}

private struct ProfileSettingsRow: View {
    let iconName: String
    let title: String
    var trailingText: String?

    var body: some View {
        HStack(spacing: ProfileView.Metrics.settingsIconTitleSpacing) {
            ZStack {
                RoundedRectangle(cornerRadius: ProfileView.Metrics.settingsIconContainerCornerRadius)
                    .fill(Color(red: 0.09, green: 0.09, blue: 0.12))
                    .frame(
                        width: ProfileView.Metrics.settingsIconContainerSize,
                        height: ProfileView.Metrics.settingsIconContainerSize
                    )

                Image(iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: ProfileView.Metrics.settingsIconSize, height: ProfileView.Metrics.settingsIconSize)
            }

            Text(title)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 17)

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                if let trailingText {
                    Text(trailingText)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
                        .foregroundStyle(MavioUI.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(height: 16)
                }

                Image(MavioUI.Assets.iconRowDisclosure)
                    .resizable()
                    .scaledToFit()
                    .frame(width: ProfileView.Metrics.disclosureSize, height: ProfileView.Metrics.disclosureSize)
            }
        }
        .padding(.horizontal, ProfileView.Metrics.creditsHorizontalContentPadding)
        .frame(height: ProfileView.Metrics.settingsRowHeight)
    }
}
