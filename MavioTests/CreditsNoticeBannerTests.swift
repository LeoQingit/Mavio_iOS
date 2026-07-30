import XCTest
import CoreGraphics
@testable import Mavio

final class CreditsNoticeBannerTests: XCTestCase {
    func testCreditsNoticePresentsFromHomeAndPushesFromProfileWithoutDuplicates() {
        XCTAssertEqual(MainTabView.creditsNoticeDestination(
            selectedTab: .home,
            profilePath: [],
            isPresented: false
        ), .present)
        XCTAssertEqual(MainTabView.creditsNoticeDestination(
            selectedTab: .profile,
            profilePath: [],
            isPresented: false
        ), .pushProfile)
        XCTAssertEqual(MainTabView.creditsNoticeDestination(
            selectedTab: .profile,
            profilePath: [.credits],
            isPresented: false
        ), .none)
        XCTAssertEqual(MainTabView.creditsNoticeDestination(
            selectedTab: .home,
            profilePath: [],
            isPresented: true
        ), .none)
    }

    @MainActor
    func testActualLifecycleWaitsForEntranceCompletionThenKeepsFiveSecondLifetime() async {
        let sleep = CreditsNoticeBannerLifecycleSleepProbe()
        var events: [String] = []
        let lifecycle = CreditsNoticeBannerLifecycle(
            sleep: { try await sleep.sleep(for: $0) },
            onFullyVisible: { events.append("fully-visible") },
            announce: { events.append("announcement") },
            onDismiss: { events.append("dismissed") }
        )

        XCTAssertTrue(events.isEmpty)
        let durationsBeforeEntrance = await sleep.durations()
        XCTAssertTrue(durationsBeforeEntrance.isEmpty)

        lifecycle.entranceAnimationDidComplete()
        XCTAssertEqual(events, ["fully-visible", "announcement"])
        await sleep.waitForInvocationCount(1)
        let visibleDurations = await sleep.durations()
        XCTAssertEqual(visibleDurations, [.seconds(5)])
        XCTAssertFalse(lifecycle.requestsDismissal)

        await sleep.completeNext()
        for _ in 0..<20 where !lifecycle.requestsDismissal { await Task.yield() }
        XCTAssertTrue(lifecycle.requestsDismissal)
        XCTAssertEqual(events, ["fully-visible", "announcement"])

        lifecycle.dismissalAnimationDidComplete()
        XCTAssertEqual(events, ["fully-visible", "announcement", "dismissed"])
    }

    @MainActor
    func testActualLifecycleMapsTapUpwardSwipeAndAccessibilityDismissal() {
        assertDismiss { $0.tapDismiss() }
        assertDismiss { $0.dragDismiss(translation: CGSize(width: 2, height: -30)) }
        assertDismiss { $0.accessibilityDismissAction() }

        var nonUpwardDismissCount = 0
        let nonUpward = makeLifecycle { nonUpwardDismissCount += 1 }
        nonUpward.dragDismiss(translation: CGSize(width: 2, height: 30))
        XCTAssertFalse(nonUpward.requestsDismissal)
        nonUpward.dismissalAnimationDidComplete()
        XCTAssertEqual(nonUpwardDismissCount, 0)
    }

