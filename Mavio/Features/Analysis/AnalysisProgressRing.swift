import SwiftUI

struct AnalysisProgressRing: View {
    struct RenderedProgress: Equatable {
        let fraction: Double
        let percent: Int
        let showsArc: Bool
        let showsDot: Bool
    }

    static let size: CGFloat = 210
    static let lineWidth: CGFloat = 12
    static let progressDotSize: CGFloat = 10
    static let gradientStopLocations: [CGFloat] = [0, 0.5, 1]

    static var progressDotOrbitRadius: CGFloat {
        progressCenterlineRadius(for: size)
    }

    static func progressCenterlineRadius(for diameter: CGFloat) -> CGFloat {
        max((diameter - lineWidth) / 2, 0)
    }

    static func renderedProgress(for fraction: Double) -> RenderedProgress {
        let clampedFraction = min(max(fraction, 0), 1)
        return RenderedProgress(
            fraction: clampedFraction,
            percent: Int((clampedFraction * 100).rounded(.down)),
            showsArc: clampedFraction > 0,
            showsDot: true
        )
    }

    static func shouldShowProgressDot(for fraction: Double) -> Bool {
        renderedProgress(for: fraction).showsDot
    }

    static func shouldShowProgressArc(for fraction: Double) -> Bool {
        renderedProgress(for: fraction).showsArc
    }

    private static let gradientLime = Color(
        red: 216 / 255,
        green: 255 / 255,
        blue: 61 / 255
    )
    private static let gradientGreen = Color(
        red: 30 / 255,
        green: 255 / 255,
        blue: 0
    )

    let fraction: Double
    let isComplete: Bool

    var body: some View {
        GeometryReader { geometry in
            let diameter = min(geometry.size.width, geometry.size.height)
            let centerlineRadius = Self.progressCenterlineRadius(for: diameter)
            let progress = Self.renderedProgress(for: fraction)

            ZStack {
                Circle()
                    .stroke(Color(red: 0.09, green: 0.09, blue: 0.14), lineWidth: Self.lineWidth)

                if progress.showsArc {
                    Circle()
                        .trim(from: 0, to: CGFloat(progress.fraction))
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(stops: [
                                    .init(color: Self.gradientLime, location: Self.gradientStopLocations[0]),
                                    .init(color: Self.gradientGreen, location: Self.gradientStopLocations[1]),
                                    .init(color: Self.gradientLime, location: Self.gradientStopLocations[2])
                                ]),
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(360)
                            ),
                            style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))
                }

                if progress.showsDot {
                    Circle()
                        .fill(.white)
                        .frame(width: Self.progressDotSize, height: Self.progressDotSize)
                        .offset(progressDotOffset(radius: centerlineRadius, fraction: progress.fraction))
                }

                VStack(spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(progress.percent)")
                            .font(MavioUI.Typography.sansation(48, weight: .bold))
                            .foregroundStyle(MavioUI.Colors.textPrimary)
                            .frame(height: 54)

                        Text("%")
                            .font(MavioUI.Typography.inter(16))
                            .foregroundStyle(MavioUI.Colors.textSecondary)
                            .frame(height: 22)
                    }

                    Text(isComplete ? "COMPLETE" : "ANALYZING")
                        .font(MavioUI.Typography.inter(14))
                        .foregroundStyle(MavioUI.Colors.textSecondary)
                        .frame(height: 17)
                        .padding(.top, 6)
                }
            }
            .frame(width: diameter, height: diameter)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: Self.size)
    }

    private func progressDotOffset(radius: CGFloat, fraction: Double) -> CGSize {
        let angle = (.pi / 2) + (2 * .pi * fraction)
        return CGSize(
            width: radius * cos(angle),
            height: radius * sin(angle)
        )
    }
}
