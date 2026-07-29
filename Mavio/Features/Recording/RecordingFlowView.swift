import SwiftUI

enum RecordingFlowViewAction {
    case closeGuide
    case advanceGuide
    case backGuide
}

struct RecordingFlowView: View {
    let flow: RecordingFlow
    let cameraViewModel: CameraViewModel?
    let cameraHandlesScenePhase: Bool
    let guideTransitionProgressOverride: Double?
    let viewportOverride: RecordingGuideViewport?
    let onAction: (RecordingFlowViewAction) -> Void
    let onCameraOutput: (CameraNavigationOutput) -> Void

    @Environment(\.displayScale) private var displayScale

    init(
        flow: RecordingFlow,
        cameraViewModel: CameraViewModel? = nil,
        cameraHandlesScenePhase: Bool = true,
        guideTransitionProgressOverride: Double? = nil,
        viewportOverride: RecordingGuideViewport? = nil,
        onAction: @escaping (RecordingFlowViewAction) -> Void,
        onCameraOutput: @escaping (CameraNavigationOutput) -> Void = { _ in }
    ) {
        self.flow = flow
        self.cameraViewModel = cameraViewModel
        self.cameraHandlesScenePhase = cameraHandlesScenePhase
        self.guideTransitionProgressOverride = guideTransitionProgressOverride
        self.viewportOverride = viewportOverride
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
            let computedViewport = RecordingGuideViewport(
                size: physicalSize,
                safeArea: safeArea,
                displayScale: displayScale,
                landscapeOrientation: flow.lockedLandscape
            )
            let viewport = viewportOverride ?? computedViewport

            ZStack {
                Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)
                    .ignoresSafeArea()

                if flow.isContentVisible {
                    routeContent(in: viewport)
                        .id(contentIdentity)
                        .transition(.opacity)
                }
            }
            .environment(\.recordingGuideViewportOverride, viewport)
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: flow.isContentVisible)
        .animation(.easeInOut(duration: 0.2), value: contentIdentity)
    }

    @ViewBuilder
    private func routeContent(in viewport: RecordingGuideViewport) -> some View {
        switch flow.route {
        case let .guide(page):
            Group {
                if let transition = flow.guideTransition {
                    RecordingGuideCrossfadeTransition(
                        transition: transition,
                        progressOverride: guideTransitionProgressOverride,
                        viewport: viewport,
                        skipNextTime: flow.skipNextTime,
                        finalActionTitle: flow.guideFinalActionTitle,
                        onSkipNextTime: flow.setSkipNextTime,
                        onAction: perform,
                        onCompletion: {
                            flow.completeGuideTransition(id: transition.id)
                        }
                    )
                    .id(transition.id)
                } else {
                    guideShell(page)
                }
            }
            .statusBarHidden(false)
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
            skipNextTime: flow.skipNextTime,
            finalActionTitle: flow.guideFinalActionTitle,
            onSkipNextTime: flow.setSkipNextTime,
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

struct RecordingGuideCrossfadeTransition: View {
    let transition: RecordingGuideTransition
    let progressOverride: Double?
    let viewport: RecordingGuideViewport
    let skipNextTime: Bool
    let finalActionTitle: String
    let onSkipNextTime: (Bool) -> Void
    let onAction: (RecordingFlowViewAction) -> Void
    let onCompletion: () -> Void

    @State private var progress = 0.0

    var body: some View {
        let currentProgress = progressOverride ?? progress
        let opacities = transition.opacities(at: currentProgress)

        ZStack {
            RecordingGuidePageLayer(
                page: transition.fromPage,
                viewport: viewport,
                controlsEnabled: false,
                skipNextTime: skipNextTime,
                finalActionTitle: finalActionTitle,
                onSkipNextTime: onSkipNextTime,
                onAction: onAction
            )
            .opacity(opacities.outgoing)

            RecordingGuidePageLayer(
                page: transition.toPage,
                viewport: viewport,
                controlsEnabled: false,
                skipNextTime: skipNextTime,
                finalActionTitle: finalActionTitle,
                onSkipNextTime: onSkipNextTime,
                onAction: onAction
            )
            .opacity(opacities.incoming)

            RecordingGuideFixedChrome(
                fromPage: transition.fromPage,
                toPage: transition.toPage,
                progress: currentProgress,
                viewport: viewport,
                controlsEnabled: false,
                onClose: { onAction(.closeGuide) }
            )
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .background(Color.recordingGuide(hex: RecordingGuideLayout.designBackgroundHex))
        .allowsHitTesting(false)
        .ignoresSafeArea()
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
