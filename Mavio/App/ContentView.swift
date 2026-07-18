import SwiftUI

struct ContentView: View {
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

    private enum AppPhase {
        case auth
        case main
    }

    @StateObject private var sessionState: AppSessionViewState
    @State private var appPhase: AppPhase
    private let onRenderedBranchChange: ((Branch) -> Void)?

    init(onRenderedBranchChange: ((Branch) -> Void)? = nil) {
        _sessionState = StateObject(wrappedValue: AppSessionViewState())
        _appPhase = State(initialValue: Self.initialAppPhase())
        self.onRenderedBranchChange = onRenderedBranchChange
    }

    init(sessionState: AppSessionViewState, onRenderedBranchChange: ((Branch) -> Void)? = nil) {
        _sessionState = StateObject(wrappedValue: sessionState)
        _appPhase = State(initialValue: Self.initialAppPhase())
        self.onRenderedBranchChange = onRenderedBranchChange
    }

    var body: some View {
        let branch = Self.branch(for: sessionState.displayState)
        let content = Self.content(for: branch)

        Group {
            switch branch {
            case .loading:
                ProgressView()
            case .loginRequired:
                authenticationView
            case .networkWiring:
                switch appPhase {
                case .auth:
                    authenticationView
                case .main:
                    MainTabView(onLogout: showAuthentication)
                }
            }
        }
        .accessibilityIdentifier(content.accessibilityIdentifier)
        .onAppear {
            onRenderedBranchChange?(branch)
        }
        .onChange(of: branch) { _, newBranch in
            if newBranch == .loginRequired {
                showAuthentication()
            }
            onRenderedBranchChange?(newBranch)
        }
    }

    private var authenticationView: some View {
        NavigationStack {
            LoginRegistrationView(onGetStarted: showMainApp)
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func showMainApp() {
        appPhase = .main
    }

    private func showAuthentication() {
        appPhase = .auth
    }

    private static func initialAppPhase() -> AppPhase {
        #if DEBUG
        ProcessInfo.processInfo.environment["MAVIO_DEBUG_SHOW_MAIN"] == "1" ? .main : .auth
        #else
        .auth
        #endif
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
}
