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

private struct InteractiveSwipeBackInstaller: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Installer {
        Installer()
    }

    func updateUIViewController(_ installer: Installer, context: Context) {
        installer.install()
    }

    final class Installer: UIViewController, UIGestureRecognizerDelegate {
        init() {
            super.init(nibName: nil, bundle: nil)
            view.isHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            navigationController?.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
