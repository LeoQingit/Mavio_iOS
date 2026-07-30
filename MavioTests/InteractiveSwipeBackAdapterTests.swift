import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class InteractiveSwipeBackAdapterTests: XCTestCase {
    func testInstalledDelegateRejectsActiveTransitionFromNavigationController() throws {
        let host = UIHostingController(rootView: AnyView(Harness(state: RenderState())))
        let navigation = TransitioningNavigationController(rootViewController: host)
        let gesture = try XCTUnwrap(navigation.interactivePopGestureRecognizer)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        settle(window)
        navigation.pushViewController(UIViewController(), animated: false)

        XCTAssertTrue(gesture.delegate?.gestureRecognizerShouldBegin?(gesture) == true)
        navigation.transitionOverride = FakeTransitionCoordinator()
        XCTAssertFalse(gesture.delegate?.gestureRecognizerShouldBegin?(gesture) == true)
    }

    func testBeginDecisionRejectsRootAndActiveTransition() {
        XCTAssertFalse(InteractiveSwipeBackBeginDecision.shouldBegin(
            stackDepth: 1,
            isTransitioning: false
        ))
        XCTAssertTrue(InteractiveSwipeBackBeginDecision.shouldBegin(
            stackDepth: 2,
            isTransitioning: false
        ))
        XCTAssertFalse(InteractiveSwipeBackBeginDecision.shouldBegin(
            stackDepth: 2,
            isTransitioning: true
        ))
    }

    func testInstalledDelegateUsesBeginDecisionForNavigationDepth() throws {
        let host = UIHostingController(rootView: AnyView(Harness(state: RenderState())))
        let navigation = UINavigationController(rootViewController: host)
        let gesture = try XCTUnwrap(navigation.interactivePopGestureRecognizer)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        settle(window)

        XCTAssertFalse(gesture.delegate?.gestureRecognizerShouldBegin?(gesture) == true)
        navigation.pushViewController(UIViewController(), animated: false)
        XCTAssertTrue(gesture.delegate?.gestureRecognizerShouldBegin?(gesture) == true)
    }

    func testWindowFallbackRequiresExactlyOneForegroundActiveKeyWindow() {
        let selectedWindow = UIWindow()
        let backgroundWindow = UIWindow()
        let nonKeyWindow = UIWindow()

        XCTAssertTrue(InteractiveSwipeBackWindowSelection.select(from: [
            .init(
                sceneID: "scene-A",
                window: selectedWindow,
                isForegroundActive: true,
                isKeyWindow: true
            ),
            .init(
                sceneID: "scene-A",
                window: backgroundWindow,
                isForegroundActive: false,
                isKeyWindow: true
            ),
            .init(
                sceneID: "scene-A",
                window: nonKeyWindow,
                isForegroundActive: true,
                isKeyWindow: false
            ),
        ]) === selectedWindow)
        XCTAssertNil(InteractiveSwipeBackWindowSelection.select(from: [
            .init(
                sceneID: "scene-A",
                window: selectedWindow,
                isForegroundActive: true,
                isKeyWindow: true
            ),
            .init(
                sceneID: "scene-A",
                window: backgroundWindow,
                isForegroundActive: true,
                isKeyWindow: true
            ),
        ]))
        XCTAssertNil(InteractiveSwipeBackWindowSelection.select(from: [
            .init(
                sceneID: "scene-A",
                window: backgroundWindow,
                isForegroundActive: false,
                isKeyWindow: true
            ),
        ]))
        XCTAssertNil(InteractiveSwipeBackWindowSelection.select(from: [
            .init(
                sceneID: "scene-A",
                window: backgroundWindow,
                isForegroundActive: false,
                isKeyWindow: true
            ),
            .init(
                sceneID: "scene-B",
                window: selectedWindow,
                isForegroundActive: true,
                isKeyWindow: true
            ),
        ]))
    }

    func testOutOfOrderTeardownRestoresOriginalDelegateAcrossThreeOwners() throws {
        let root = UIViewController()
        let navigation = UINavigationController(rootViewController: root)
        let gesture = try XCTUnwrap(navigation.interactivePopGestureRecognizer)
        let originalDelegate = GestureDelegate()
        gesture.delegate = originalDelegate
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        settle(window)

        let hostA = makeInstallerHost()
        add(hostA, to: root, frame: root.view.bounds)
        settle(window)
        let ownerA = try XCTUnwrap(gesture.delegate)

        let hostB = makeInstallerHost()
        add(hostB, to: root, frame: root.view.bounds)
        settle(window)
        let ownerB = try XCTUnwrap(gesture.delegate)

        let hostC = makeInstallerHost()
        add(hostC, to: root, frame: root.view.bounds)
        settle(window)
        let ownerC = try XCTUnwrap(gesture.delegate)
        XCTAssertFalse(ownerA === ownerB)
        XCTAssertFalse(ownerB === ownerC)

        hostA.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertTrue(gesture.delegate === ownerC)

        hostB.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertTrue(gesture.delegate === ownerC)

        hostC.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertTrue(gesture.delegate === originalDelegate)
    }

    func testAdaptersOwnSeparateNavigationControllersAndRestoreTheirDelegates() throws {
        let homeState = RenderState()
        let profileState = RenderState()
        let homeHost = UIHostingController(
            rootView: AnyView(Harness(state: homeState))
        )
        let profileHost = UIHostingController(
            rootView: AnyView(Harness(state: profileState))
        )
        let homeNavigation = UINavigationController(rootViewController: homeHost)
        let profileNavigation = UINavigationController(rootViewController: profileHost)
        let homeGesture = try XCTUnwrap(homeNavigation.interactivePopGestureRecognizer)
        let profileGesture = try XCTUnwrap(profileNavigation.interactivePopGestureRecognizer)
        let homeOriginalDelegate = GestureDelegate()
        let profileOriginalDelegate = GestureDelegate()
        homeGesture.delegate = homeOriginalDelegate
        profileGesture.delegate = profileOriginalDelegate

        let parent = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 780, height: 844))
        window.rootViewController = parent
        add(homeNavigation, to: parent, frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        add(profileNavigation, to: parent, frame: CGRect(x: 390, y: 0, width: 390, height: 844))
        window.makeKeyAndVisible()
        settle(window)

        let homeInstalledDelegate = try XCTUnwrap(homeGesture.delegate)
        let profileInstalledDelegate = try XCTUnwrap(profileGesture.delegate)
        XCTAssertFalse(homeInstalledDelegate === homeOriginalDelegate)
        XCTAssertFalse(profileInstalledDelegate === profileOriginalDelegate)
        XCTAssertFalse(homeInstalledDelegate === profileInstalledDelegate)

        homeState.revision += 1
        profileState.revision += 1
        settle(window)
        XCTAssertTrue(homeGesture.delegate === homeInstalledDelegate)
        XCTAssertTrue(profileGesture.delegate === profileInstalledDelegate)

        homeHost.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertTrue(homeGesture.delegate === homeOriginalDelegate)
        XCTAssertTrue(profileGesture.delegate === profileInstalledDelegate)

        profileHost.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertTrue(profileGesture.delegate === profileOriginalDelegate)
    }

    func testClipsGateSwitchesModesAndRestoresOwnedRecognizerState() throws {
        let state = ClipsGateRenderState(mode: .confirmation)
        let host = UIHostingController(rootView: AnyView(ClipsGateHarness(state: state)))
        let root = UIViewController()
        let navigation = UINavigationController(rootViewController: root)
        let gesture = try XCTUnwrap(navigation.interactivePopGestureRecognizer)
        gesture.isEnabled = false
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        settle(window)
        let baselineEdgeRecognizerCount = customEdgeRecognizers(
            in: navigation,
            excluding: gesture
        ).count
        navigation.pushViewController(host, animated: false)
        settle(window)

        XCTAssertFalse(gesture.isEnabled)
        XCTAssertEqual(
            customEdgeRecognizers(in: navigation, excluding: gesture).count,
            baselineEdgeRecognizerCount + 1
        )

        state.mode = .blocked
        settle(window)
        XCTAssertFalse(gesture.isEnabled)
        XCTAssertEqual(
            customEdgeRecognizers(in: navigation, excluding: gesture).count,
            baselineEdgeRecognizerCount
        )

        state.mode = .interactive
        settle(window)
        XCTAssertTrue(gesture.isEnabled)
        XCTAssertEqual(
            customEdgeRecognizers(in: navigation, excluding: gesture).count,
            baselineEdgeRecognizerCount
        )

        host.rootView = AnyView(Color.clear)
        settle(window)
        XCTAssertFalse(gesture.isEnabled)
        XCTAssertEqual(
            customEdgeRecognizers(in: navigation, excluding: gesture).count,
            baselineEdgeRecognizerCount
        )
    }

    func testClipsGateModeBlocksPresentationsAndConfirmsTaskWork() {
        XCTAssertEqual(ClipsNavigationPopMode.resolve(
            hasModel: false,
            hasTaskWork: false,
            hasBlockingPresentation: false
        ), .blocked)
        XCTAssertEqual(ClipsNavigationPopMode.resolve(
            hasModel: true,
            hasTaskWork: false,
            hasBlockingPresentation: true
        ), .blocked)
        XCTAssertEqual(ClipsNavigationPopMode.resolve(
            hasModel: true,
            hasTaskWork: true,
            hasBlockingPresentation: false
        ), .confirmation)
        XCTAssertEqual(ClipsNavigationPopMode.resolve(
            hasModel: true,
            hasTaskWork: false,
            hasBlockingPresentation: false
        ), .interactive)
    }

    private func add(
        _ child: UIViewController,
        to parent: UIViewController,
        frame: CGRect
    ) {
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.view.frame = frame
        child.didMove(toParent: parent)
    }

    private func makeInstallerHost() -> UIHostingController<AnyView> {
        UIHostingController(rootView: AnyView(Color.clear.interactiveSwipeBack()))
    }

    private func customEdgeRecognizers(
        in navigation: UINavigationController,
        excluding nativeRecognizer: UIGestureRecognizer
    ) -> [UIScreenEdgePanGestureRecognizer] {
        (navigation.view.gestureRecognizers ?? []).compactMap { recognizer in
            guard recognizer !== nativeRecognizer else { return nil }
            return recognizer as? UIScreenEdgePanGestureRecognizer
        }
    }

    private func settle(_ window: UIWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        window.layoutIfNeeded()
    }
}

