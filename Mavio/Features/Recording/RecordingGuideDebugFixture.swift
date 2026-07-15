#if DEBUG
import SwiftUI
import UIKit

struct RecordingGuideDebugFixtureConfiguration: Equatable, Sendable {
    let page: RecordingGuidePage
    let canvas: CGSize
    let orientation: RecordingLandscapeOrientation

    init?(arguments: [String]) {
        guard arguments.contains("--recording-guide-fixture"),
              let pageName = Self.value(after: "--recording-guide-page", in: arguments),
              let page = RecordingGuidePage.allCases.first(where: {
                  String(describing: $0) == pageName
              }),
              let canvasName = Self.value(after: "--recording-guide-canvas", in: arguments),
              let canvas = Self.canvas(named: canvasName),
              let orientationName = Self.value(
                  after: "--recording-guide-orientation",
                  in: arguments
              ),
              let orientation = Self.orientation(named: orientationName) else {
            return nil
        }

        self.page = page
        self.canvas = canvas
        self.orientation = orientation
    }

    var screenshotName: String {
        let orientationName = switch orientation {
        case .landscapeLeft: "landscape-left"
        case .landscapeRight: "landscape-right"
        }
        return "guide-\(page)-\(orientationName)-\(Int(canvas.width))x\(Int(canvas.height)).png"
    }

    func matches(
        currentOrientation: RecordingLandscapeOrientation?,
        canvas currentCanvas: CGSize
    ) -> Bool {
        currentOrientation == orientation && currentCanvas == canvas
    }

    func isReady(
        route: RecordingRoute?,
        isContentVisible: Bool,
        hasTransition: Bool
    ) -> Bool {
        route == .guide(page) && isContentVisible && !hasTransition
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag) else { return nil }
        let valueIndex = arguments.index(after: index)
        guard arguments.indices.contains(valueIndex) else { return nil }
        return arguments[valueIndex]
    }

    private static func canvas(named name: String) -> CGSize? {
        switch name {
        case "812x375": RecordingGuideLayout.referenceCanvas
        case "667x375": RecordingGuideLayout.compactCanvas
        default: nil
        }
    }

    private static func orientation(named name: String) -> RecordingLandscapeOrientation? {
        switch name {
        case "landscapeLeft": .landscapeLeft
        case "landscapeRight": .landscapeRight
        default: nil
        }
    }
}

@MainActor
struct RecordingGuideDebugFixtureView: View {
    let configuration: RecordingGuideDebugFixtureConfiguration

    @State private var flow: RecordingFlow

    init(configuration: RecordingGuideDebugFixtureConfiguration) {
        self.configuration = configuration
        let flow = RecordingFlow(
            userIDProvider: { "recording-guide-fixture" },
            gateFactory: { _ in RecordingGuideDebugFixtureGate() },
            guideMarker: RecordingGuideDebugFixtureMarker(),
            orientationController: RecordingOrientationController(),
            sleeper: RecordingGuideDebugFixtureSleeper()
        )
        flow.recordRecentLandscape(configuration.orientation)
        _flow = State(initialValue: flow)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.recordingGuide(hex: RecordingGuideLayout.backgroundHex)

                if configuration.matches(
                    currentOrientation: currentLandscapeOrientation,
                    canvas: geometry.size
                ) {
                    RecordingFlowView(flow: flow, onAction: { _ in })
                        .modifier(RecordingGuideFixtureReadyAccessibility(
                            isReady: configuration.isReady(
                                route: flow.route,
                                isContentVisible: flow.isContentVisible,
                                hasTransition: flow.guideTransition != nil
                            ),
                            value: configuration.screenshotName
                        ))
                }
            }
        }
        .ignoresSafeArea()
        .task {
            await prepareRequestedPage()
        }
    }

    private var currentLandscapeOrientation: RecordingLandscapeOrientation? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let orientation = scenes.first(where: { $0.activationState == .foregroundActive })?
            .interfaceOrientation ?? scenes.first?.interfaceOrientation
        else { return nil }
        switch orientation {
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        default: return nil
        }
    }

    private func prepareRequestedPage() async {
        guard flow.route == nil else { return }
        await flow.start(source: .profile)
        guard flow.lockedLandscape == configuration.orientation else {
            assertionFailure("Recording Guide fixture locked the wrong landscape direction")
            return
        }

        for _ in 0..<configuration.page.rawValue {
            await flow.advanceGuide()
            guard let transition = flow.guideTransition else {
                assertionFailure("Recording Guide fixture could not reach requested page")
                return
            }
            flow.completeGuideTransition(id: transition.id)
        }

        assert(flow.route == .guide(configuration.page))
    }
}

private struct RecordingGuideFixtureReadyAccessibility: ViewModifier {
    let isReady: Bool
    let value: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if isReady {
            content
                .accessibilityIdentifier("recording-guide-fixture-ready")
                .accessibilityValue(value)
        } else {
            content
        }
    }
}

private struct RecordingGuideDebugFixtureGate: RecordingEntryGating {
    func begin() async -> RecordingEntryDecision? { .showGuide }
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {}
    func resumeAfterSettings() async -> RecordingEntryDecision? { .showGuide }
}

private actor RecordingGuideDebugFixtureMarker: RecordingGuideMarking {
    func markSeen(userID: String) async {}
}

private struct RecordingGuideDebugFixtureSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws {}
}
#endif
