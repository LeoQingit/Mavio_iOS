import SwiftUI
import UIKit

enum ClipsSection: Int {
    case clips
    case summary
}

enum ClipsLayer: Double {
    case content = 0
    case feedback = 10
    case fullScreenPlayer = 20
    case confirmation = 30
}

enum ClipsNavigationPopMode: Equatable {
    case interactive
    case confirmation
    case blocked

    static func resolve(
        hasModel: Bool,
        hasTaskWork: Bool,
        hasBlockingPresentation: Bool
    ) -> Self {
        guard hasModel, !hasBlockingPresentation else { return .blocked }
        return hasTaskWork ? .confirmation : .interactive
    }
}

struct ClipsSectionSelectionDecision: Equatable {
    let section: ClipsSection
    let pausesPlayback: Bool
    let dismissesSpeedMenu: Bool
}

enum ClipsSectionSelectionPolicy {
    static func decision(
        current: ClipsSection,
        target: ClipsSection,
        hasBlockingOverlay: Bool
    ) -> ClipsSectionSelectionDecision? {
        guard target != current,
              !hasBlockingOverlay else { return nil }

        let entersSummary = target == .summary
        return ClipsSectionSelectionDecision(
            section: target,
            pausesPlayback: entersSummary,
            dismissesSpeedMenu: entersSummary
        )
    }
}

struct ClipsView: View {
    let sessionID: UUID
    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow
    let noticeCoordinator: CreditsNoticeCoordinator?

    @State private var model: ClipsFeatureModel?
    @State private var selectedSection = ClipsSection.clips
    @Environment(\.scenePhase) private var scenePhase

    init(
        sessionID: UUID,
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        noticeCoordinator: CreditsNoticeCoordinator? = nil
    ) {
        self.sessionID = sessionID
        self.coordinator = coordinator
        self.flow = flow
        self.noticeCoordinator = noticeCoordinator
        if let paths = coordinator.pathsBySessionID[sessionID] {
            _model = State(initialValue: ClipsFeatureModel(
                sessionID: sessionID,
                coordinator: coordinator,
                paths: paths,
                onLeaveAfterStoppingAll: { flow.showHome() }
            ))
        }
    }

