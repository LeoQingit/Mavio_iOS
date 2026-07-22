import SwiftUI

struct UploadAnalysisView: View {
    enum Metrics {
        static let navigationHeight: CGFloat = 54
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 20
        static let backVisualLeading: CGFloat = 24
        static let horizontalPadding: CGFloat = 24
        static let sessionTopPadding: CGFloat = 16
        static let sessionHeight: CGFloat = 62
        static let sessionCornerRadius: CGFloat = 12
        static let progressTopPadding: CGFloat = 44
        static let progressSize: CGFloat = 210
        static let progressLineWidth: CGFloat = 12
        static let statsTopPadding: CGFloat = 45
        static let statsHeight: CGFloat = 82
        static let statsSpacing: CGFloat = 13
        static let statsCornerRadius: CGFloat = 12
        static let stagesTopPadding: CGFloat = 12
        static let stagesHeight: CGFloat = 212
        static let stagesCornerRadius: CGFloat = 12
        static let bottomPadding: CGFloat = 24
    }

    enum Copy {
        static let title = "Upload a video"
        static let recordedVideo = "Recorded video"
        static let preparingVideo = "Preparing video"
        static let ballHits = "BALL HITS"
        static let clips = "CLIPS"
        static let permissionTitle = "Photos Access Required"
        static let permissionMessage = "Allow photo library access in Settings to choose videos."
        static let permissionOpenSettings = "Open Settings"
        static let permissionCancel = "Cancel"
    }

    let sessionID: UUID
    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow
    @State private var isPermissionAlertVisible = false

    init(
        sessionID: UUID,
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow
    ) {
        self.sessionID = sessionID
        self.coordinator = coordinator
        self.flow = flow
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar

            if let session = coordinator.session(id: sessionID) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        AnalysisSessionCard(
                            session: session,
                            thumbnailURL: thumbnailURL(for: session),
                            thumbnailRevision: coordinator.thumbnailRevision(for: session.id),
                            onRetry: { retry(session: session) }
                        )
                        .frame(height: Metrics.sessionHeight)
                        .padding(.top, Metrics.sessionTopPadding)

                        AnalysisProgressRing(
                            fraction: session.overallFraction,
                            isComplete: session.state == .completed
                        )
                        .padding(.top, Metrics.progressTopPadding)

                        HStack(spacing: Metrics.statsSpacing) {
                            let counts = AnalysisProgressPresentation.reliableCounts(
                                phase: session.resolvedPhase,
                                hits: session.ballHitCount,
                                clips: session.clipCount
                            )
                            statCard(value: counts.hits, title: Copy.ballHits)
                            statCard(value: counts.clips, title: Copy.clips)
                        }
                        .padding(.top, Metrics.statsTopPadding)

                        AnalysisStageList(session: session)
                            .padding(.top, Metrics.stagesTopPadding)
                            .padding(.bottom, Metrics.bottomPadding)
                    }
                    .padding(.horizontal, Metrics.horizontalPadding)
                }
            } else {
                preparingPlaceholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MavioUI.Colors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if isPermissionAlertVisible {
                MavioDialogView(
                    title: Copy.permissionTitle,
                    message: Copy.permissionMessage,
                    primaryTitle: Copy.permissionOpenSettings,
                    onPrimary: {
                        isPermissionAlertVisible = false
                        permissionActions.perform(.openSettings)
                    },
                    secondaryTitle: Copy.permissionCancel,
                    onSecondary: {
                        isPermissionAlertVisible = false
                        permissionActions.perform(.cancel)
                    }
                )
            }
        }
    }

    private var permissionActions: UploadPermissionAlertActions {
        UploadPermissionAlertActions(sessionID: sessionID, coordinator: coordinator)
    }

    private var preparingPlaceholder: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    MavioUI.Colors.cardBackground
                        .frame(width: 68, height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Copy.recordedVideo)
                            .font(MavioUI.Typography.inter(15, weight: .medium))
                            .foregroundStyle(MavioUI.Colors.textPrimary)
                        Text("0:00  |  \(Copy.preparingVideo)")
                            .font(MavioUI.Typography.inter(12))
                            .foregroundStyle(MavioUI.Colors.textSecondary)
                    }
                    Spacer(minLength: 4)
                    AnalysisSessionSpinner()
                        .padding(.trailing, 16)
                }
                .padding(.leading, 6)
                .frame(height: Metrics.sessionHeight)
                .background {
                    RoundedRectangle(cornerRadius: Metrics.sessionCornerRadius)
                        .fill(MavioUI.Colors.cardBackground)
                }
                .padding(.top, Metrics.sessionTopPadding)

                AnalysisProgressRing(fraction: 0, isComplete: false)
                    .padding(.top, Metrics.progressTopPadding)

                HStack(spacing: Metrics.statsSpacing) {
                    statCard(value: 0, title: Copy.ballHits)
                    statCard(value: 0, title: Copy.clips)
                }
                .padding(.top, Metrics.statsTopPadding)

                AnalysisStageList(state: .active, phase: .preparingVideo)
                    .padding(.top, Metrics.stagesTopPadding)
                    .padding(.bottom, Metrics.bottomPadding)
            }
            .padding(.horizontal, Metrics.horizontalPadding)
        }
    }

    private var navigationBar: some View {
        ZStack {
            Text(Copy.title)
                .font(MavioUI.Typography.inter(20))
                .foregroundStyle(MavioUI.Colors.textPrimary)

            HStack {
                Button {
                    coordinator.leaveSession(sessionID, destination: .home)
                    flow.showHome()
                } label: {
                    Image(MavioUI.Assets.iconNavBackNavigation)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                        .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, Metrics.backVisualLeading - (Metrics.backButtonSize - Metrics.backIconSize) / 2)

                Spacer()
            }
        }
        .frame(height: Metrics.navigationHeight)
    }

    private func statCard(value: Int, title: String) -> some View {
        VStack(spacing: 8) {
            Text("\(value)")
                .font(MavioUI.Typography.sansation(24, weight: .bold))
                .foregroundStyle(MavioUI.Colors.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(MavioUI.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.statsHeight)
        .background {
            RoundedRectangle(cornerRadius: Metrics.statsCornerRadius)
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09))
        }
    }

    private func thumbnailURL(for session: AnalysisSession) -> URL? {
        guard let fileName = session.cardThumbnailFileName,
              let paths = coordinator.pathsBySessionID[session.id] else {
            return nil
        }
        return paths.thumbnails.appendingPathComponent(fileName)
    }

    private func retry(session: AnalysisSession) {
        guard session.state == .failed else { return }
        if AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
            sourceAvailability: session.resolvedSourceAvailability,
            authorization: coordinator.currentPhotoLibraryAuthorization()
        ) {
            isPermissionAlertVisible = true
            return
        }
        coordinator.retrySession(session.id)
    }

}

struct UploadPermissionAlertActions: View {
    enum Action {
        case cancel
        case openSettings
    }

    let sessionID: UUID
    let coordinator: AnalysisSessionCoordinator

    var body: some View {
        Button("Cancel", role: .cancel) {
            perform(.cancel)
        }
        Button("Open Settings") {
            perform(.openSettings)
        }
    }

    func perform(_ action: Action) {
        switch action {
        case .cancel:
            break
        case .openSettings:
            coordinator.openSettingsForRetry(sessionID)
        }
    }
}
