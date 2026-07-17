import SwiftUI

@MainActor
final class LaunchPresentationGate: ObservableObject {
    typealias NextTurn = @MainActor () async -> Void
    typealias MinimumDisplayWait = @MainActor () async -> Void

    @Published private(set) var isPresented = true

    private let nextTurn: NextTurn
    private let minimumDisplayWait: MinimumDisplayWait
    private var dismissalTask: Task<Void, Never>?

    init(
        nextTurn: @escaping NextTurn = { await Task.yield() },
        minimumDisplayWait: @escaping MinimumDisplayWait = {
            try? await Task.sleep(for: .milliseconds(600))
        }
    ) {
        self.nextTurn = nextTurn
        self.minimumDisplayWait = minimumDisplayWait
    }

    func dismissAfterFirstFrame() async {
        guard dismissalTask == nil else { return }

        let task = Task { @MainActor in
            async let firstFrameReady: Void = nextTurn()
            async let minimumDisplayElapsed: Void = minimumDisplayWait()
            _ = await (firstFrameReady, minimumDisplayElapsed)

            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isPresented = false
            }
        }
        dismissalTask = task
        await task.value
    }
}
