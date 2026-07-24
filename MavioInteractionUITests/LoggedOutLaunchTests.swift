import XCTest

final class LoggedOutLaunchTests: XCTestCase {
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

    func testLoggedOutLaunchRemainsStableAfterRelaunch() {
        launchLoggedOut()
        assertLoggedOutLanding()

        app.terminate()
        launchLoggedOut()
        assertLoggedOutLanding()
    }

    private func launchLoggedOut() {
        app.launchArguments = [
            "--automation-mode",
            "--automation-scenario", "logged-out",
            "--automation-reset-data",
        ]
        app.launch()
    }

    private func assertLoggedOutLanding(
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let landing = app.descendants(matching: .any)["mavio.auth.landing.screen"]
        XCTAssertTrue(
            landing.waitForExistence(timeout: 10),
            "mavio.auth.landing.screen did not appear",
            file: file,
            line: line
        )
        assertExistsAndIsHittable("mavio.auth.landing.sign-up", file: file, line: line)
        assertExistsAndIsHittable("mavio.auth.landing.log-in", file: file, line: line)
        assertExistsAndIsHittable("mavio.auth.landing.apple", file: file, line: line)
        XCTAssertFalse(
            app.descendants(matching: .any)["session-state-loading"].exists,
            file: file,
            line: line
        )
    }

    private func assertExistsAndIsHittable(
        _ identifier: String,
        file: StaticString,
        line: UInt
    ) {
        let element = app.descendants(matching: .any)[identifier]
        XCTAssertTrue(
            element.waitForExistence(timeout: 10),
            "\(identifier) did not appear",
            file: file,
            line: line
        )

        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true"),
            object: element
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [hittable], timeout: 5),
            .completed,
            "\(identifier) was not hittable",
            file: file,
            line: line
        )
    }
}