@MainActor
@Observable
private final class ClipsGateRenderState {
    var mode: ClipsNavigationPopMode

    init(mode: ClipsNavigationPopMode) {
        self.mode = mode
    }
}

private struct ClipsGateHarness: View {
    @Bindable var state: ClipsGateRenderState

    var body: some View {
        Color.clear.background {
            NavigationPopGestureGate(mode: state.mode, onAttempt: {})
        }
    }
}

private final class GestureDelegate: NSObject, UIGestureRecognizerDelegate {}

@MainActor
private final class TransitioningNavigationController: UINavigationController {
    var transitionOverride: UIViewControllerTransitionCoordinator?

    override var transitionCoordinator: UIViewControllerTransitionCoordinator? {
        transitionOverride ?? super.transitionCoordinator
    }
}

@MainActor
private final class FakeTransitionCoordinator: NSObject, UIViewControllerTransitionCoordinator {
    let isAnimated = true
    let presentationStyle = UIModalPresentationStyle.none
    let initiallyInteractive = false
    let isInterruptible = false
    let isInteractive = false
    let isCancelled = false
    let transitionDuration: TimeInterval = 0.25
    let percentComplete: CGFloat = 0
    let completionVelocity: CGFloat = 0
    let completionCurve = UIView.AnimationCurve.easeInOut
    let containerView = UIView()
    let targetTransform = CGAffineTransform.identity

    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? {
        nil
    }

    func view(forKey key: UITransitionContextViewKey) -> UIView? {
        nil
    }

    func animate(
        alongsideTransition animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        true
    }

    func animateAlongsideTransition(
        in view: UIView?,
        animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        true
    }

    func notifyWhenInteractionEnds(
        _ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void
    ) {}

    func notifyWhenInteractionChanges(
        _ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void
    ) {}
}

private final class RenderState: ObservableObject {
    @Published var revision = 0
}

private struct Harness: View {
    @ObservedObject var state: RenderState

    var body: some View {
        Text("\(state.revision)")
            .interactiveSwipeBack()
    }
}
