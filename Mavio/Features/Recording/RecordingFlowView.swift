import SwiftUI

enum RecordingFlowViewAction {
    case closeGuide
    case skipGuide
    case advanceGuide
    case backGuide
}

struct RecordingFlowView: View {
    let flow: RecordingFlow
    let onAction: ((RecordingFlowViewAction) -> Void)?

    init(
        flow: RecordingFlow,
        onAction: ((RecordingFlowViewAction) -> Void)? = nil
    ) {
        self.flow = flow
        self.onAction = onAction
    }

    var body: some View {
        ZStack {
            Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)

            if flow.isContentVisible {
                routeContent
                    .id(contentIdentity)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: flow.isContentVisible)
        .animation(.easeInOut(duration: 0.2), value: contentIdentity)
    }

    @ViewBuilder
    private var routeContent: some View {
        switch flow.route {
        case let .guide(page):
            if let transition = flow.guideTransition {
                RecordingDirectionalGuideTransition(transition: transition) { page in
                    guideShell(page)
                }
            } else {
                guideShell(page)
            }
        case .camera(.initializing):
            ProgressView()
                .tint(.white)
        case .camera:
            Color.clear
        case .checking, .permissionAlert, .openingSettings, .awaitingSettings, .exiting, nil:
            EmptyView()
        }
    }

    private func guideShell(_ page: RecordingGuidePage) -> some View {
        VStack(spacing: 24) {
            HStack {
                Button("Close") {
                    perform(.closeGuide)
                }

                Spacer()

                if page != .reminders {
                    Button("Skip") {
                        perform(.skipGuide)
                    }
                }
            }

            Spacer()

            Text(page.title)
                .font(.headline)
                .foregroundStyle(.white)

            Spacer()

            HStack {
                if page != .tripod {
                    Button("Back") {
                        perform(.backGuide)
                    }
                }

                Spacer()

                Button(page == .reminders ? "Camera" : "Next") {
                    perform(.advanceGuide)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(32)
        .disabled(flow.isTransitioning)
    }

    private var contentIdentity: RecordingFlowContentIdentity {
        switch flow.route {
        case .guide:
            .guide
        case .camera:
            .camera
        default:
            .other
        }
    }

    private func perform(_ action: RecordingFlowViewAction) {
        if let onAction {
            onAction(action)
            return
        }

        Task { @MainActor in
            switch action {
            case .closeGuide:
                await flow.closeGuide()
            case .skipGuide:
                await flow.skipGuide()
            case .advanceGuide:
                await flow.advanceGuide()
            case .backGuide:
                await flow.backGuide()
            }
        }
    }
}

private enum RecordingFlowContentIdentity: Hashable {
    case guide
    case camera
    case other
}

private struct RecordingDirectionalGuideTransition<Content: View>: View {
    let transition: RecordingGuideTransition
    let content: (RecordingGuidePage) -> Content

    @State private var progress = 0.0

    init(
        transition: RecordingGuideTransition,
        @ViewBuilder content: @escaping (RecordingGuidePage) -> Content
    ) {
        self.transition = transition
        self.content = content
    }

    var body: some View {
        GeometryReader { geometry in
            let offsets = transition.horizontalOffsets(at: progress)
            ZStack {
                content(transition.fromPage)
                    .offset(x: geometry.size.width * CGFloat(offsets.outgoing))
                content(transition.toPage)
                    .offset(x: geometry.size.width * CGFloat(offsets.incoming))
            }
        }
        .clipped()
        .onAppear {
            withAnimation(.easeInOut(duration: transition.duration)) {
                progress = 1
            }
        }
    }
}

private extension RecordingGuidePage {
    var title: String {
        switch self {
        case .tripod: "Tripod Setup"
        case .height: "Height Guidelines"
        case .zoom: "Zoom Guidelines"
        case .reminders: "Reminders"
        }
    }
}
