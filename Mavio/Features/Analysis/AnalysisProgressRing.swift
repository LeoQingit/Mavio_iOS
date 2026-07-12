import SwiftUI

struct AnalysisProgressRing: View {
    static let size: CGFloat = 210
    static let lineWidth: CGFloat = 12

    let fraction: Double
    let isComplete: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(red: 0.09, green: 0.09, blue: 0.14), lineWidth: Self.lineWidth)

            Circle()
                .trim(from: 0, to: max(CGFloat(fraction), 0.001))
                .stroke(
                    AngularGradient(
                        stops: [
                            .init(color: Color(red: 0.12, green: 1, blue: 0), location: 0.68),
                            .init(color: Color(red: 0.85, green: 1, blue: 0.24), location: 1)
                        ],
                        center: .center,
                        angle: .degrees(90)
                    ),
                    style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(90))

            if fraction > 0 && fraction < 1 {
                Circle()
                    .fill(.white)
                    .frame(width: 8, height: 8)
                    .offset(progressDotOffset)
            }

            VStack(spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(Int((fraction * 100).rounded()))")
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
        .frame(width: Self.size, height: Self.size)
    }

    private var progressDotOffset: CGSize {
        let radius = (Self.size - Self.lineWidth) / 2
        let angle = (.pi / 2) + (2 * .pi * fraction)
        return CGSize(
            width: radius * cos(angle),
            height: radius * sin(angle)
        )
    }
}
