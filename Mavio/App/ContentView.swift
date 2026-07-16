import SwiftUI

struct ContentView: View {
    private enum AppPhase {
        case auth
        case main
    }

    @State private var appPhase: AppPhase

    init() {
        #if DEBUG
        let startsInMain = ProcessInfo.processInfo.environment["MAVIO_DEBUG_SHOW_MAIN"] == "1"
        _appPhase = State(initialValue: startsInMain ? .main : .auth)
        #else
        _appPhase = State(initialValue: .auth)
        #endif
    }

    var body: some View {
        switch appPhase {
        case .auth:
            NavigationStack {
                LoginRegistrationView(onGetStarted: showMainApp)
                    .toolbar(.hidden, for: .navigationBar)
            }

        case .main:
            MainTabView(onLogout: showAuthentication)
        }
    }

    private func showMainApp() {
        appPhase = .main
    }

    private func showAuthentication() {
        appPhase = .auth
    }
}
