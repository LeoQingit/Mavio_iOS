import SwiftUI

enum RecordingFlowViewAction {
    case closeGuide
    case skipGuide
    case advanceGuide
    case backGuide
}

struct RecordingFlowView: View {
    let flow: RecordingFlow
    let cameraViewModel: CameraViewModel?
    let cameraHandlesScenePhase: Bool
    let guideTransitionProgressOverride: Double?
    let onAction: (RecordingFlowViewAction) -> Void
    let onCameraOutput: (CameraNavigationOutput) -> Void

    @Environment(\.displayScale) private var displayScale

    init(
        flow: RecordingFlow,
        cameraViewModel: CameraViewModel? = nil,
        cameraHandlesScenePhase: Bool = true,
        guideTransitionProgressOverride: Double? = nil,
        onAction: @escaping (RecordingFlowViewAction) -> Void,
        onCameraOutput: @escaping (CameraNavigationOutput) -> Void = { _ in }
    ) {
        self.flow = flow
        self.cameraViewModel = cameraViewModel
        self.cameraHandlesScenePhase = cameraHandlesScenePhase
        self.guideTransitionProgressOverride = guideTransitionProgressOverride
        self.onAction = onAction
        self.onCameraOutput = onCameraOutput
    }

    var body: some View {
        GeometryReader { geometry in
            let safeArea = RecordingGuideSafeArea(
                top: geometry.safeAreaInsets.top,
                leading: geometry.safeAreaInsets.leading,
                bottom: geometry.safeAreaInsets.bottom,
                trailing: geometry.safeAreaInsets.trailing
            )
            let physicalSize = CGSize(
                width: geometry.size.width + safeArea.leading + safeArea.trailing,
                height: geometry.size.height + safeArea.top + safeArea.bottom
            )

            ZStack {
                Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)
                    .ignoresSafeArea()

                if flow.isContentVisible {
                    routeContent
                        .id(contentIdentity)
                        .transition(.opacity)
                }
            }
            .environment(\.recordingGuideViewportOverride, RecordingGuideViewport(
                size: physicalSize,
                safeArea: safeArea,
                displayScale: displayScale,
                landscapeOrientation: flow.lockedLandscape
            ))
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: flow.isContentVisible)
        .animation(.easeInOut(duration: 0.2), value: contentIdentity)
    }

    @ViewBuilder
    private var routeContent: some View {
        switch flow.route {
        case let .guide(page):
            if let transition = flow.guideTransition {
                RecordingDirectionalGuideTransition(
                    transition: transition,
                    progressOverride: guideTransitionProgressOverride,
                    onCompletion: {
                        flow.completeGuideTransition(id: transition.id)
                    }
                ) { page in
                    guideShell(page)
                }
                .id(transition.id)
            } else {
                guideShell(page)
            }
        case .camera:
            if let cameraViewModel {
                CameraView(
                    model: cameraViewModel,
                    handlesScenePhase: cameraHandlesScenePhase,
                    onOutput: onCameraOutput
                )
            } else if flow.route == .camera(.initializing) {
                AnalysisSessionSpinner()
                    .frame(width: CameraLayout.spinnerSize, height: CameraLayout.spinnerSize)
            } else {
                Color.clear
            }
        case .checking, .permissionAlert, .openingSettings, .awaitingSettings, .exiting, nil:
            EmptyView()
        }
    }

    private func guideShell(_ page: RecordingGuidePage) -> some View {
        RecordingGuideView(
            page: page,
            isTransitioning: flow.isTransitioning,
            onAction: perform
        )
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
        onAction(action)
    }
}

private enum RecordingFlowContentIdentity: Hashable {
    case guide
    case camera
    case other
}

struct RecordingDirectionalGuideTransition<Content: View>: View {
    let transition: RecordingGuideTransition
    let progressOverride: Double?
    let onCompletion: () -> Void
    let content: (RecordingGuidePage) -> Content

    @State private var progress = 0.0

    init(
        transition: RecordingGuideTransition,
        progressOverride: Double? = nil,
        onCompletion: @escaping () -> Void,
        @ViewBuilder content: @escaping (RecordingGuidePage) -> Content
    ) {
        self.transition = transition
        self.progressOverride = progressOverride
        self.onCompletion = onCompletion
        self.content = content
    }

    var body: some View {
        GeometryReader { geometry in
            let offsets = transition.horizontalOffsets(at: progressOverride ?? progress)
            ZStack {
                content(transition.fromPage)
                    .offset(x: geometry.size.width * CGFloat(offsets.outgoing))
                content(transition.toPage)
                    .offset(x: geometry.size.width * CGFloat(offsets.incoming))
            }
        }
        .clipped()
        .onAppear {
            guard progressOverride == nil else { return }
            withAnimation(.easeInOut(duration: transition.duration)) {
                progress = 1
            } completion: {
                onCompletion()
            }
        }
    }
}
