#if DEBUG
import Foundation
import SwiftUI

enum AutomationLaunchConfiguration: Equatable {
    private struct Parsed {
        let result: AutomationLaunchConfiguration
        let shouldReset: Bool
    }

    enum Failure: Equatable {
        case invalidArguments
        case resetFailed
    }

    case inactive
    case loggedOut
    case localAuthentication
    case localRegistration
    case failed(Failure)

    static func prepare(arguments: [String]) -> Self {
        let parsed = parse(arguments: arguments)
        let selection = parsed.result
        guard parsed.shouldReset else { return selection }
        switch selection {
        case .loggedOut:
            return reset(
                selection,
                credentialStore: KeychainAccountCredentialStore(),
                restoreSuppression: RedundantAccountCredentialRestoreSuppression(
                    primary: FileAccountCredentialRestoreSuppression(),
                    fallback: KeychainAccountCredentialRestoreSuppression()
                )
            )
        case .localAuthentication, .localRegistration:
            return reset(
                selection,
                credentialStore: AutomationAuthenticationFixture.credentialStore(),
                restoreSuppression: AutomationAuthenticationFixture.restoreSuppression(),
                additionalReset: {
                    try AutomationAuthenticationFixture.resetAnalysisSessions()
                }
            )
        case .inactive, .failed:
            return selection
        }
    }

    static func prepare(
        arguments: [String],
        credentialStore: any AccountCredentialStore,
        restoreSuppression: any AccountCredentialRestoreSuppressing,
        additionalReset: () throws -> Void = {}
    ) -> Self {
        let parsed = parse(arguments: arguments)
        let selection = parsed.result
        guard parsed.shouldReset else { return selection }
        switch selection {
        case .loggedOut, .localAuthentication, .localRegistration:
            return reset(
                selection,
                credentialStore: credentialStore,
                restoreSuppression: restoreSuppression,
                additionalReset: additionalReset
            )
        case .inactive, .failed:
            return selection
        }
    }

    private static func parse(arguments: [String]) -> Parsed {
        let automationArguments = arguments.filter { $0.hasPrefix("--automation-") }
        guard !automationArguments.isEmpty else {
            return Parsed(result: .inactive, shouldReset: false)
        }
        let mode = "--automation-mode"
        let scenario = "--automation-scenario"
        let reset = "--automation-reset-data"
        let debugFixtures = Set([
            "--recording-guide-fixture",
            "--ui-validation-fixture",
            "--interactive-swipe-back-fixture"
        ])
        guard Set(automationArguments).isSubset(of: Set([mode, scenario, reset])),
              debugFixtures.isDisjoint(with: arguments),
              arguments.filter({ $0 == mode }).count == 1,
              arguments.filter({ $0 == scenario }).count == 1,
              arguments.filter({ $0 == reset }).count <= 1,
              let scenarioIndex = arguments.firstIndex(of: scenario),
              arguments.indices.contains(scenarioIndex + 1) else {
            return Parsed(result: .failed(.invalidArguments), shouldReset: false)
        }
        let requestedScenario = arguments[scenarioIndex + 1]
        guard [
            "logged-out",
            "local-auth",
            "local-registration"
        ].contains(requestedScenario) else {
            return Parsed(result: .failed(.invalidArguments), shouldReset: false)
        }
        let hasReset = arguments.contains(reset)
        guard requestedScenario == "local-auth" || hasReset else {
            return Parsed(result: .failed(.invalidArguments), shouldReset: false)
        }
        let result: Self
        switch requestedScenario {
        case "logged-out":
            result = .loggedOut
        case "local-auth":
            result = .localAuthentication
        default:
            result = .localRegistration
        }
        return Parsed(
            result: result,
            shouldReset: hasReset
        )
    }

    private static func reset(
        _ selection: Self,
        credentialStore: any AccountCredentialStore,
        restoreSuppression: any AccountCredentialRestoreSuppressing,
        additionalReset: () throws -> Void = {}
    ) -> Self {
        do {
            try credentialStore.delete()
            try restoreSuppression.clearRestoreSuppression()
            try additionalReset()
            return selection
        } catch {
            return .failed(.resetFailed)
        }
    }
}

struct AutomationLaunchFailureView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Automation launch failed")
                .font(.headline)
            Text("Check the test launch configuration and try again.")
                .multilineTextAlignment(.center)
        }
        .padding()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mavio.automation.launch-failed")
    }
}
#endif
