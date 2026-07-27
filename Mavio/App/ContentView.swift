import SwiftUI
import UIKit

enum ExternalLinkAction {
    static let unavailableMessage = "Unable to open link"

    @MainActor
    @discardableResult
    static func perform(
        url: URL,
        open: (URL) async -> Bool,
        presentWarning: (String) -> Void
    ) async -> Bool {
        let opened = await open(url)
        if !opened {
            presentWarning(unavailableMessage)
        }
        return opened
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase

    enum Branch: Equatable {
        case loading
        case loginRequired
        case networkWiring
    }

    struct BranchContent: Equatable {
        let accessibilityIdentifier: String
        let title: String?
        let subtitle: String?
    }

    @StateObject private var sessionState: AppSessionViewState
    @StateObject private var authenticationModel: AuthenticationFlowModel
    @StateObject private var appleAuthorizationAdapter: AppleAuthorizationAdapter
    @State private var creditsNoticePresentationRequestGeneration: UInt64 = 0
    @State private var keyboardFrame = CGRect.null
    @StateObject private var logoutConfirmation: MainTabLogoutConfirmation
    @StateObject private var accountDeletionConfirmation: MainTabAccountDeletionConfirmation
    @StateObject private var sessionDeletionConfirmation: MainTabSessionDeletionConfirmation
    private let userCore: UserCore
    private let analysisSessionStore: AnalysisSessionStore
    private let onRenderedBranchChange: ((Branch) -> Void)?

    init(onRenderedBranchChange: ((Branch) -> Void)? = nil) {
        let userCore = UserCore.shared
        let analysisSessionStore = AnalysisSessionStore()
        let sessionState = AppSessionViewState()
        let appleAuthorizationAdapter = AppleAuthorizationAdapter()
        _sessionState = StateObject(wrappedValue: sessionState)
        _appleAuthorizationAdapter = StateObject(wrappedValue: appleAuthorizationAdapter)
        _authenticationModel = StateObject(
            wrappedValue: Self.makeAuthenticationModel(
                sessionState: sessionState,
                appleAuthorizationAdapter: appleAuthorizationAdapter
            )
        )
        _logoutConfirmation = StateObject(
            wrappedValue: MainTabLogoutConfirmation()
        )
        _accountDeletionConfirmation = StateObject(
            wrappedValue: MainTabAccountDeletionConfirmation()
        )
        _sessionDeletionConfirmation = StateObject(
            wrappedValue: MainTabSessionDeletionConfirmation()
        )
        self.userCore = userCore
        self.analysisSessionStore = analysisSessionStore
        self.onRenderedBranchChange = onRenderedBranchChange
    }

    init(
        sessionState: AppSessionViewState,
        userCore: UserCore = .shared,
        analysisSessionStore: AnalysisSessionStore = AnalysisSessionStore(),
        authenticationNetwork: AuthenticationNetworkAdapter = .live,
        onRenderedBranchChange: ((Branch) -> Void)? = nil
    ) {
        let appleAuthorizationAdapter = AppleAuthorizationAdapter()
        _sessionState = StateObject(wrappedValue: sessionState)
        _appleAuthorizationAdapter = StateObject(wrappedValue: appleAuthorizationAdapter)
        _authenticationModel = StateObject(
            wrappedValue: Self.makeAuthenticationModel(
                sessionState: sessionState,
                appleAuthorizationAdapter: appleAuthorizationAdapter,
                network: authenticationNetwork
            )
        )
        _logoutConfirmation = StateObject(
            wrappedValue: MainTabLogoutConfirmation()
        )
        _accountDeletionConfirmation = StateObject(
            wrappedValue: MainTabAccountDeletionConfirmation()
        )
        _sessionDeletionConfirmation = StateObject(
            wrappedValue: MainTabSessionDeletionConfirmation()
        )
        self.userCore = userCore
        self.analysisSessionStore = analysisSessionStore
        self.onRenderedBranchChange = onRenderedBranchChange
    }

    var body: some View {
        let branch = Self.branch(for: sessionState.displayState)
        let content = Self.content(for: branch)

        ZStack {
            Group {
                switch branch {
                case .loading:
                    ProgressView()
                case .loginRequired:
                    authenticationView
                case .networkWiring:
                    MainTabView(
                        sessionState: sessionState,
                        userCore: userCore,
                        analysisSessionStore: analysisSessionStore,
                        logoutConfirmation: logoutConfirmation,
                        accountDeletionConfirmation: accountDeletionConfirmation,
                        sessionDeletionConfirmation: sessionDeletionConfirmation,
                        creditsNoticePresentationRequestGeneration:
                            creditsNoticePresentationRequestGeneration
                    )
                }
            }

            if let toast = sessionState.toast,
               Self.shouldShowExternalOverlays(
                   isLogoutPresented: logoutConfirmation.isPresented,
                   isAccountDeletionPresented: accountDeletionConfirmation.isPresented,
                   isSessionDeletionPresented: sessionDeletionConfirmation.isPresented
               ) {
                MavioToastOverlay(text: toast.text, style: toast.style)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: MavioToastMotion.fadeDuration), value: sessionState.toast)
        .environment(\.mavioKeyboardFrame, keyboardFrame)
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillChangeFrameNotification
            )
        ) { notification in
            keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
                as? CGRect ?? .null
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillHideNotification
            )
        ) { _ in
            keyboardFrame = .null
        }
        .environment(\.openURL, OpenURLAction { url in
            Task { @MainActor in
                await ExternalLinkAction.perform(
                    url: url,
                    open: { await UIApplication.shared.open($0) },
                    presentWarning: {
                        sessionState.presentToast(text: $0, style: .warning)
                    }
                )
            }
            return .handled
        })
        .overlay {
            if Self.shouldShowExternalOverlays(
                isLogoutPresented: logoutConfirmation.isPresented,
                isAccountDeletionPresented: accountDeletionConfirmation.isPresented,
                isSessionDeletionPresented: sessionDeletionConfirmation.isPresented
            ) {
                CreditsNoticeBannerHost(
                    coordinator: sessionState.creditsNoticeCoordinator,
                    onTap: { creditsNoticePresentationRequestGeneration &+= 1 }
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(content.accessibilityIdentifier)
        .onAppear {
            onRenderedBranchChange?(branch)
            sessionState.creditsNoticeCoordinator.setSceneActivity(
                Self.noticeSceneActivity(scenePhase, branch: branch)
            )
            updateAccountDeletionNoticeBlocker()
            updateSessionDeletionNoticeBlocker()
        }
        .onChange(of: scenePhase) { _, phase in
            sessionState.creditsNoticeCoordinator.setSceneActivity(
                Self.noticeSceneActivity(phase, branch: branch)
            )
        }
        .onChange(of: branch) { _, newBranch in
            if newBranch != .networkWiring {
                logoutConfirmation.cancel()
                accountDeletionConfirmation.cancel()
                sessionDeletionConfirmation.cancel()
            }
            onRenderedBranchChange?(newBranch)
            sessionState.creditsNoticeCoordinator.setSceneActivity(
                Self.noticeSceneActivity(scenePhase, branch: newBranch)
            )
            updateAccountDeletionNoticeBlocker()
            updateSessionDeletionNoticeBlocker()
        }
        .onChange(of: accountDeletionConfirmation.isPresented) { _, _ in
            updateAccountDeletionNoticeBlocker()
        }
        .onChange(of: logoutConfirmation.isPresented) { _, _ in
            updateAccountDeletionNoticeBlocker()
        }
        .onChange(of: sessionDeletionConfirmation.isPresented) { _, _ in
            updateSessionDeletionNoticeBlocker()
        }
        .onChange(of: sessionState.currentIdentity) { _, identity in
            logoutConfirmation.identityDidChange(to: identity)
            accountDeletionConfirmation.identityDidChange(to: identity)
            sessionDeletionConfirmation.identityDidChange(to: identity)
        }
        .onDisappear {
            logoutConfirmation.cancel()
            accountDeletionConfirmation.cancel()
            sessionDeletionConfirmation.cancel()
            sessionState.creditsNoticeCoordinator.setBlocker(
                .accountDeletionConfirmation,
                isBlocked: false
            )
            sessionState.creditsNoticeCoordinator.setBlocker(
                .sessionDeletionConfirmation,
                isBlocked: false
            )
        }
        .onChange(of: sessionState.displayState) { oldState, newState in
            if oldState != .loading, newState == .loginRequired {
                authenticationModel.reset()
            }
        }
        .onChange(of: sessionState.authenticationResetGeneration) { _, _ in
            authenticationModel.reset()
        }
    }

    private var authenticationView: some View {
        NavigationStack(path: $authenticationModel.path) {
            LoginRegistrationView(
                onGetStarted: sessionState.authenticationFlowCompleted,
                onSignUp: authenticationModel.showSignUp,
                onLogin: authenticationModel.showLogin,
                onApple: authenticationModel.submitApple,
                appleIsSubmitting: authenticationModel.appleIsSubmitting
            )
                .background {
                    ApplePresentationAnchorReader { anchor in
                        appleAuthorizationAdapter.bindPresentationAnchor(anchor)
                    }
                }
                .onDisappear(perform: authenticationModel.initialChoicePageDisappeared)
                .toolbar(.hidden, for: .navigationBar)
                .interactiveSwipeBack()
                .navigationDestination(for: AuthenticationFlowModel.Route.self) { route in
                    switch route {
                    case .login:
                        LoginView(flowModel: authenticationModel)
                    case .signUp:
                        SignUpView(
                            flowModel: authenticationModel,
                            onGetStarted: sessionState.authenticationFlowCompleted
                        )
                    case .forgotPassword:
                        ForgotPasswordView(flowModel: authenticationModel)
                    }
                }
        }
    }

    private static func makeAuthenticationModel(
        sessionState: AppSessionViewState,
        appleAuthorizationAdapter: AppleAuthorizationAdapter,
        network: AuthenticationNetworkAdapter = .live
    ) -> AuthenticationFlowModel {
        AuthenticationFlowModel(
            network: network,
            appleAuthorizer: {
                try await appleAuthorizationAdapter.authorize()
            },
            onToast: { text, style in
                sessionState.presentToast(text: text, style: style)
            },
            onRegistrationCommitted: {
                await sessionState.registrationFlowCommitted()
            },
            onReferralRedeemed: { user in
                await sessionState.publishRegistrationReferralRedemption(user)
            },
            onAuthenticated: {
                sessionState.authenticationFlowCompleted()
            }
        )
    }

    static func branch(for displayState: AppSessionViewState.DisplayState) -> Branch {
        switch displayState {
        case .loading:
            return .loading
        case .loginRequired:
            return .loginRequired
        case .networkWiring:
            return .networkWiring
        }
    }

    static func content(for branch: Branch) -> BranchContent {
        switch branch {
        case .loading:
            return BranchContent(
                accessibilityIdentifier: "session-state-loading",
                title: nil,
                subtitle: nil
            )
        case .loginRequired:
            return BranchContent(
                accessibilityIdentifier: "session-state-login-required",
                title: "Mavio",
                subtitle: "Login required"
            )
        case .networkWiring:
            return BranchContent(
                accessibilityIdentifier: "session-state-network-wiring",
                title: "Mavio",
                subtitle: "MavioNetwork wiring host"
            )
        }
    }

    static func noticeSceneActivity(_ scenePhase: ScenePhase, branch: Branch)
        -> CreditsNoticeCoordinator.SceneActivity {
        guard branch == .networkWiring else { return .inactive }
        switch scenePhase {
        case .active: return .active
        case .inactive: return .inactive
        case .background: return .background
        @unknown default: return .inactive
        }
    }

    static func shouldShowExternalOverlays(
        isLogoutPresented: Bool = false,
        isAccountDeletionPresented: Bool,
        isSessionDeletionPresented: Bool = false
    ) -> Bool {
        !isLogoutPresented && !isAccountDeletionPresented && !isSessionDeletionPresented
    }

    private func updateAccountDeletionNoticeBlocker() {
        sessionState.creditsNoticeCoordinator.setBlocker(
            .accountDeletionConfirmation,
            isBlocked: logoutConfirmation.isPresented || accountDeletionConfirmation.isPresented
        )
    }

    private func updateSessionDeletionNoticeBlocker() {
        sessionState.creditsNoticeCoordinator.setBlocker(
            .sessionDeletionConfirmation,
            isBlocked: sessionDeletionConfirmation.isPresented
        )
    }
}

private struct CreditsNoticeBannerHost: View {
    @ObservedObject var coordinator: CreditsNoticeCoordinator
    let onTap: @MainActor () -> Void

    var body: some View {
        GeometryReader { geometry in
            let safeAreaTop = geometry.safeAreaInsets.top
            CreditsNoticeBannerOverlay(
                coordinator: coordinator,
                safeAreaTop: safeAreaTop,
                onTap: onTap
            )
        }
    }
}

private struct CreditsNoticeBannerOverlay: View {
    @ObservedObject var coordinator: CreditsNoticeCoordinator
    let safeAreaTop: CGFloat
    let onTap: @MainActor () -> Void

    var body: some View {
        GeometryReader { _ in
            if let notice = coordinator.banner {
                CreditsNoticeBanner(
                    notice: notice,
                    safeAreaTop: safeAreaTop,
                    onFullyVisible: {
                        coordinator.bannerDidBecomeFullyVisible(id: notice.id)
                    },
                    onTap: onTap,
                    onDismiss: {
                        coordinator.dismissBanner(id: notice.id)
                    }
                )
                .id(notice.id)
                .zIndex(20)
            }
        }
        .allowsHitTesting(coordinator.banner != nil)
        .ignoresSafeArea()
    }
}