    var body: some View {
        Group {
            if let model {
                clipsExperience(model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ClipsPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(false)
        .background(NavigationPopGestureGate(
            mode: ClipsNavigationPopMode.resolve(
                hasModel: model != nil,
                hasTaskWork: model?.hasTaskWork ?? false,
                hasBlockingPresentation: model.map {
                    $0.overlayRequest != nil
                        || $0.isDeletionConfirmationBlocking
                        || $0.stopRequest != nil
                } ?? true
            ),
            onAttempt: { model?.attemptLeave() }
        ))
        .onAppear {
            requestOrientation(.portrait)
            noticeCoordinator?.setBlocker(
                .clipsPlayback,
                isBlocked: model?.overlayRequest != nil
            )
        }
        .onDisappear {
            noticeCoordinator?.setBlocker(.clipsPlayback, isBlocked: false)
            requestOrientation(.allButUpsideDown)
            guard let model else { return }
            model.prepareForDeparture()
            Task {
                await model.persistAndPause()
                model.stop()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model?.mainPlayer.pause(showControls: true)
            }
        }
        .onChange(of: model?.overlayRequest?.id) { _, requestID in
            noticeCoordinator?.setBlocker(
                .clipsPlayback,
                isBlocked: requestID != nil
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            model?.feedbackPresenter.setKeyboardVisible(true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            model?.feedbackPresenter.setKeyboardVisible(false)
        }
    }

    private func clipsExperience(_ model: ClipsFeatureModel) -> some View {
        GeometryReader { geometry in
            ZStack {
                page(model, geometry: geometry)
                    .overlayPreferenceValue(ClipsOverlayAnchorKey.self) { anchors in
                        speedMenuOverlay(model, anchors: anchors)
                    }
                    .blur(
                        radius: model.overlayRequest == nil && model.pendingDeletionRequest == nil
                            ? 0
                            : ClipDeleteConfirmationLayout.backgroundBlurRadius
                    )
                    .animation(.easeInOut(duration: 0.2), value: model.overlayRequest?.id)
                    .animation(
                        .easeInOut(duration: ClipDeleteConfirmationLayout.animationDuration),
                        value: model.pendingDeletionRequest?.id
                    )
                    .zIndex(ClipsLayer.content.rawValue)

                ClipsTaskFeedbackOverlay(
                    presenter: model.feedbackPresenter,
                    thumbnail: { taskItem in
                        ClipsTaskFeedbackThumbnail(item: taskItem)
                    },
                    onCloseActive: model.requestStopCurrent,
                    onRetryFailed: model.retryFailedTask,
                    onCloseFailed: model.abandonFailedTask
                )
                .zIndex(ClipsLayer.feedback.rawValue)

                if let request = model.overlayRequest, let session = model.session {
                    ZStack {
                        Color.black.opacity(0.45)
                            .ignoresSafeArea()
                            .allowsHitTesting(false)

                        FullScreenPlaybackView(
                            request: request,
                            session: session,
                            sourceURL: model.originalVideoURL,
                            onDismiss: model.dismissOverlay,
                            onFailure: model.handlePlaybackFailure
                        )
                    }
                    .transition(.opacity)
                    .zIndex(ClipsLayer.fullScreenPlayer.rawValue)
                }

                if let request = model.pendingDeletionRequest {
                    ZStack {
                        Color.black
                            .opacity(ClipDeleteConfirmationLayout.backdropOpacity)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .transition(.opacity)

                        ClipDeleteConfirmationView(
                            request: request,
                            onDelete: model.confirmPendingDeletion,
                            onCancel: model.cancelPendingDeletion
                        )
                        .transition(
                            .opacity.combined(
                                with: .scale(scale: ClipDeleteConfirmationLayout.initialScale)
                            )
                        )
                    }
                    .zIndex(ClipsLayer.confirmation.rawValue)
                }

                if let request = model.stopRequest {
                    ClipStopConfirmationView(
                        request: request,
                        onContinue: { model.continueCurrentTask(requestID: $0.id) },
                        onStop: { request in
                            Task {
                                await model.confirmStopRequest(requestID: request.id)
                            }
                        }
                    )
                    .zIndex(ClipsLayer.confirmation.rawValue)
                }

                if let alert = model.alert {
                    clipsDialog(alert, model: model)
                        .zIndex(ClipsLayer.confirmation.rawValue)
                }

            }
            .animation(.easeInOut(duration: 0.2), value: model.overlayRequest?.id)
            .animation(
                .easeInOut(duration: ClipDeleteConfirmationLayout.animationDuration),
                value: model.pendingDeletionRequest?.id
            )
        }
        .task { await model.start() }
    }

    private func speedMenuOverlay(
        _ model: ClipsFeatureModel,
        anchors: ClipsOverlayAnchors
    ) -> some View {
        GeometryReader { proxy in
            if let anchor = anchors.speedControl {
                let buttonFrame = proxy[anchor]
                let menuFrame = ClipsMetrics.speedMenuFrame(buttonFrame: buttonFrame)
                let segmentedFrame = anchors.segmentedControl.map { proxy[$0] }
                let excludedFrames = [buttonFrame, menuFrame] + [segmentedFrame].compactMap { $0 }

                ZStack(alignment: .topLeading) {
                    SpeedMenuDismissRecognizer(
                        isEnabled: model.isSpeedMenuVisible,
                        excludedFrames: excludedFrames
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            model.isSpeedMenuVisible = false
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if model.isSpeedMenuVisible {
                        PlaybackSpeedMenu(model: model)
                            .position(x: menuFrame.midX, y: menuFrame.midY)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: model.isSpeedMenuVisible)
            }
        }
    }

    private func page(_ model: ClipsFeatureModel, geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            navigationBar(model)

            Color.white.opacity(0.05)
                .frame(maxWidth: .infinity)
                .frame(height: 1)

            ZStack(alignment: .top) {
                clipsPage(model, geometry: geometry)
                    .opacity(selectedSection == .clips ? 1 : 0)
                    .allowsHitTesting(selectedSection == .clips)

                if let session = model.session {
                    ClipsSummaryView(session: session) {
                        select(.clips, model: model)
                    }
                    .opacity(selectedSection == .summary ? 1 : 0)
                    .allowsHitTesting(selectedSection == .summary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.2), value: selectedSection)
        }
        .allowsHitTesting(
            model.overlayRequest == nil
                && !model.isDeletionConfirmationBlocking
        )
    }

    private func clipsPage(_ model: ClipsFeatureModel, geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            summary(model)
                .padding(.top, 12)

            if let session = model.session {
                ClipsDistributionTrack(
                    ranges: session.keepRanges,
                    duration: session.originalDuration.cmTime
                )
                .padding(.horizontal, 24)
                .padding(.top, 9)

                legend(session)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)

                player(model, width: ClipsMetrics.playerWidth(containerWidth: geometry.size.width))
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .zIndex(model.isSpeedMenuVisible ? 10 : 0)
            }

            AllClipsToolbar(model: model)
                .padding(.top, 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    clipRows(model)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                        .padding(.bottom, geometry.safeAreaInsets.bottom + 24)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .simultaneousGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { _ in
                        if model.isSpeedMenuVisible {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                model.isSpeedMenuVisible = false
                            }
                        }
                    }
            )
        }
    }

    private func navigationBar(_ model: ClipsFeatureModel) -> some View {
        ZStack {
            ClipsSegmentedControl(selectedIndex: selectedSection.rawValue) { index in
                guard let section = ClipsSection(rawValue: index) else { return }
                select(section, model: model)
            }

            HStack {
                Button(action: model.attemptLeave) {
                    Image(MavioUI.Assets.iconNavBackNavigation)
                        .resizable()
                        .scaledToFit()
                        .frame(width: ClipsMetrics.backIconSize, height: ClipsMetrics.backIconSize)
                        .frame(width: ClipsMetrics.backButtonSize, height: ClipsMetrics.backButtonSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 12)
                Spacer()
            }
        }
        .frame(height: 54)
    }

    private func select(_ section: ClipsSection, model: ClipsFeatureModel) {
        guard let decision = ClipsSectionSelectionPolicy.decision(
            current: selectedSection,
            target: section,
            hasBlockingOverlay: model.overlayRequest != nil || model.isDeletionConfirmationBlocking
        ) else { return }

        if decision.pausesPlayback {
            model.mainPlayer.pause(showControls: true)
        }
        if decision.dismissesSpeedMenu {
            model.isSpeedMenuVisible = false
        }

        withAnimation(.easeInOut(duration: 0.2)) {
            selectedSection = decision.section
        }
    }

    private func summary(_ model: ClipsFeatureModel) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your clips")
                    .font(MavioUI.Typography.inter(14, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(height: 17)

                HStack(spacing: 0) {
                    let session = model.session
                    Text(ClipsFormatting.timestamp(session?.activeDuration.cmTime ?? .zero))
                    ClipsTimeDivider()
                    Text("-\(reviewReduction(session))% review time")
                }
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: 14)
            }
            .frame(height: 39)

            Spacer()

            Button(action: model.presentOriginal) {
                HStack(spacing: 4) {
                    Image(MavioUI.Assets.iconWatchOriginal)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                    Text("Watch original")
                        .font(MavioUI.Typography.inter(12))
                        .foregroundStyle(Color.white)
                        .frame(height: 16)
                }
                .frame(width: 125, height: 34)
                .background(ClipsPalette.segmented)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
    }

    private func legend(_ session: AnalysisSession) -> some View {
        HStack(spacing: 16) {
            legendItem(
                color: Color(red: 180 / 255, green: 211 / 255, blue: 56 / 255),
                text: "Active play: \(ClipsFormatting.roundedMinutes(session.activeDuration.cmTime))m"
            )
            legendItem(
                color: Color(red: 70 / 255, green: 70 / 255, blue: 70 / 255),
                text: "Dead time: \(ClipsFormatting.roundedMinutes(session.deadDuration.cmTime))m"
            )
            Spacer(minLength: 0)
        }
        .frame(height: 14)
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(text)
                .font(MavioUI.Typography.inter(11))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: 14)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func player(_ model: ClipsFeatureModel, width: CGFloat) -> some View {
        Group {
            if model.isMultiSelect {
                SelectionSummaryCard(model: model, width: width)
                    .transition(.opacity)
            } else {
                MainClipPlayerCard(model: model, width: width)
                    .transition(.opacity)
            }
        }
        .frame(height: ClipsMetrics.videoHeight(width: width) + 56)
        .animation(.easeInOut(duration: 0.2), value: model.isMultiSelect)
    }

    private func clipRows(_ model: ClipsFeatureModel) -> some View {
        let maximum = model.session?.maximumClipOrdinal ?? 0
        let width = ClipsMetrics.ordinalWidth(maximum: maximum)
        return VStack(spacing: 8) {
            ForEach(model.sourceOrderedClips) { clip in
                ClipRowView(clip: clip, model: model, ordinalWidth: width)
            }
        }
    }

    private func reviewReduction(_ session: AnalysisSession?) -> Int {
        guard let session else { return 0 }
        if session.clips.isEmpty, session.originalDuration.cmTime.seconds > 0 { return 100 }
        return ClipsFormatting.reviewReduction(
            original: session.originalDuration.cmTime,
            active: session.activeDuration.cmTime
        )
    }

    private func clipsDialog(_ alert: ClipsAlertKind, model: ClipsFeatureModel) -> MavioDialogView {
        switch alert {
        case .photosPermission:
            MavioDialogView(
                title: "Photos Access Required",
                message: "Allow photo library access in Settings to save clips.",
                primaryTitle: "Open Settings",
                onPrimary: {
                    model.openSettings()
                    model.alert = nil
                },
                secondaryTitle: "Cancel",
                onSecondary: { model.alert = nil }
            )
        case .unableToPlay:
            MavioDialogView(
                title: "Unable to Play Video",
                message: "The original video is unavailable.",
                primaryTitle: "OK",
                onPrimary: { model.alert = nil }
            )
        }
    }

    private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
    }
}

private struct ClipsTaskFeedbackThumbnail: View {
    let item: ClipTaskItem

    var body: some View {
        Group {
            if let url = item.thumbnailURL,
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(MavioUI.Assets.iconClipEmptyVideo)
                    .resizable()
                    .scaledToFit()
                    .padding(10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ClipsPalette.segmented)
    }
}

private struct SpeedMenuDismissRecognizer: UIViewRepresentable {
    let isEnabled: Bool
    let excludedFrames: [CGRect]
    let onDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.coordinator = context.coordinator
        context.coordinator.hostView = view
        return view
    }

    func updateUIView(_ view: HostView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.attach(to: view.window)
    }

    static func dismantleUIView(_ view: HostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class HostView: UIView {
        weak var coordinator: Coordinator?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            false
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SpeedMenuDismissRecognizer
        weak var hostView: UIView?
        private weak var installedWindow: UIWindow?
        private lazy var recognizer: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(didTap))
            recognizer.cancelsTouchesInView = true
            recognizer.delegate = self
            return recognizer
        }()

        init(parent: SpeedMenuDismissRecognizer) {
            self.parent = parent
        }

        func attach(to window: UIWindow?) {
            guard installedWindow !== window else { return }
            installedWindow?.removeGestureRecognizer(recognizer)
            installedWindow = window
            window?.addGestureRecognizer(recognizer)
        }

        func detach() {
            installedWindow?.removeGestureRecognizer(recognizer)
            installedWindow = nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            guard parent.isEnabled, let window = installedWindow, let hostView else { return false }
            let location = touch.location(in: window)
            let excluded = parent.excludedFrames.map { hostView.convert($0, to: window) }
            return !excluded.contains { frame in
                frame.contains(location)
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            parent.isEnabled && !(otherGestureRecognizer is UIPanGestureRecognizer)
        }

        @objc private func didTap() {
            parent.onDismiss()
        }
    }
}

struct NavigationPopGestureGate: UIViewControllerRepresentable {
    let mode: ClipsNavigationPopMode
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller(mode: mode, onAttempt: onAttempt)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.mode = mode
        controller.onAttempt = onAttempt
        controller.apply()
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: Void) {
        controller.detach()
    }

    final class Controller: UIViewController {
        var mode: ClipsNavigationPopMode
        var onAttempt: () -> Void
        private weak var installedInteractivePopRecognizer: UIGestureRecognizer?
        private weak var installedNavigationView: UIView?
        private var previousInteractivePopEnabled: Bool?
        private var appliedInteractivePopEnabled: Bool?
        private lazy var edgeRecognizer: UIScreenEdgePanGestureRecognizer = {
            let recognizer = UIScreenEdgePanGestureRecognizer(
                target: self,
                action: #selector(didAttemptPop(_:))
            )
            recognizer.edges = .left
            recognizer.cancelsTouchesInView = false
            return recognizer
        }()

        init(mode: ClipsNavigationPopMode, onAttempt: @escaping () -> Void) {
            self.mode = mode
            self.onAttempt = onAttempt
            super.init(nibName: nil, bundle: nil)
            view.isHidden = true
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        func apply() {
            guard let recognizer = navigationController?.interactivePopGestureRecognizer else {
                return
            }
            if installedInteractivePopRecognizer !== recognizer {
                detach()
                installedInteractivePopRecognizer = recognizer
                previousInteractivePopEnabled = recognizer.isEnabled
            }

            let enablesInteractivePop = mode == .interactive
            recognizer.isEnabled = enablesInteractivePop
            appliedInteractivePopEnabled = enablesInteractivePop

            guard mode == .confirmation else {
                detachEdgeRecognizer()
                return
            }
            guard let navigationView = navigationController?.view else { return }
            if installedNavigationView !== navigationView {
                detachEdgeRecognizer()
                navigationView.addGestureRecognizer(edgeRecognizer)
                installedNavigationView = navigationView
            }
            edgeRecognizer.isEnabled = true
        }

        func detach() {
            detachEdgeRecognizer()
            if let recognizer = installedInteractivePopRecognizer,
               let appliedInteractivePopEnabled,
               recognizer.isEnabled == appliedInteractivePopEnabled,
               let previousInteractivePopEnabled {
                recognizer.isEnabled = previousInteractivePopEnabled
            }
            installedInteractivePopRecognizer = nil
            previousInteractivePopEnabled = nil
            appliedInteractivePopEnabled = nil
        }

        private func detachEdgeRecognizer() {
            installedNavigationView?.removeGestureRecognizer(edgeRecognizer)
            installedNavigationView = nil
        }

        @objc private func didAttemptPop(_ recognizer: UIScreenEdgePanGestureRecognizer) {
            guard recognizer.state == .began, mode == .confirmation else { return }
            onAttempt()
        }
    }
}