    func testActualViewUsesAnimationCompletionTwoLinesAndAccessibilityContracts() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/Features/Credits/CreditsNoticeBanner.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertTrue(source.contains("completionCriteria: .removed"))
        XCTAssertTrue(source.contains("completion: {\n                lifecycle.entranceAnimationDidComplete()"))
        XCTAssertFalse(source.contains("Task.sleep(for: CreditsNoticeBannerLayout.entranceDuration)"))
        XCTAssertTrue(source.contains(".lineLimit(CreditsNoticeBannerLayout.maximumDetailLines)"))
        XCTAssertTrue(source.contains(".accessibilityLabel(CreditsNoticeBannerLayout.accessibilityLabel(detail: notice.detail))"))
        XCTAssertTrue(source.contains(".accessibilityAction(named: Text(\"Dismiss\")"))
        XCTAssertTrue(source.contains("UIAccessibility.post(notification: .announcement"))
        XCTAssertTrue(source.contains("onTap()"))
        XCTAssertTrue(source.contains("lifecycle.tapDismiss()"))
    }

    func testOverlayLayoutPreservesContentAndStartsBelowSafeArea() {
        let container = CGRect(x: 0, y: 0, width: 430, height: 932)
        let layout = CreditsNoticeBannerLayout.frames(
            in: container,
            safeAreaTop: 59
        )

        XCTAssertEqual(layout.content, container)
        XCTAssertEqual(layout.banner.minX, 24)
        XCTAssertEqual(layout.banner.minY, 67)
        XCTAssertEqual(layout.banner.width, 382)
        XCTAssertEqual(layout.banner.height, 64)
    }

    func testHostCapturesSafeAreaBeforeInnerOverlayIgnoresIt() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/App/ContentView.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        let hostStart = try XCTUnwrap(source.range(of: "private struct CreditsNoticeBannerHost"))
        let overlayStart = try XCTUnwrap(source.range(of: "private struct CreditsNoticeBannerOverlay"))
        let hostSource = String(source[hostStart.lowerBound..<overlayStart.lowerBound])
        let overlaySource = String(source[overlayStart.lowerBound...])

        XCTAssertTrue(hostSource.contains("let safeAreaTop = geometry.safeAreaInsets.top"))
        XCTAssertTrue(hostSource.contains("CreditsNoticeBannerOverlay("))
        XCTAssertFalse(hostSource.contains(".ignoresSafeArea()"))
        XCTAssertTrue(overlaySource.contains(".ignoresSafeArea()"))
    }

    func testHomeUsesPresentationWhileBannerUsesContextualDestination() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let mainTabSource = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/App/MainTabView.swift"),
            encoding: .utf8
        )
        let homeFlowSource = try String(
            contentsOf: repositoryRoot.appendingPathComponent(
                "Mavio/Features/Analysis/HomeAnalysisFlow.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(mainTabSource.contains("onCredits: presentCreditsIfNeeded"))
        XCTAssertTrue(mainTabSource.contains(".fullScreenCover(isPresented: $creditsIsPresented)"))
        XCTAssertTrue(mainTabSource.contains(".onChange(of: creditsNoticePresentationRequestGeneration)"))
        XCTAssertTrue(mainTabSource.contains("openCreditsFromNotice()"))
        XCTAssertFalse(homeFlowSource.contains("func showCredits()"))
        XCTAssertFalse(homeFlowSource.contains("case credits"))
    }

    func testDetailAndLifetimeContractsAreBounded() {
        XCTAssertEqual(CreditsNoticeBannerLayout.maximumDetailLines, 2)
        XCTAssertEqual(CreditsNoticeBannerLayout.visibleDuration, .seconds(5))
        XCTAssertEqual(CreditsNoticeBannerLayout.accessibilityLabel(detail: "Added 10"), "Credits notice, Added 10")
    }

    func testOnlyUpwardSwipeQualifiesForDragDismissal() {
        XCTAssertTrue(CreditsNoticeBannerLayout.shouldDismiss(translation: CGSize(width: 4, height: -30)))
        XCTAssertFalse(CreditsNoticeBannerLayout.shouldDismiss(translation: CGSize(width: 0, height: 30)))
        XCTAssertFalse(CreditsNoticeBannerLayout.shouldDismiss(translation: CGSize(width: 40, height: -25)))
    }

    @MainActor
    private func makeLifecycle(
        onDismiss: @escaping @MainActor () -> Void = {}
    ) -> CreditsNoticeBannerLifecycle {
        CreditsNoticeBannerLifecycle(
            sleep: { _ in },
            onFullyVisible: {},
            announce: {},
            onDismiss: onDismiss
        )
    }

    @MainActor
    private func assertDismiss(
        _ action: (CreditsNoticeBannerLifecycle) -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var dismissCount = 0
        let lifecycle = makeLifecycle { dismissCount += 1 }
        action(lifecycle)
        XCTAssertTrue(lifecycle.requestsDismissal, file: file, line: line)
        lifecycle.dismissalAnimationDidComplete()
        XCTAssertEqual(dismissCount, 1, file: file, line: line)
    }
}

private actor CreditsNoticeBannerLifecycleSleepProbe {
    private var recordedDurations: [Duration] = []
    private var continuations: [CheckedContinuation<Void, Error>] = []

    func sleep(for duration: Duration) async throws {
        recordedDurations.append(duration)
        try await withCheckedThrowingContinuation { continuations.append($0) }
    }

    func waitForInvocationCount(_ expected: Int) async {
        while recordedDurations.count < expected { await Task.yield() }
    }

    func durations() -> [Duration] { recordedDurations }

    func completeNext() {
        continuations.removeFirst().resume()
    }
}
