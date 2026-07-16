import Combine
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class LaunchPresentationGateTests: XCTestCase {
    func testConcurrentDismissalsWaitForOneNextTurnAndPublishOnce() async {
        let firstScheduled = expectation(description: "first dismissal schedules the next turn")
        let probe = SuspensionProbe(onSuspend: firstScheduled.fulfill)
        let gate = LaunchPresentationGate(nextTurn: probe.suspend)
        var publishedValues: [Bool] = []
        let observation = gate.$isPresented
            .dropFirst()
            .sink { publishedValues.append($0) }

        let firstDismissal = Task { await gate.dismissAfterFirstFrame() }
        await fulfillment(of: [firstScheduled], timeout: 1)
        XCTAssertTrue(gate.isPresented)

        let secondStarted = expectation(description: "second dismissal starts")
        let secondDismissal = Task {
            secondStarted.fulfill()
            await gate.dismissAfterFirstFrame()
        }
        await fulfillment(of: [secondStarted], timeout: 1)
        await Task.yield()

        XCTAssertEqual(probe.callCount, 1)
        XCTAssertTrue(gate.isPresented)

        probe.releaseAll()
        await firstDismissal.value
        await secondDismissal.value

        XCTAssertFalse(gate.isPresented)
        XCTAssertEqual(publishedValues, [false])
        XCTAssertEqual(probe.callCount, 1)
        withExtendedLifetime(observation) {}
    }

    func testLaunchRootRendersOverlayAboveContentThenNeverReplaysForSameGate() async throws {
        let firstScheduled = expectation(description: "hosted root schedules dismissal")
        let dismissed = expectation(description: "gate publishes dismissal")
        let probe = SuspensionProbe(onSuspend: firstScheduled.fulfill)
        let gate = LaunchPresentationGate(nextTurn: probe.suspend)
        let observation = gate.$isPresented
            .dropFirst()
            .sink { isPresented in
                if !isPresented { dismissed.fulfill() }
            }
        let content = Color(red: 1, green: 0, blue: 1).ignoresSafeArea()
        let reference = host(content)
        let initialRoot = host(
            LaunchRootView(launchGate: gate) { content }
        )

        await fulfillment(of: [firstScheduled], timeout: 1)
        let referencePNG = try snapshotPNG(of: reference.controller.view)
        let initialPNG = try snapshotPNG(of: initialRoot.controller.view)
        XCTAssertNotEqual(initialPNG, referencePNG)
        XCTAssertTrue(gate.isPresented)

        probe.releaseAll()
        await fulfillment(of: [dismissed], timeout: 1)
        await Task.yield()
        initialRoot.controller.view.layoutIfNeeded()

        XCTAssertFalse(gate.isPresented)
        XCTAssertEqual(try snapshotPNG(of: initialRoot.controller.view), referencePNG)

        let rebuiltRoot = host(
            LaunchRootView(launchGate: gate) { content }
        )
        await Task.yield()
        XCTAssertEqual(probe.callCount, 1)
        XCTAssertEqual(try snapshotPNG(of: rebuiltRoot.controller.view), referencePNG)
        probe.releaseAll()
        withExtendedLifetime((observation, reference.window, initialRoot.window, rebuiltRoot.window)) {}
    }

    func testLaunchRootHostsExistingContentView() async throws {
        let gate = LaunchPresentationGate()
        await gate.dismissAfterFirstFrame()

        let root = host(
            LaunchRootView(launchGate: gate) { ContentView() }
        )

        XCTAssertFalse(try snapshotPNG(of: root.controller.view).isEmpty)
        withExtendedLifetime(root.window) {}
    }

    func testRootWiringContainsOnlyYieldAndNoDelayOrSceneReset() throws {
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
        XCTAssertTrue(app.contains("LaunchRootView(launchGate: launchGate)"))
        XCTAssertTrue(app.contains("ContentView()"))
        XCTAssertTrue(gate.contains("await Task.yield()"))
        XCTAssertTrue(gate.contains("Transaction(animation: nil)"))
        XCTAssertTrue(gate.contains("transaction.disablesAnimations = true"))
        for forbidden in ["sleep", "asyncAfter", "Timer", "DispatchQueue", "scenePhase", "URLSession"] {
            XCTAssertFalse(app.contains(forbidden) || gate.contains(forbidden), forbidden)
        }
        XCTAssertFalse(app.contains(".transition("))
    }

    private func host<Content: View>(_ content: Content) -> (controller: UIHostingController<Content>, window: UIWindow) {
        let controller = UIHostingController(rootView: content)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.frame = window.bounds
        controller.view.layoutIfNeeded()
        return (controller, window)
    }

    private func snapshotPNG(of view: UIView) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        return try XCTUnwrap(image.pngData())
    }
}

@MainActor
private final class SuspensionProbe {
    private let onSuspend: () -> Void
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private(set) var callCount = 0

    init(onSuspend: @escaping () -> Void) {
        self.onSuspend = onSuspend
    }

    func suspend() async {
        callCount += 1
        onSuspend()
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func releaseAll() {
        let suspended = continuations
        continuations.removeAll()
        suspended.forEach { $0.resume() }
    }
}
