import SwiftUI

@MainActor
final class LaunchPresentationGate: ObservableObject {
    typealias NextTurn = @MainActor () async -> Void

    @Published private(set) var isPresented = true

    private let nextTurn: NextTurn
    private var hasScheduledDismissal = false

    init(nextTurn: @escaping NextTurn = { await Task.yield() }) {
        self.nextTurn = nextTurn
    }

    func dismissAfterFirstFrame() async {
        guard !hasScheduledDismissal else { return }
        hasScheduledDismissal = true

        await nextTurn()

        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPresented = false
        }
    }
}
