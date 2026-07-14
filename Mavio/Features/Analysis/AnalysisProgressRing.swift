import SwiftUI

struct AnalysisProgressRing: View {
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

    static func shouldShowProgressDot(for fraction: Double) -> Bool {
        fraction >= 0 && fraction <= 1
    }

    static func shouldShowProgressArc(for fraction: Double) -> Bool {
        min(max(fraction, 0), 1) > 0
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

            ZStack {
                Circle()
                    .stroke(Color(red: 0.09, green: 0.09, blue: 0.14), lineWidth: Self.lineWidth)

                if Self.shouldShowProgressArc(for: fraction) {
                    Circle()
                        .trim(from: 0, to: CGFloat(clampedFraction))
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

                if Self.shouldShowProgressDot(for: fraction) {
                    Circle()
                        .fill(.white)
                        .frame(width: Self.progressDotSize, height: Self.progressDotSize)
                        .offset(progressDotOffset(radius: centerlineRadius))
                }

                VStack(spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(AnalysisProgressPresentation.percent(fraction))")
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

    private var clampedFraction: Double {
        min(max(fraction, 0), 1)
    }

    private func progressDotOffset(radius: CGFloat) -> CGSize {
        let angle = (.pi / 2) + (2 * .pi * clampedFraction)
        return CGSize(
            width: radius * cos(angle),
            height: radius * sin(angle)
        )
    }
}
