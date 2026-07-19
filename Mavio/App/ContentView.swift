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

    @StateObject private var sessionState: AppSessionViewState
    private let onRenderedBranchChange: ((Branch) -> Void)?

    init(onRenderedBranchChange: ((Branch) -> Void)? = nil) {
        _sessionState = StateObject(wrappedValue: AppSessionViewState())
        self.onRenderedBranchChange = onRenderedBranchChange
    }

    init(sessionState: AppSessionViewState, onRenderedBranchChange: ((Branch) -> Void)? = nil) {
        _sessionState = StateObject(wrappedValue: sessionState)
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
                    MainTabView(onLogout: sessionState.authenticationFlowExited)
                }
            }

            if let toast = sessionState.toast {
                MavioToastOverlay(text: toast.text, style: toast.style)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: MavioToastMotion.fadeDuration), value: sessionState.toast)
        .accessibilityIdentifier(content.accessibilityIdentifier)
        .onAppear {
            onRenderedBranchChange?(branch)
        }
        .onChange(of: branch) { _, newBranch in
            onRenderedBranchChange?(newBranch)
        }
    }

    private var authenticationView: some View {
        NavigationStack {
            LoginRegistrationView(onGetStarted: sessionState.authenticationFlowCompleted)
                .toolbar(.hidden, for: .navigationBar)
        }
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
