import XCTest

final class AuthenticationSmokeTests: XCTestCase {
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

    func testFixedLocalAccountLogsInAndReachesHome() {
        app.launchArguments = [
            "--automation-mode",
            "--automation-scenario", "local-auth",
            "--automation-reset-data",
        ]
        app.launch()

        let landingLogin = app.descendants(matching: .any)["mavio.auth.landing.log-in"]
        XCTAssertTrue(landingLogin.waitForExistence(timeout: 10))
        landingLogin.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.auth.login.screen"]
                .waitForExistence(timeout: 5)
        )
        let email = app.textFields["mavio.auth.login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("automation.user@example.invalid")

        let password = app.secureTextFields["mavio.auth.login.password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("WrongLocalSmoke1!")

        let submit = app.descendants(matching: .any)["mavio.auth.login.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()

        let toastMessages = app.staticTexts.matching(identifier: "mavio.toast.message")
        XCTAssertTrue(toastMessages.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.auth.login.screen"].exists
        )
        XCTAssertEqual(toastMessages.count, 1)

        password.tap()
        password.typeText("LocalSmokeOnly1!")
        submit.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.home.main.screen"]
                .waitForExistence(timeout: 10)
        )

        XCTAssertEqual(
            app.buttons.matching(identifier: "mavio.tab.main.home").count,
            1
        )
        XCTAssertEqual(
            app.staticTexts.matching(identifier: "mavio.tab.main.home").count,
            0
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
        let username = app.descendants(matching: .any)["mavio.profile.main.username"]
        XCTAssertTrue(username.waitForExistence(timeout: 5))
        let observedUsername = [username.label, username.value as? String].compactMap { $0 }
        XCTAssertTrue(observedUsername.contains("@Automation User"))

        app.terminate()
        app.launchArguments = [
            "--automation-mode",
            "--automation-scenario", "local-auth",
        ]
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.home.main.screen"]
                .waitForExistence(timeout: 10)
        )

        let restoredProfileTab = app.buttons["mavio.tab.main.profile"]
        XCTAssertTrue(restoredProfileTab.waitForExistence(timeout: 5))
        restoredProfileTab.tap()

        let logout = app.buttons["mavio.profile.main.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.buttons.matching(identifier: "mavio.profile.main.logout").count,
            1
        )
        XCTAssertEqual(
            app.staticTexts.matching(identifier: "mavio.profile.main.logout").count,
            0
        )
        logout.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.auth.landing.screen"]
                .waitForExistence(timeout: 10)
        )

        app.terminate()
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["mavio.auth.landing.screen"]
                .waitForExistence(timeout: 10)
        )
    }
}
