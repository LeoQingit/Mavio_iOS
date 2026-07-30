import XCTest

final class RegistrationResetSmokeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() {
        if testRun?.failureCount ?? 0 > 0 {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.lifetime = .keepAlways
            add(screenshot)

            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Accessibility hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }

        app = nil
        super.tearDown()
    }

    func testRegistersLogsOutResetsPasswordAndLogsIn() {
        app.launchArguments = [
            "--automation-mode",
            "--automation-scenario", "local-registration",
            "--automation-reset-data",
        ]
        app.launch()

        let signUp = app.buttons["mavio.auth.landing.sign-up"]
        XCTAssertTrue(signUp.waitForExistence(timeout: 10))
        signUp.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.signup.screen"].waitForExistence(timeout: 5)
        )
        let email = app.textFields["mavio.auth.signup.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("automation.registration@example.invalid")

        let password = app.secureTextFields["mavio.auth.signup.password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        let dismissRegistrationStrongPassword = app.buttons["xmark"]
        if dismissRegistrationStrongPassword.waitForExistence(timeout: 2) {
            dismissRegistrationStrongPassword.tap()
            password.tap()
        }
        XCTAssertTrue(app.keyboards.keys["a"].waitForExistence(timeout: 5))
        password.typeText("RegistrationSmoke1!")

        let passwordConfirmation =
            app.secureTextFields["mavio.auth.signup.password-confirmation"]
        XCTAssertTrue(passwordConfirmation.waitForExistence(timeout: 5))
        passwordConfirmation.tap()
        passwordConfirmation.typeText("RegistrationSmoke1!")

        let createAccount = app.buttons["mavio.auth.signup.submit"]
        XCTAssertTrue(createAccount.waitForExistence(timeout: 5))
        createAccount.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.verification.screen"].waitForExistence(timeout: 5)
        )
        let code = app.textFields["mavio.auth.verification.code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("037941")

        let verify = app.buttons["mavio.auth.verification.submit"]
        XCTAssertTrue(verify.waitForExistence(timeout: 5))
        verify.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.success.screen"].waitForExistence(timeout: 10)
        )
        let referralEntry = app.buttons["mavio.auth.success.referral.open"]
        XCTAssertTrue(referralEntry.waitForExistence(timeout: 5))
        referralEntry.tap()

        let referralModal =
            app.descendants(matching: .any)["mavio.auth.success.referral.modal"]
        XCTAssertTrue(referralModal.waitForExistence(timeout: 5))

        let referralCode = app.textFields["mavio.auth.success.referral.code"]
        XCTAssertTrue(referralCode.waitForExistence(timeout: 5))
        referralCode.tap()
        referralCode.typeText("friend42")

        let referralVerify = app.buttons["mavio.auth.success.referral.verify"]
        XCTAssertTrue(referralVerify.waitForExistence(timeout: 5))
        referralVerify.tap()

        XCTAssertFalse(referralModal.waitForExistence(timeout: 2))
        XCTAssertFalse(referralEntry.exists)

        let continueButton = app.buttons["mavio.auth.success.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        continueButton.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.home.main.screen"]
                .waitForExistence(timeout: 10)
        )

        XCTAssertEqual(
            app.buttons.matching(identifier: "mavio.tab.main.profile").count,
            1
        )
        XCTAssertEqual(
            app.staticTexts.matching(identifier: "mavio.tab.main.profile").count,
            0
        )
        let profileTab = app.buttons["mavio.tab.main.profile"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 5))
        profileTab.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.profile.main.screen"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertEqual(
            app.buttons.matching(identifier: "mavio.profile.main.logout").count,
            1
        )
        XCTAssertEqual(
            app.staticTexts.matching(identifier: "mavio.profile.main.logout").count,
            0
        )
        let logout = app.buttons["mavio.profile.main.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        logout.tap()

        let confirmLogout =
            app.buttons["mavio.destructive-confirmation.confirm"]
        XCTAssertTrue(confirmLogout.waitForExistence(timeout: 5))
        confirmLogout.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.auth.landing.screen"]
                .waitForExistence(timeout: 10)
        )

        let login = app.buttons["mavio.auth.landing.log-in"]
        XCTAssertTrue(login.waitForExistence(timeout: 5))
        login.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.login.screen"].waitForExistence(timeout: 5)
        )
        let forgotPassword = app.buttons["mavio.auth.login.forgot"]
        XCTAssertTrue(forgotPassword.waitForExistence(timeout: 5))
        forgotPassword.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.forgot.screen"].waitForExistence(timeout: 5)
        )
        let resetEmail = app.textFields["mavio.auth.forgot.email"]
        XCTAssertTrue(resetEmail.waitForExistence(timeout: 5))
        resetEmail.tap()
        resetEmail.typeText("automation.registration@example.invalid")
        resetEmail.typeText("\n")

        let requestReset = app.buttons["mavio.auth.forgot.submit"]
        XCTAssertTrue(requestReset.waitForExistence(timeout: 5))
        requestReset.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.reset.verification.screen"]
                .waitForExistence(timeout: 5)
        )
        let resetCode = app.textFields["mavio.auth.reset.verification.code"]
        XCTAssertTrue(resetCode.waitForExistence(timeout: 5))
        resetCode.tap()
        resetCode.typeText("000000")

        let verifyResetCode = app.buttons["mavio.auth.reset.verification.submit"]
        XCTAssertTrue(verifyResetCode.waitForExistence(timeout: 5))
        verifyResetCode.tap()

        let resetErrorToasts = app.staticTexts.matching(
            identifier: "mavio.toast.message"
        )
        XCTAssertTrue(resetErrorToasts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(resetErrorToasts.count, 1)
        XCTAssertTrue(app.staticTexts["mavio.auth.reset.verification.screen"].exists)
        XCTAssertFalse(app.staticTexts["mavio.auth.reset.screen"].exists)

        resetCode.tap()
        resetCode.typeText(
            String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6)
        )
        resetCode.typeText("037941")
        verifyResetCode.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.reset.screen"].waitForExistence(timeout: 5)
        )
        let newPassword = app.secureTextFields["mavio.auth.reset.password"]
        XCTAssertTrue(newPassword.waitForExistence(timeout: 5))
        newPassword.tap()
        let dismissStrongPassword = app.buttons["xmark"]
        if dismissStrongPassword.waitForExistence(timeout: 2) {
            dismissStrongPassword.tap()
            newPassword.tap()
        }
        XCTAssertTrue(app.keyboards.keys["a"].waitForExistence(timeout: 5))
        newPassword.typeText("NewPassword2")

        let confirmation = app.secureTextFields["mavio.auth.reset.confirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        confirmation.typeText("NewPassword2")

        let submitReset = app.buttons["mavio.auth.reset.submit"]
        XCTAssertTrue(submitReset.waitForExistence(timeout: 5))
        submitReset.tap()

        XCTAssertTrue(
            app.staticTexts["mavio.auth.login.screen"].waitForExistence(timeout: 10)
        )
        let loginPassword = app.secureTextFields["mavio.auth.login.password"]
        XCTAssertTrue(loginPassword.waitForExistence(timeout: 5))
        loginPassword.tap()
        loginPassword.typeText("NewPassword2")
        loginPassword.typeText("\n")

        let submitLogin = app.buttons["mavio.auth.login.submit"]
        XCTAssertTrue(submitLogin.waitForExistence(timeout: 5))
        submitLogin.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.home.main.screen"]
                .waitForExistence(timeout: 10)
        )
    }
}
