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

    #if DEBUG
    private let recordingGuideFixture = RecordingGuideDebugFixtureConfiguration(
        arguments: ProcessInfo.processInfo.arguments
    )
    #endif

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let recordingGuideFixture {
                RecordingGuideDebugFixtureView(configuration: recordingGuideFixture)
            } else {
                ContentView()
                    .task {
                        if let user = DebugUserBootstrap.user() {
                            await UserCore.shared.update(user: user)
                        }
                    }
            }
            #else
            ContentView()
            #endif
        }
    }
}
