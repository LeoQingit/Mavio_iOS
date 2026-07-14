import Photos
import Observation
import SwiftUI
import UIKit

struct UploadAnalysisView: View {
    struct Interactions {
        let authorization: () -> PhotoLibraryAuthorization
        let retrySession: (UUID) -> Void
        let openSettings: (UUID) -> Void
    }

    struct PermissionAlertAction: Identifiable {
        enum ID: Hashable {
            case cancel, openSettings
        }

        let id: ID
        let title: String
        let role: ButtonRole?
        let perform: () -> Void
    }

    @MainActor
    @Observable
    final class RetryController {
        private let interactions: Interactions
        private var permissionSession: AnalysisSession?
        private(set) var isPermissionAlertVisible = false

        init(interactions: Interactions) {
            self.interactions = interactions
        }

        func retry(session: AnalysisSession) {
            guard session.state == .failed else { return }
            if AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: session.resolvedSourceAvailability,
                authorization: interactions.authorization()
            ) {
                permissionSession = session
                isPermissionAlertVisible = true
                return
            }
            interactions.retrySession(session.id)
        }

        func cancel() {
            permissionSession = nil
            isPermissionAlertVisible = false
        }

        func openSettings() {
            guard let session = permissionSession else { return }
            interactions.openSettings(session.id)
            cancel()
        }

        var permissionAlertActions: [PermissionAlertAction] {
            [
                PermissionAlertAction(
                    id: .cancel,
                    title: "Cancel",
                    role: .cancel,
                    perform: cancel
                ),
                PermissionAlertAction(
                    id: .openSettings,
                    title: "Open Settings",
                    role: nil,
                    perform: openSettings
                )
            ]
        }
    }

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
        static let ballHits = "BALL HITS"
        static let clips = "CLIPS"
    }

    let sessionID: UUID
    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow
    @State private var retryController: RetryController

    init(
        sessionID: UUID,
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        retryController: RetryController? = nil
    ) {
        self.sessionID = sessionID
        self.coordinator = coordinator
        self.flow = flow
        _retryController = State(initialValue: retryController ?? RetryController(
            interactions: Interactions(
                authorization: {
                    PhotoLibraryAuthorization(PHPhotoLibrary.authorizationStatus(for: .readWrite))
                },
                retrySession: coordinator.retrySession,
                openSettings: coordinator.openSettingsForRetry
            )
        ))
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
                            onRetry: { retryController.retry(session: session) }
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
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MavioUI.Colors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert("Photos Access Required", isPresented: permissionBinding) {
            ForEach(retryController.permissionAlertActions) { action in
                Button(action.title, role: action.role, action: action.perform)
            }
        } message: {
            Text("Allow photo library access in Settings to choose videos.")
        }
    }

    private var navigationBar: some View {
        ZStack {
            Text(Copy.title)
                .font(MavioUI.Typography.inter(20))
                .foregroundStyle(MavioUI.Colors.textPrimary)

            HStack {
                Button {
                    flow.showHome()
                } label: {
                    Image(MavioUI.Assets.iconNavBack)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                        .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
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
                .font(MavioUI.Typography.inter(12))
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

    private var permissionBinding: Binding<Bool> {
        Binding(
            get: { retryController.isPermissionAlertVisible },
            set: { if !$0 { retryController.cancel() } }
        )
    }
}

extension AnalysisSessionCoordinator {
    func openSettingsForRetry(_ sessionID: UUID) {
        guard let session = session(id: sessionID),
              session.state == .failed,
              session.resolvedSourceAvailability == .photoAsset,
              let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(settingsURL)
    }
}
