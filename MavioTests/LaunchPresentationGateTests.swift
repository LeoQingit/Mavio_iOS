import XCTest
@testable import Mavio

@MainActor
final class LaunchPresentationGateTests: XCTestCase {
    func testGateStartsPresentedAndConsumesOnlyOnceOnNextMainActorTurn() async {
        let gate = LaunchPresentationGate()

        XCTAssertTrue(gate.isPresented)
        await gate.dismissAfterFirstFrame()
        XCTAssertFalse(gate.isPresented)
        await gate.dismissAfterFirstFrame()
        XCTAssertFalse(gate.isPresented)
    }

    func testRootWiringKeepsContentViewBehindLaunchOverlayWithoutDelayOrSceneReset() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let app = try String(
            contentsOf: root.appendingPathComponent("Mavio/App/MavioApp.swift"),
            encoding: .utf8
        )
        let gate = try String(
            contentsOf: root.appendingPathComponent("Mavio/App/LaunchPresentationGate.swift"),
            encoding: .utf8
        )

        XCTAssertTrue(app.contains("@StateObject"))
        XCTAssertTrue(app.contains("ContentView()"))
        XCTAssertTrue(app.contains("if launchGate.isPresented"))
        XCTAssertTrue(app.contains("LaunchScreenView()"))
        XCTAssertTrue(app.contains("await launchGate.dismissAfterFirstFrame()"))
        XCTAssertTrue(gate.contains("await Task.yield()"))
        XCTAssertTrue(gate.contains("transaction.disablesAnimations = true"))
        for forbidden in ["sleep", "asyncAfter", "Timer", "DispatchQueue", "scenePhase", "URLSession"] {
            XCTAssertFalse(app.contains(forbidden) || gate.contains(forbidden), forbidden)
        }
        XCTAssertFalse(app.contains(".transition("))
    }
}
