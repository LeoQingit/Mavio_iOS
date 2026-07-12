import SwiftUI

struct AnalysisStageList: View {
    static let height: CGFloat = 212

    private struct StageRow: Identifiable {
        let id: Int
        let title: String
        let packageTitle: String
        let icon: String
    }

    private static let rows = [
        StageRow(id: 0, title: "Preparing video", packageTitle: "Preparing video", icon: MavioUI.Assets.iconAnalysisStepPreparing),
        StageRow(id: 1, title: "Detecting ball hits", packageTitle: "Detecting ball hits", icon: MavioUI.Assets.iconAnalysisStepDetectingBallHits),
        StageRow(id: 2, title: "Creating clips", packageTitle: "Creating clips", icon: MavioUI.Assets.iconAnalysisStepCreatingClips),
        StageRow(id: 3, title: "Generating session summary", packageTitle: "Generating summary", icon: MavioUI.Assets.iconAnalysisStepGeneratingSummary),
        StageRow(id: 4, title: "Finalizing results", packageTitle: "Finalizing results", icon: MavioUI.Assets.iconAnalysisStepFinalizingResults)
    ]

    let session: AnalysisSession

    var body: some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                colors: [.white.opacity(0), .white, .white.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: 1, height: Self.height - 28)
            .opacity(0.14)
            .padding(.leading, 30)

            VStack(spacing: 0) {
                ForEach(Self.rows) { row in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color(red: 0.07, green: 0.07, blue: 0.09))
                                .frame(width: 28, height: 28)

                            Image(row.icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                        }

                        Text(row.title)
                            .font(MavioUI.Typography.inter(13))
                            .foregroundStyle(MavioUI.Colors.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        stageStatus(for: row)
                    }
                    .frame(height: Self.height / CGFloat(Self.rows.count))
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09))
        }
    }

    @ViewBuilder
    private func stageStatus(for row: StageRow) -> some View {
        if session.state == .completed || row.id < currentStageIndex {
            Image(MavioUI.Assets.iconAnalysisStepComplete)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
        } else if row.id == currentStageIndex && session.state == .analyzing {
            MiniAnalysisSpinner()
        } else {
            Circle()
                .stroke(MavioUI.Colors.textSecondary.opacity(0.35), lineWidth: 2)
                .frame(width: 18, height: 18)
        }
    }

    private var currentStageIndex: Int {
        Self.rows.first(where: { $0.packageTitle == session.stageName })?.id ?? 0
    }
}

struct MiniAnalysisSpinner: View {
    static let cycleDuration: TimeInterval = 1.4

    struct TrimBounds {
        let from: CGFloat
        let to: CGFloat
    }

    static func trimBounds(for cyclePhase: Double) -> TrimBounds {
        let phase = min(max(cyclePhase, 0), 1)
        if phase <= 0.5 {
            return TrimBounds(from: 0, to: CGFloat(phase * 2))
        }
        return TrimBounds(from: CGFloat((phase - 0.5) * 2), to: 1)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let cyclePhase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration
            let trim = Self.trimBounds(for: cyclePhase)

            ZStack {
                Circle()
                    .stroke(Color(red: 0.09, green: 0.09, blue: 0.14), lineWidth: 2)

                Circle()
                    .trim(from: trim.from, to: trim.to)
                    .stroke(
                        AngularGradient(
                            stops: [
                                .init(color: Color(red: 0.12, green: 1, blue: 0), location: 0.68),
                                .init(color: Color(red: 0.85, green: 1, blue: 0.24), location: 1)
                            ],
                            center: .center,
                            angle: .degrees(90)
                        ),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
            }
        }
        .frame(width: 18, height: 18)
    }
}
