import SwiftUI
import UIKit

final class MavioAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        RecordingSupportedOrientationLock.mask ?? .allButUpsideDown
    }
}

@main
struct MavioApp: App {
    @UIApplicationDelegateAdaptor(MavioAppDelegate.self) private var appDelegate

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
