import SwiftUI

struct AnalysisSessionCard: View {
    enum Metrics {
        static let spinnerSize: CGFloat = 16
        static let retryVisualSize: CGFloat = 16
        static let retryHitSize: CGFloat = 22
        static let retryOpacity = 0.5
        static let completionSize: CGFloat = 18
        static let transitionDuration = 0.2
    }

    let session: AnalysisSession
    let thumbnailURL: URL?
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            thumbnail
                .frame(width: 68, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .font(MavioUI.Typography.inter(15, weight: .medium))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text("\(Self.duration(session.originalDuration.cmTime.seconds))  |  \(statusCopy)")
                    .font(MavioUI.Typography.inter(12))
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: Metrics.transitionDuration), value: statusCopy)
            }

            Spacer(minLength: 4)

            statusVisual
                .padding(.trailing, 16)
                .transition(.opacity)
                .animation(.easeInOut(duration: Metrics.transitionDuration), value: session.state)
        }
        .padding(.leading, 6)
        .frame(height: 62)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.9))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let thumbnailURL {
            AsyncImage(url: thumbnailURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                MavioUI.Colors.cardBackground
            }
        } else {
            MavioUI.Colors.cardBackground
        }
    }

    private var statusCopy: String {
        AnalysisProgressPresentation.status(
            state: session.state,
            phase: session.resolvedPhase,
            failure: session.failureKind
        )
    }

    @ViewBuilder
    private var statusVisual: some View {
        switch session.state {
        case .active, .paused:
            AnalysisSessionSpinner()
        case .failed:
            Button(action: onRetry) {
                Image(MavioUI.Assets.iconRetry)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.retryVisualSize, height: Metrics.retryVisualSize)
                    .opacity(Metrics.retryOpacity)
                    .frame(width: Metrics.retryHitSize, height: Metrics.retryHitSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Retry analysis")
        case .completed:
            Image(MavioUI.Assets.iconAnalysisStepComplete)
                .resizable()
                .scaledToFit()
                .saturation(0)
                .opacity(0.75)
                .frame(width: Metrics.completionSize, height: Metrics.completionSize)
        }
    }

    private static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct AnalysisSessionSpinner: View {
    static let cycleDuration: TimeInterval = 1

    var body: some View {
        TimelineView(.animation) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration

            Image(MavioUI.Assets.iconAnalysisSpinner)
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(phase * 360))
        }
        .frame(width: AnalysisSessionCard.Metrics.spinnerSize, height: AnalysisSessionCard.Metrics.spinnerSize)
    }
}
