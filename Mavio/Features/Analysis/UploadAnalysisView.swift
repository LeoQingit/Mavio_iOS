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
        static let ballHits = "BALL HITS"
        static let clips = "CLIPS"
    }

    let sessionID: UUID
    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow

    @State private var isFailureAlertVisible = false

    var body: some View {
        VStack(spacing: 0) {
            navigationBar

            if let session = coordinator.session(id: sessionID) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        AnalysisSessionCard(
                            session: session,
                            thumbnailURL: thumbnailURL(for: session)
                        )
                        .frame(height: Metrics.sessionHeight)
                        .padding(.top, Metrics.sessionTopPadding)

                        AnalysisProgressRing(
                            fraction: session.overallFraction,
                            isComplete: session.state == .completed
                        )
                        .padding(.top, Metrics.progressTopPadding)

                        HStack(spacing: Metrics.statsSpacing) {
                            statCard(value: session.ballHitCount, title: Copy.ballHits)
                            statCard(value: session.clipCount, title: Copy.clips)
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
        .task {
            if let session = coordinator.session(id: sessionID),
               session.state == .preparing || session.state == .analyzing {
                coordinator.resumeAnalysis(sessionID: sessionID)
            }
        }
        .onChange(of: coordinator.session(id: sessionID)?.state) { _, state in
            isFailureAlertVisible = state == .failed
        }
        .alert("Analysis Failed", isPresented: $isFailureAlertVisible) {
            Button("Retry") {
                coordinator.resumeAnalysis(sessionID: sessionID)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(coordinator.session(id: sessionID)?.errorMessage ?? "Unable to analyze this video.")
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
}
