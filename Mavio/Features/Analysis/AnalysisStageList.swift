import SwiftUI

struct AnalysisStageList: View {
    static let height: CGFloat = 212
    static let warningSize: CGFloat = 18

    private struct StageRow: Identifiable {
        let id: Int
        let title: String
        let icon: String
        let completedIcon: String
    }

    private static let rows = [
        StageRow(
            id: 0,
            title: "Preparing video",
            icon: MavioUI.Assets.iconAnalysisStepPreparing,
            completedIcon: MavioUI.Assets.iconAnalysisStepPreparing
        ),
        StageRow(
            id: 1,
            title: "Detecting ball hits",
            icon: MavioUI.Assets.iconAnalysisStepDetectingBallHits,
            completedIcon: MavioUI.Assets.iconAnalysisStepDetectingBallHitsComplete
        ),
        StageRow(
            id: 2,
            title: "Creating clips",
            icon: MavioUI.Assets.iconAnalysisStepCreatingClips,
            completedIcon: MavioUI.Assets.iconAnalysisStepCreatingClipsComplete
        ),
        StageRow(
            id: 3,
            title: "Generating session summary",
            icon: MavioUI.Assets.iconAnalysisStepGeneratingSummary,
            completedIcon: MavioUI.Assets.iconAnalysisStepGeneratingSummaryComplete
        ),
        StageRow(
            id: 4,
            title: "Finalizing results",
            icon: MavioUI.Assets.iconAnalysisStepFinalizingResults,
            completedIcon: MavioUI.Assets.iconAnalysisStepFinalizingResultsComplete
        )
    ]

    private let states: [AnalysisProgressPresentation.StageState]

    init(session: AnalysisSession) {
        states = AnalysisProgressPresentation.stageStates(
            state: session.state,
            phase: session.resolvedPhase
        )
    }

    init(state: AnalysisSessionState, phase: AnalysisPhase) {
        states = AnalysisProgressPresentation.stageStates(state: state, phase: phase)
    }

    static func leadingIconName(
        at index: Int,
        for state: AnalysisProgressPresentation.StageState
    ) -> String {
        let row = rows[index]
        return state == .completed ? row.completedIcon : row.icon
    }

    static func leadingIconUsesTemplate(
        at index: Int,
        for state: AnalysisProgressPresentation.StageState
    ) -> Bool {
        index == 0 && state != .completed
    }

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
                    let state = states[row.id]
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color(red: 0.07, green: 0.07, blue: 0.09))
                                .frame(width: 28, height: 28)

                            Image(Self.leadingIconName(at: row.id, for: state))
                                .renderingMode(
                                    Self.leadingIconUsesTemplate(at: row.id, for: state)
                                        ? .template
                                        : .original
                                )
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(MavioUI.Colors.textSecondary)
                                .frame(width: 18, height: 18)
                                .opacity(state == .inactive ? 0.35 : 1)
                                .id(state)
                                .transition(.opacity)
                                .animation(
                                    .easeInOut(duration: AnalysisSessionCard.Metrics.transitionDuration),
                                    value: state
                                )
                        }

                        Text(row.title)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                            .foregroundStyle(
                                state == .inactive
                                    ? MavioUI.Colors.textSecondary
                                    : MavioUI.Colors.textPrimary
                            )
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        stageStatus(for: state)
                            .id(state)
                            .transition(.opacity)
                            .animation(
                                .easeInOut(duration: AnalysisSessionCard.Metrics.transitionDuration),
                                value: state
                            )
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
    private func stageStatus(for state: AnalysisProgressPresentation.StageState) -> some View {
        switch state {
        case .completed:
            Image(MavioUI.Assets.iconAnalysisStepComplete)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
        case .loading:
            MiniAnalysisSpinner()
        case .failed:
            Image(MavioUI.Assets.iconAnalysisWarning)
                .resizable()
                .scaledToFit()
                .frame(width: Self.warningSize, height: Self.warningSize)
                .accessibilityHidden(true)
        case .inactive:
            Circle()
                .stroke(MavioUI.Colors.textSecondary.opacity(0.35), lineWidth: 2)
                .frame(width: 18, height: 18)
        }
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
