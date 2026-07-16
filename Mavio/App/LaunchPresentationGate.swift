import SwiftUI

@MainActor
final class LaunchPresentationGate: ObservableObject {
    @Published private(set) var isPresented = true

    private var hasScheduledDismissal = false

    func dismissAfterFirstFrame() async {
        guard !hasScheduledDismissal else { return }
        hasScheduledDismissal = true

        await Task.yield()

        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPresented = false
        }
    }
}
