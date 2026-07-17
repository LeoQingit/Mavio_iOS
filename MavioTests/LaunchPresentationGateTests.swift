import Combine
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class LaunchPresentationGateTests: XCTestCase {
    func testCallerCancellationDoesNotShortenMinimumDisplayWait() async {
        let nextTurnScheduled = expectation(description: "next turn scheduled")
        let nextTurnCompleted = expectation(description: "next turn completed")
        let minimumWaitScheduled = expectation(description: "minimum wait scheduled")
        let dismissed = expectation(description: "gate publishes dismissal")
        let nextTurnProbe = SuspensionProbe(onSuspend: nextTurnScheduled.fulfill)
        let minimumWaitProbe = SuspensionProbe(
            resumesOnCancellation: true,
            onSuspend: minimumWaitScheduled.fulfill
        )
        let gate = LaunchPresentationGate(
            nextTurn: {
                await nextTurnProbe.suspend()
                nextTurnCompleted.fulfill()
            },
            minimumDisplayWait: minimumWaitProbe.suspend
        )
        var publishedValues: [Bool] = []
        let observation = gate.$isPresented
            .dropFirst()
            .sink { value in
                publishedValues.append(value)
                if !value { dismissed.fulfill() }
            }

        let caller = Task { await gate.dismissAfterFirstFrame() }
        await fulfillment(of: [nextTurnScheduled, minimumWaitScheduled], timeout: 1)

        caller.cancel()
        nextTurnProbe.releaseAll()
        await fulfillment(of: [nextTurnCompleted], timeout: 1)
        await Task.yield()

        XCTAssertTrue(gate.isPresented)
        XCTAssertTrue(publishedValues.isEmpty)

        minimumWaitProbe.releaseAll()
        await fulfillment(of: [dismissed], timeout: 1)
        await caller.value

        XCTAssertFalse(gate.isPresented)
        XCTAssertEqual(publishedValues, [false])
        XCTAssertEqual(nextTurnProbe.callCount, 1)
        XCTAssertEqual(minimumWaitProbe.callCount, 1)
        withExtendedLifetime(observation) {}
    }

    func testDismissalWaitsForMinimumDisplayAfterNextTurnAndPublishesOnce() async {
        let nextTurnScheduled = expectation(description: "next turn scheduled")
        let minimumWaitScheduled = expectation(description: "minimum wait scheduled")
        let nextTurnProbe = SuspensionProbe(onSuspend: nextTurnScheduled.fulfill)
        let minimumWaitProbe = SuspensionProbe(onSuspend: minimumWaitScheduled.fulfill)
        let gate = LaunchPresentationGate(
            nextTurn: nextTurnProbe.suspend,
            minimumDisplayWait: minimumWaitProbe.suspend
        )
        var publishedValues: [Bool] = []
        let observation = gate.$isPresented
            .dropFirst()
            .sink { publishedValues.append($0) }

        let firstDismissal = Task { await gate.dismissAfterFirstFrame() }
        await fulfillment(of: [nextTurnScheduled, minimumWaitScheduled], timeout: 1)
        XCTAssertTrue(gate.isPresented)

        nextTurnProbe.releaseAll()
        await Task.yield()
        XCTAssertTrue(gate.isPresented)

        await gate.dismissAfterFirstFrame()
        XCTAssertEqual(nextTurnProbe.callCount, 1)
        XCTAssertEqual(minimumWaitProbe.callCount, 1)

        minimumWaitProbe.releaseAll()
        await firstDismissal.value

        XCTAssertFalse(gate.isPresented)
        XCTAssertEqual(publishedValues, [false])
        await gate.dismissAfterFirstFrame()
        XCTAssertEqual(nextTurnProbe.callCount, 1)
        XCTAssertEqual(minimumWaitProbe.callCount, 1)
        withExtendedLifetime(observation) {}
    }

    func testDismissalWaitsForNextTurnAfterMinimumDisplayAndPublishesOnce() async {
        let nextTurnScheduled = expectation(description: "next turn scheduled")
        let minimumWaitScheduled = expectation(description: "minimum wait scheduled")
        let nextTurnProbe = SuspensionProbe(onSuspend: nextTurnScheduled.fulfill)
        let minimumWaitProbe = SuspensionProbe(onSuspend: minimumWaitScheduled.fulfill)
        let gate = LaunchPresentationGate(
            nextTurn: nextTurnProbe.suspend,
            minimumDisplayWait: minimumWaitProbe.suspend
        )
        var publishedValues: [Bool] = []
        let observation = gate.$isPresented
            .dropFirst()
            .sink { publishedValues.append($0) }

        let firstDismissal = Task { await gate.dismissAfterFirstFrame() }
        await fulfillment(of: [nextTurnScheduled, minimumWaitScheduled], timeout: 1)
        XCTAssertTrue(gate.isPresented)

        minimumWaitProbe.releaseAll()
        await Task.yield()
        XCTAssertTrue(gate.isPresented)

        await gate.dismissAfterFirstFrame()
        XCTAssertEqual(nextTurnProbe.callCount, 1)
        XCTAssertEqual(minimumWaitProbe.callCount, 1)

        nextTurnProbe.releaseAll()
        await firstDismissal.value

        XCTAssertFalse(gate.isPresented)
        XCTAssertEqual(publishedValues, [false])
        await gate.dismissAfterFirstFrame()
        XCTAssertEqual(nextTurnProbe.callCount, 1)
        XCTAssertEqual(minimumWaitProbe.callCount, 1)
        withExtendedLifetime(observation) {}
    }

    func testLaunchRootRendersOverlayAboveContentThenNeverReplaysForSameGate() async throws {
        let firstScheduled = expectation(description: "hosted root schedules dismissal")
        let dismissed = expectation(description: "gate publishes dismissal")
        let probe = SuspensionProbe(onSuspend: firstScheduled.fulfill)
        let gate = LaunchPresentationGate(
            nextTurn: probe.suspend,
            minimumDisplayWait: {}
        )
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
        let gate = LaunchPresentationGate(nextTurn: {}, minimumDisplayWait: {})
        await gate.dismissAfterFirstFrame()

        let root = host(
            LaunchRootView(launchGate: gate) { ContentView() }
        )

        XCTAssertFalse(try snapshotPNG(of: root.controller.view).isEmpty)
        withExtendedLifetime(root.window) {}
    }

    func testRootWiringContainsConcurrentMinimumDelayAndNoSceneReset() throws {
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
        XCTAssertTrue(gate.contains("Task.sleep(for: .milliseconds(600))"))
        XCTAssertTrue(gate.contains("async let"))
        XCTAssertTrue(gate.contains("Transaction(animation: nil)"))
        XCTAssertTrue(gate.contains("transaction.disablesAnimations = true"))
        for forbidden in ["asyncAfter", "Timer", "DispatchQueue", "scenePhase", "URLSession"] {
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
    private let resumesOnCancellation: Bool
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private(set) var callCount = 0

    init(
        resumesOnCancellation: Bool = false,
        onSuspend: @escaping () -> Void
    ) {
        self.resumesOnCancellation = resumesOnCancellation
        self.onSuspend = onSuspend
    }

    func suspend() async {
        callCount += 1
        onSuspend()
        if resumesOnCancellation {
            await withTaskCancellationHandler {
                await suspendUntilReleased()
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.releaseAll()
                }
            }
        } else {
            await suspendUntilReleased()
        }
    }

    private func suspendUntilReleased() async {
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
