import SwiftUI

struct ContentView: View {
    private enum AppPhase {
        case auth
        case main
    }

    @State private var appPhase: AppPhase = .auth

    var body: some View {
        switch appPhase {
        case .auth:
            NavigationStack {
                LoginRegistrationView(onGetStarted: showMainApp)
                    .toolbar(.hidden, for: .navigationBar)
            }

        case .main:
            MainTabView()
        }
    }

    private func showMainApp() {
        appPhase = .main
    }
}
