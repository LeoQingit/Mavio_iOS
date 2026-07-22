import SwiftUI
import UIKit

extension View {
    /// Restores the interactive "swipe from the left edge to go back" gesture on
    /// pushed screens whose navigation bar / back button is hidden.
    ///
    /// Hiding the bar (`.toolbar(.hidden, for: .navigationBar)` /
    /// `.navigationBarBackButtonHidden(true)`) makes UIKit's
    /// `interactivePopGestureRecognizer` refuse to begin, because its default delegate
    /// requires a visible back button. This installs a permissive delegate that allows
    /// the swipe whenever the stack has a page to pop.
    ///
    /// Apply once on the **root content** of a `NavigationStack`: the delegate lives on
    /// the shared `UINavigationController`, so every page pushed onto that stack gains
    /// the gesture. It only adjusts the gesture's delegate — never its `isEnabled` — so
    /// screens that deliberately intercept the pop (e.g. a confirmation prompt) keep
    /// full control of it.
    func interactiveSwipeBack() -> some View {
        background { InteractiveSwipeBackInstaller() }
    }
}

enum InteractiveSwipeBackWindowSelection {
    struct Candidate {
        let sceneID: String
        let window: UIWindow
        let isForegroundActive: Bool
        let isKeyWindow: Bool
    }

    static func select(from candidates: [Candidate]) -> UIWindow? {
        guard Set(candidates.map(\.sceneID)).count == 1 else { return nil }
        let eligible = candidates.filter { $0.isForegroundActive && $0.isKeyWindow }
        return eligible.count == 1 ? eligible[0].window : nil
    }
}

enum InteractiveSwipeBackBeginDecision {
    static func shouldBegin(stackDepth: Int, isTransitioning: Bool) -> Bool {
        stackDepth > 1 && !isTransitioning
    }
}

private struct InteractiveSwipeBackInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> Installer {
        Installer()
    }

    func updateUIView(_ installer: Installer, context: Context) {
        DispatchQueue.main.async { [weak installer] in
            guard installer?.superview != nil else { return }
            installer?.attach()
        }
    }

    static func dismantleUIView(_ installer: Installer, coordinator: Void) {
        installer.detach()
    }

    final class Installer: UIView, UIGestureRecognizerDelegate {
        private weak var installedNavigationController: UINavigationController?
        private weak var installedGestureRecognizer: UIGestureRecognizer?
        private weak var previousDelegate: UIGestureRecognizerDelegate?
        private var sceneActivationObserver: NSObjectProtocol?

        override init(frame: CGRect) {
            super.init(frame: frame)
            sceneActivationObserver = NotificationCenter.default.addObserver(
                forName: UIScene.didActivateNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard self?.superview != nil else { return }
                self?.attach()
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        deinit {
            if let sceneActivationObserver {
                NotificationCenter.default.removeObserver(sceneActivationObserver)
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                attach()
            }
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            false
        }

        func attach() {
            guard let navigationController = enclosingNavigationController(),
                  let gestureRecognizer = navigationController.interactivePopGestureRecognizer
            else { return }
            guard installedGestureRecognizer !== gestureRecognizer
                    || gestureRecognizer.delegate !== self
            else { return }

            detach()
            previousDelegate = gestureRecognizer.delegate
            gestureRecognizer.delegate = self
            installedNavigationController = navigationController
            installedGestureRecognizer = gestureRecognizer
        }

        func detach() {
            if installedGestureRecognizer?.delegate === self {
                installedGestureRecognizer?.delegate = previousDelegate
            } else if let newerOwner = installedGestureRecognizer?.delegate as? Installer {
                newerOwner.replacePreviousOwner(self, with: previousDelegate)
            }
            installedGestureRecognizer = nil
            installedNavigationController = nil
            previousDelegate = nil
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController = installedNavigationController else { return false }
            return InteractiveSwipeBackBeginDecision.shouldBegin(
                stackDepth: navigationController.viewControllers.count,
                isTransitioning: navigationController.transitionCoordinator != nil
            )
        }

        private func enclosingNavigationController() -> UINavigationController? {
            var responder: UIResponder? = self
            while let current = responder {
                if let navigationController = current as? UINavigationController {
                    return navigationController
                }
                responder = current.next
            }

            let candidates = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { scene in
                    scene.windows.map {
                        InteractiveSwipeBackWindowSelection.Candidate(
                            sceneID: scene.session.persistentIdentifier,
                            window: $0,
                            isForegroundActive: scene.activationState == .foregroundActive,
                            isKeyWindow: $0.isKeyWindow
                        )
                    }
                }
            let activeWindow = window
                ?? InteractiveSwipeBackWindowSelection.select(from: candidates)
            let navigationControllers = navigationControllers(
                in: activeWindow?.rootViewController
            )
            return navigationControllers.count == 1 ? navigationControllers[0] : nil
        }

        private func navigationControllers(
            in viewController: UIViewController?
        ) -> [UINavigationController] {
            guard let viewController else { return [] }
            let current = (viewController as? UINavigationController).map { [$0] } ?? []
            let presented = navigationControllers(in: viewController.presentedViewController)
            let children = viewController.children.flatMap {
                self.navigationControllers(in: $0)
            }
            return current + presented + children
        }

        private func replacePreviousOwner(
            _ owner: Installer,
            with delegate: UIGestureRecognizerDelegate?
        ) {
            if previousDelegate === owner {
                previousDelegate = delegate
            } else if let previousOwner = previousDelegate as? Installer {
                previousOwner.replacePreviousOwner(owner, with: delegate)
            }
        }
    }
}
