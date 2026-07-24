import XCTest
@testable import Mavio

#if DEBUG
final class AutomationLaunchConfigurationTests: XCTestCase {
    func testRejectsIncompleteAutomationArguments() {
        let result = AutomationLaunchConfiguration.prepare(
            arguments: ["Mavio", "--automation-mode"],
            credentialStore: InMemoryAccountCredentialStore(),
            restoreSuppression: InMemoryAccountCredentialRestoreSuppression()
        )

        XCTAssertEqual(result, .failed(.invalidArguments))
    }

    func testIgnoresOrdinaryLaunchArgumentsWithoutResettingAccountState() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: ["Mavio", "-AppleLanguages", "(en)"],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )

        XCTAssertEqual(result, .inactive)
        XCTAssertEqual(credentialStore.deleteCount, 0)
        XCTAssertEqual(restoreSuppression.clearCount, 0)
    }

    func testLoggedOutScenarioResetsPersistentAccountState() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )

        XCTAssertEqual(result, .loggedOut)
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 1)
    }

    func testLocalAuthenticationScenarioResetsPersistentAccountState() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let additionalReset = TrackingAdditionalReset()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "local-auth",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression,
            additionalReset: additionalReset.call
        )

        XCTAssertEqual(result, .localAuthentication)
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 1)
        XCTAssertEqual(additionalReset.callCount, 1)
    }

    func testLocalAuthenticationWithoutResetPreservesPersistentAccountState() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let additionalReset = TrackingAdditionalReset()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "local-auth"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression,
            additionalReset: additionalReset.call
        )

        XCTAssertEqual(result, .localAuthentication)
        XCTAssertEqual(credentialStore.deleteCount, 0)
        XCTAssertEqual(restoreSuppression.clearCount, 0)
        XCTAssertEqual(additionalReset.callCount, 0)
    }

    func testLocalRegistrationScenarioResetsPersistentAccountState() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let additionalReset = TrackingAdditionalReset()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "local-registration",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression,
            additionalReset: additionalReset.call
        )

        XCTAssertEqual(result, .localRegistration)
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 1)
        XCTAssertEqual(additionalReset.callCount, 1)
    }

    func testLocalRegistrationWithoutResetIsRejectedWithoutMutation() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let additionalReset = TrackingAdditionalReset()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "local-registration"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression,
            additionalReset: additionalReset.call
        )

        XCTAssertEqual(result, .failed(.invalidArguments))
        XCTAssertEqual(credentialStore.deleteCount, 0)
        XCTAssertEqual(restoreSuppression.clearCount, 0)
        XCTAssertEqual(additionalReset.callCount, 0)
    }

    func testLocalAuthenticationAdditionalResetFailureIsFailClosed() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let additionalReset = TrackingAdditionalReset(error: TestError.expected)

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "local-auth",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression,
            additionalReset: additionalReset.call
        )

        XCTAssertEqual(result, .failed(.resetFailed))
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 1)
        XCTAssertEqual(additionalReset.callCount, 1)
    }

    func testLoggedOutScenarioWithoutResetIsRejectedWithoutMutation() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )

        XCTAssertEqual(result, .failed(.invalidArguments))
        XCTAssertEqual(credentialStore.deleteCount, 0)
        XCTAssertEqual(restoreSuppression.clearCount, 0)
    }

    func testPositionalLocalAuthValueDoesNotChangeLoggedOutScenario() {
        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data",
                "local-auth"
            ],
            credentialStore: InMemoryAccountCredentialStore(),
            restoreSuppression: InMemoryAccountCredentialRestoreSuppression()
        )

        XCTAssertEqual(result, .loggedOut)
    }

    func testRejectsAutomationCombinedWithExistingDebugFixture() {
        for fixture in [
            "--recording-guide-fixture",
            "--ui-validation-fixture",
            "--interactive-swipe-back-fixture"
        ] {
            let credentialStore = TrackingCredentialStore()
            let restoreSuppression = TrackingRestoreSuppression()

            let result = AutomationLaunchConfiguration.prepare(
                arguments: [
                    "Mavio",
                    "--automation-mode",
                    "--automation-scenario", "logged-out",
                    "--automation-reset-data",
                    fixture
                ],
                credentialStore: credentialStore,
                restoreSuppression: restoreSuppression
            )

            XCTAssertEqual(result, .failed(.invalidArguments), fixture)
            XCTAssertEqual(credentialStore.deleteCount, 0, fixture)
            XCTAssertEqual(restoreSuppression.clearCount, 0, fixture)
        }
    }

    func testRejectsUnknownDuplicateAndUnsupportedAutomationArguments() {
        let invalidArguments = [
            [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data",
                "--automation-extra"
            ],
            [
                "Mavio",
                "--automation-mode",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data"
            ],
            [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "signed-in",
                "--automation-reset-data"
            ]
        ]

        for arguments in invalidArguments {
            let credentialStore = TrackingCredentialStore()
            let restoreSuppression = TrackingRestoreSuppression()

            XCTAssertEqual(
                AutomationLaunchConfiguration.prepare(
                    arguments: arguments,
                    credentialStore: credentialStore,
                    restoreSuppression: restoreSuppression
                ),
                .failed(.invalidArguments)
            )
            XCTAssertEqual(credentialStore.deleteCount, 0)
            XCTAssertEqual(restoreSuppression.clearCount, 0)
        }
    }

    func testResetIsIdempotent() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression()
        let arguments = [
            "Mavio",
            "--automation-mode",
            "--automation-scenario", "logged-out",
            "--automation-reset-data"
        ]

        for _ in 0..<2 {
            XCTAssertEqual(
                AutomationLaunchConfiguration.prepare(
                    arguments: arguments,
                    credentialStore: credentialStore,
                    restoreSuppression: restoreSuppression
                ),
                .loggedOut
            )
        }

        XCTAssertEqual(credentialStore.deleteCount, 2)
        XCTAssertEqual(restoreSuppression.clearCount, 2)
    }

    func testResetFailureIsFailClosedWithoutClearingLaterState() {
        let credentialStore = TrackingCredentialStore(deleteError: TestError.expected)
        let restoreSuppression = TrackingRestoreSuppression()

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )

        XCTAssertEqual(result, .failed(.resetFailed))
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 0)
    }

    func testRestoreSuppressionResetFailureIsFailClosed() {
        let credentialStore = TrackingCredentialStore()
        let restoreSuppression = TrackingRestoreSuppression(clearError: TestError.expected)

        let result = AutomationLaunchConfiguration.prepare(
            arguments: [
                "Mavio",
                "--automation-mode",
                "--automation-scenario", "logged-out",
                "--automation-reset-data"
            ],
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )

        XCTAssertEqual(result, .failed(.resetFailed))
        XCTAssertEqual(credentialStore.deleteCount, 1)
        XCTAssertEqual(restoreSuppression.clearCount, 1)
    }
}

private final class TrackingCredentialStore: AccountCredentialStore, @unchecked Sendable {
    private(set) var deleteCount = 0
    private let deleteError: Error?

    init(deleteError: Error? = nil) {
        self.deleteError = deleteError
    }

    func load() throws -> Token? { nil }
    func save(_ token: Token) throws {}
    func delete() throws {
        deleteCount += 1
        if let deleteError { throw deleteError }
    }
}

private final class TrackingRestoreSuppression:
    AccountCredentialRestoreSuppressing, @unchecked Sendable {
    private(set) var clearCount = 0
    private let clearError: Error?

    init(clearError: Error? = nil) {
        self.clearError = clearError
    }

    func isRestoreSuppressed() throws -> Bool { false }
    func suppressRestore() throws {}
    func clearRestoreSuppression() throws {
        clearCount += 1
        if let clearError { throw clearError }
    }
}

private final class TrackingAdditionalReset {
    private(set) var callCount = 0
    private let error: Error?

    init(error: Error? = nil) {
        self.error = error
    }

    func call() throws {
        callCount += 1
        if let error { throw error }
    }
}

private enum TestError: Error {
    case expected
}
#endif
