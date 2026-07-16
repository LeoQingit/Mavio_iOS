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
    @StateObject private var launchGate = LaunchPresentationGate()

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()

                if launchGate.isPresented {
                    LaunchScreenView()
                }
            }
            .task {
                await launchGate.dismissAfterFirstFrame()
            }
        }
    }
}
