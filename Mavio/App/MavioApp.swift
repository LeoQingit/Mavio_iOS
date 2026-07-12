import SwiftUI

@main
struct MavioApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    #if DEBUG
                    if let user = DebugUserBootstrap.user() {
                        await UserCore.shared.update(user: user)
                    }
                    #endif
                }
        }
    }
}
