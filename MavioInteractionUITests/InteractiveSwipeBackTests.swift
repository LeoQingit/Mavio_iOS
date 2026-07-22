import XCTest

final class InteractiveSwipeBackTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func testShortLeadingEdgeDragStaysOnCurrentPage() {
        launchFixture()
        drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.20, dy: 0.5))

        assertState(depth: 3, completedPops: 0)
    }

    func testCommittedLeadingEdgeDragPopsExactlyOnePage() {
        launchFixture()
        drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))

        assertState(depth: 2, completedPops: 1)
    }

    func testLeadingEdgeDragAtRootDoesNothing() {
        launchFixture(depth: 1)
        drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))

        assertState(depth: 1, completedPops: 0)
    }

    func testVerticalLeadingEdgeDragDoesNothing() {
        launchFixture()
        drag(from: CGVector(dx: 0.01, dy: 0.25), to: CGVector(dx: 0.02, dy: 0.75))

        assertState(depth: 3, completedPops: 0)
    }

    func testNonEdgeHorizontalDragDoesNothing() {
        launchFixture()
        drag(from: CGVector(dx: 0.25, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))

        assertState(depth: 3, completedPops: 0)
    }

    func testRepeatedCommittedDragsPopOnceEachAndStopAtRoot() {
        launchFixture()

        for _ in 0..<3 {
            drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))
        }

        assertState(depth: 1, completedPops: 2)
    }

    func testShortLeadingEdgeDragStaysOnClipsSummary() {
        launchClipsSummaryFixture()

        drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.20, dy: 0.5))

        XCTAssertTrue(app.staticTexts["Session summary"].exists)
        XCTAssertFalse(app.staticTexts["clips-swipe-back-root"].exists)
    }

    func testCommittedLeadingEdgeDragLeavesClipsSummary() {
        launchClipsSummaryFixture()

        drag(from: CGVector(dx: 0.01, dy: 0.5), to: CGVector(dx: 0.75, dy: 0.5))

        XCTAssertTrue(app.staticTexts["clips-swipe-back-root"].waitForExistence(timeout: 5))
    }

    private var depth: XCUIElement {
        app.staticTexts["interactive-swipe-back-depth"]
    }

    private var completedPopCount: XCUIElement {
        app.staticTexts["interactive-swipe-back-completed-pop-count"]
    }

    private func launchFixture(depth expectedDepth: Int = 3) {
        app.launchArguments = [
            "--interactive-swipe-back-fixture",
            "--interactive-swipe-back-depth",
            "\(expectedDepth)",
        ]
        app.launch()
        XCTAssertTrue(depth.waitForExistence(timeout: 5))
        assertState(depth: expectedDepth, completedPops: 0)
    }

    private func launchClipsSummaryFixture() {
        app.launchArguments = [
            "--ui-validation-fixture",
            "--ui-validation-scenario",
            "clips-swipe-back",
        ]
        app.launch()
        let summary = app.staticTexts["Summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        summary.tap()
        XCTAssertTrue(app.staticTexts["Session summary"].waitForExistence(timeout: 5))
    }

    private func assertState(depth expectedDepth: Int, completedPops: Int) {
        XCTAssertEqual(depth.label, "\(expectedDepth)")
        XCTAssertEqual(completedPopCount.label, "\(completedPops)")
    }

    private func drag(from startOffset: CGVector, to endOffset: CGVector) {
        let start = app.coordinate(withNormalizedOffset: startOffset)
        let end = app.coordinate(withNormalizedOffset: endOffset)
        start.press(forDuration: 0.1, thenDragTo: end)
    }
}
