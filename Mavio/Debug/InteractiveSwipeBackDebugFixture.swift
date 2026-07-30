#if DEBUG
import SwiftUI

struct InteractiveSwipeBackDebugFixtureConfiguration: Equatable, Sendable {
    let initialDepth: Int

    init?(arguments: [String]) {
        guard arguments.contains("--interactive-swipe-back-fixture") else { return nil }

        if let flag = arguments.firstIndex(of: "--interactive-swipe-back-depth"),
           arguments.indices.contains(flag + 1),
           let depth = Int(arguments[flag + 1]) {
            initialDepth = min(max(depth, 1), 3)
        } else {
            initialDepth = 3
        }
    }
}

struct InteractiveSwipeBackDebugFixtureView: View {
    let configuration: InteractiveSwipeBackDebugFixtureConfiguration

    @State private var path: [Int] = []
    @State private var completedPopCount = 0
    @State private var hasSeededPath = false

    var body: some View {
        NavigationStack(path: $path) {
            page(level: 1)
                .navigationDestination(for: Int.self) { level in
                    page(level: level)
                }
                .interactiveSwipeBack()
        }
        .task {
            guard !hasSeededPath else { return }
            hasSeededPath = true
            path = configuration.initialDepth > 1
                ? Array(2...configuration.initialDepth)
                : []
        }
        .onChange(of: path.count) { oldCount, newCount in
            if newCount < oldCount {
                completedPopCount += oldCount - newCount
            }
        }
    }

    private func page(level: Int) -> some View {
        ZStack {
            Color(red: 0.05 * Double(level), green: 0.12, blue: 0.18)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Text("Level \(level)")
                    .font(.largeTitle)
                stateText("\(path.count + 1)", identifier: "interactive-swipe-back-depth")
                stateText(
                    "\(completedPopCount)",
                    identifier: "interactive-swipe-back-completed-pop-count"
                )
            }
            .foregroundStyle(.white)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func stateText(_ value: String, identifier: String) -> some View {
        Text(value)
            .accessibilityLabel(value)
            .accessibilityIdentifier(identifier)
    }
}
#endif
