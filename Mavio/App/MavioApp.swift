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

struct LaunchRootView<Content: View>: View {
    @ObservedObject var launchGate: LaunchPresentationGate
    private let content: Content

    init(
        launchGate: LaunchPresentationGate,
        @ViewBuilder content: () -> Content
    ) {
        self.launchGate = launchGate
        self.content = content()
    }

    var body: some View {
        ZStack {
            content

            if launchGate.isPresented {
                LaunchScreenView()
            }
        }
        .task {
            await launchGate.dismissAfterFirstFrame()
        }
    }
}

@main
struct MavioApp: App {
    @UIApplicationDelegateAdaptor(MavioAppDelegate.self) private var appDelegate
    @StateObject private var launchGate = LaunchPresentationGate()

    #if DEBUG
    private let automationLaunch = AutomationLaunchConfiguration.prepare(
        arguments: ProcessInfo.processInfo.arguments
    )
    private let recordingGuideFixture = RecordingGuideDebugFixtureConfiguration(
        arguments: ProcessInfo.processInfo.arguments
    )
    private let uiValidationFixture = UIValidationDebugFixtureConfiguration(
        arguments: ProcessInfo.processInfo.arguments
    )
    private let interactiveSwipeBackFixture = InteractiveSwipeBackDebugFixtureConfiguration(
        arguments: ProcessInfo.processInfo.arguments
    )
    private let automationRegistrationAccountState = AutomationRegistrationAccountState()
    #endif

    var body: some Scene {
        WindowGroup {
            LaunchRootView(launchGate: launchGate) {
                #if DEBUG
                if case .failed = automationLaunch {
                    AutomationLaunchFailureView()
                } else if automationLaunch == .localAuthentication {
                    AutomationAuthenticationFixtureView()
                } else if automationLaunch == .localRegistration {
                    AutomationAuthenticationFixtureView(
                        registrationAccountState: automationRegistrationAccountState
                    )
                } else if let interactiveSwipeBackFixture {
                    InteractiveSwipeBackDebugFixtureView(
                        configuration: interactiveSwipeBackFixture
                    )
                } else if let uiValidationFixture {
                    UIValidationDebugFixtureView(configuration: uiValidationFixture)
                } else if let recordingGuideFixture {
                    RecordingGuideDebugFixtureView(configuration: recordingGuideFixture)
                } else {
                    ContentView()
                }
                #else
                ContentView()
                #endif
            }
            .task {
                await AccountCleanupJournal.shared.retryPending { target in
                    try await AnalysisSessionStore.accountCleanupAdapter.deleteAccountData(
                        target: target
                    )
                }
            }
        }
    }
}
