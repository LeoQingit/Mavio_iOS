import SwiftUI
import UIKit

struct SummaryRatioRingGeometry {
    static let outerDiameter: CGFloat = 132
    static let lineWidth: CGFloat = 17
    static let centerlineDiameter: CGFloat = 115
    static let dotDiameter: CGFloat = 15
    static let strokeInset: CGFloat = 8.5
    static let dotCenterRadius: CGFloat = 57.5
    static let startRotationDegrees: Double = 90

    static func arcFraction(fraction: Double) -> CGFloat {
        CGFloat(min(max(fraction, 0), 1))
    }

    static func showsDot(fraction: Double) -> Bool {
        let clamped = min(max(fraction, 0), 1)
        return clamped > 0 && clamped < 1
    }

    static func dotOffset(fraction: Double) -> CGSize {
        let clamped = min(max(fraction, 0), 1)
        let angle = (.pi / 2) + (2 * .pi * clamped)
        return CGSize(
            width: dotCenterRadius * cos(angle),
            height: dotCenterRadius * sin(angle)
        )
    }
}

struct ClipsSummaryRatioCard: View {
    let snapshot: ClipsSummarySnapshot
    let reviewClips: () -> Void

    private var activeFraction: Double {
        guard snapshot.originalSeconds > 0 else { return 0 }
        return min(max(snapshot.activeSeconds / snapshot.originalSeconds, 0), 1)
    }

    private var activeDuration: String {
        ClipsSummaryFormatting.compact(snapshot.activeSeconds)
    }

    private var originalDuration: String {
        ClipsSummaryFormatting.compact(snapshot.originalSeconds)
    }

    private var progressLabel: String {
        ClipsSummaryFormatting.clock(snapshot.activeSeconds)
    }

    private var progressLabelWidth: CGFloat {
        let font = UIFont(
            name: MavioUI.Typography.FontName.interRegular,
            size: ClipsSummaryMetrics.progressLabelFontSize
        ) ?? .systemFont(ofSize: ClipsSummaryMetrics.progressLabelFontSize)
        return (progressLabel as NSString).size(withAttributes: [.font: font]).width
    }

    private var reviewReductionPrefix: AttributedString {
        var text = AttributedString("Review time cut by")
        text.font = MavioUI.Typography.inter(14)
        text.foregroundColor = ClipsSummaryMetrics.primaryText
        return text
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            SummaryCardSurface()

            Text("Active ratio")
                .font(MavioUI.Typography.inter(14))
                .foregroundStyle(ClipsSummaryMetrics.primaryText)
                .frame(height: ClipsSummaryMetrics.ratioTitleLineHeight)
                .padding(.leading, ClipsSummaryMetrics.cardContentInset)
                .padding(.top, ClipsSummaryMetrics.ratioTitleTopInset)

            SummaryRatioRing(fraction: activeFraction, percent: snapshot.activePercent)
                .frame(
                    width: SummaryRatioRingGeometry.outerDiameter,
                    height: SummaryRatioRingGeometry.outerDiameter
                )
                .padding(.leading, ClipsSummaryMetrics.ratioRingLeadingInset)
                .padding(.top, ClipsSummaryMetrics.ratioRingTopInset)

            VStack(alignment: .leading, spacing: ClipsSummaryMetrics.ratioLegendGroupGap) {
                SummaryRatioLegendItem(
                    color: ClipsSummaryMetrics.primary,
                    value: activeDuration,
                    title: "Active play"
                )
                SummaryRatioLegendItem(
                    color: ClipsSummaryMetrics.inactive,
                    value: ClipsSummaryFormatting.compact(snapshot.deadSeconds),
                    title: "Waiting / dead time"
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, ClipsSummaryMetrics.ratioLegendLeadingInset)
            .padding(.trailing, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.ratioLegendTopInset)

            HStack(spacing: ClipsSummaryMetrics.reviewReductionTextGap) {
                Text(reviewReductionPrefix)
                Text("\(snapshot.reviewReductionPercent)%")
                    .font(MavioUI.Typography.inter(14, weight: .semibold))
                    .foregroundStyle(ClipsSummaryMetrics.primary)
            }
            .lineLimit(1)
            .frame(height: ClipsSummaryMetrics.reviewReductionLineHeight)
            .padding(.leading, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.reviewReductionTopInset)

            (
                Text("Watch ").foregroundStyle(ClipsSummaryMetrics.secondaryText)
                + Text(ClipsSummaryFormatting.roundedMinutes(snapshot.activeSeconds))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                + Text(" of clips instead of the ").foregroundStyle(ClipsSummaryMetrics.secondaryText)
                + Text(ClipsSummaryFormatting.roundedMinutes(snapshot.originalSeconds))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                + Text(" full video.").foregroundStyle(ClipsSummaryMetrics.secondaryText)
            )
            .font(MavioUI.Typography.inter(12))
            .lineLimit(1)
            .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: ClipsSummaryMetrics.reviewDescriptionLineHeight)
            .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.reviewDescriptionTopInset)

            SummaryRatioProgressTrack(
                fraction: activeFraction,
                label: progressLabel,
                labelWidth: progressLabelWidth
            )
            .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.progressTrackTopInset)

            Button(action: reviewClips) {
                HStack(spacing: ClipsSummaryMetrics.reviewButtonItemGap) {
                    Image(MavioUI.Assets.iconSummaryReviewClips)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: ClipsSummaryMetrics.reviewButtonIconSize,
                            height: ClipsSummaryMetrics.reviewButtonIconSize
                        )

                    Text("Review the clips")
                        .font(MavioUI.Typography.inter(15))
                        .foregroundStyle(ClipsSummaryMetrics.primaryText)
                        .frame(height: ClipsSummaryMetrics.reviewButtonTitleLineHeight)
                }
                .frame(maxWidth: .infinity)
                .frame(height: ClipsSummaryMetrics.reviewButtonHeight)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: ClipsSummaryMetrics.reviewButtonCornerRadius)
                            .fill(ClipsSummaryMetrics.cardBorderStart)

                        RoundedRectangle(cornerRadius: ClipsSummaryMetrics.reviewButtonInnerCornerRadius)
                            .fill(ClipsSummaryMetrics.buttonFill)
                            .padding(ClipsSummaryMetrics.cardBorderInset)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: ClipsSummaryMetrics.reviewButtonCornerRadius))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.reviewButtonTopInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: ClipsSummaryMetrics.ratioCardHeight)
    }
}

private struct SummaryRatioRing: View {
    let fraction: Double
    let percent: Int

    var body: some View {
        ZStack {
            Circle()
                .inset(by: SummaryRatioRingGeometry.strokeInset)
                .stroke(ClipsSummaryMetrics.ringTrack, lineWidth: SummaryRatioRingGeometry.lineWidth)

            Circle()
                .inset(by: SummaryRatioRingGeometry.strokeInset)
                .trim(from: 0, to: SummaryRatioRingGeometry.arcFraction(fraction: fraction))
                .stroke(
                    AngularGradient(
                        colors: [
                            ClipsSummaryMetrics.ringGradientLime,
                            ClipsSummaryMetrics.ringGradientGreen,
                            ClipsSummaryMetrics.ringGradientLime
                        ],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: SummaryRatioRingGeometry.lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(SummaryRatioRingGeometry.startRotationDegrees))

            if SummaryRatioRingGeometry.showsDot(fraction: fraction) {
                Circle()
                    .fill(ClipsSummaryMetrics.primaryText)
                    .frame(
                        width: SummaryRatioRingGeometry.dotDiameter,
                        height: SummaryRatioRingGeometry.dotDiameter
                    )
                    .offset(SummaryRatioRingGeometry.dotOffset(fraction: fraction))
            }

            VStack(spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: ClipsSummaryMetrics.ratioPercentGap) {
                    Text(String(percent))
                        .font(MavioUI.Typography.sansation(32, weight: .bold))
                        .foregroundStyle(ClipsSummaryMetrics.primaryText)
                        .frame(height: ClipsSummaryMetrics.ratioPercentValueLineHeight)

                    Text("%")
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                        .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                        .frame(height: ClipsSummaryMetrics.ratioPercentSymbolLineHeight)
                }

                Text("ACTIVE PLAY")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.overline))
                    .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                    .frame(height: ClipsSummaryMetrics.ratioPercentCaptionLineHeight)
                    .padding(.top, ClipsSummaryMetrics.ratioPercentCaptionTopGap)
            }
        }
        .frame(
            width: SummaryRatioRingGeometry.outerDiameter,
            height: SummaryRatioRingGeometry.outerDiameter
        )
    }
}

private struct SummaryRatioLegendItem: View {
    let color: Color
    let value: String
    let title: String

    var body: some View {
        HStack(spacing: ClipsSummaryMetrics.ratioLegendSwatchGap) {
            RoundedRectangle(cornerRadius: ClipsSummaryMetrics.ratioLegendSwatchCornerRadius)
                .fill(color)
                .frame(
                    width: ClipsSummaryMetrics.ratioLegendSwatchSize,
                    height: ClipsSummaryMetrics.ratioLegendSwatchSize
                )

            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(MavioUI.Typography.sansation(16, weight: .bold))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.ratioLegendValueLineHeight)

                Text(title)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                    .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                    .frame(height: ClipsSummaryMetrics.ratioLegendDescriptionLineHeight)
                    .padding(.top, ClipsSummaryMetrics.ratioLegendDescriptionTopGap)
            }
        }
    }
}

private struct SummaryRatioProgressTrack: View {
    let fraction: Double
    let label: String
    let labelWidth: CGFloat

    private var clampedFraction: CGFloat {
        CGFloat(min(max(fraction, 0), 1))
    }

    var body: some View {
        GeometryReader { geometry in
            let trackWidth = geometry.size.width
            let fillX = trackWidth * clampedFraction
            let visibleLabelWidth = min(labelWidth, trackWidth)
            let labelLeading = ClipsSummaryProgressLabelLayout.leading(
                fillX: fillX,
                labelWidth: visibleLabelWidth,
                trackWidth: trackWidth
            )

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: ClipsSummaryMetrics.progressTrackCornerRadius)
                    .fill(ClipsSummaryMetrics.inactive)
                    .frame(width: trackWidth, height: ClipsSummaryMetrics.progressTrackHeight)

                RoundedRectangle(cornerRadius: ClipsSummaryMetrics.progressTrackCornerRadius)
                    .fill(ClipsSummaryMetrics.primary)
                    .frame(width: fillX, height: ClipsSummaryMetrics.progressTrackHeight)

                Text(label)
                    .font(MavioUI.Typography.inter(ClipsSummaryMetrics.progressLabelFontSize))
                    .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                    .truncationMode(.tail)
                    .frame(width: visibleLabelWidth, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.progressLabelLineHeight)
                    .offset(
                        x: labelLeading,
                        y: ClipsSummaryProgressLabelLayout.topOffset(
                            trackHeight: ClipsSummaryMetrics.progressTrackHeight,
                            gap: ClipsSummaryMetrics.progressLabelTopGap
                        )
                    )
            }
        }
        .frame(height: ClipsSummaryMetrics.progressTrackHeight + ClipsSummaryMetrics.progressLabelTopGap + ClipsSummaryMetrics.progressLabelLineHeight)
    }
}

private extension ClipsSummaryMetrics {
    static let ratioTitleTopInset: CGFloat = 12
    static let ratioTitleLineHeight: CGFloat = 17
    static let ratioRingLeadingInset: CGFloat = 25
    static let ratioRingTopInset: CGFloat = 53
    static let ratioLegendLeadingInset: CGFloat = 177
    static let ratioLegendTopInset: CGFloat = 76
    static let ratioLegendGroupGap: CGFloat = 16
    static let ratioLegendSwatchSize: CGFloat = 12
    static let ratioLegendSwatchCornerRadius: CGFloat = 3
    static let ratioLegendSwatchGap: CGFloat = 8
    static let ratioLegendValueLineHeight: CGFloat = 18
    static let ratioLegendDescriptionTopGap: CGFloat = 4
    static let ratioLegendDescriptionLineHeight: CGFloat = 13

    static let ratioPercentGap: CGFloat = 2
    static let ratioPercentValueLineHeight: CGFloat = 36
    static let ratioPercentSymbolLineHeight: CGFloat = 17
    static let ratioPercentCaptionTopGap: CGFloat = 2
    static let ratioPercentCaptionLineHeight: CGFloat = 11

    static let reviewReductionTopInset: CGFloat = 217
    static let reviewReductionTextGap: CGFloat = 4
    static let reviewReductionLineHeight: CGFloat = 17
    static let reviewDescriptionTopInset: CGFloat = 244
    static let reviewDescriptionLineHeight: CGFloat = 15

    static let progressTrackTopInset: CGFloat = 275
    static let progressTrackHeight: CGFloat = 9
    static let progressTrackCornerRadius: CGFloat = 4
    static let progressLabelTopGap: CGFloat = 6
    static let progressLabelFontSize: CGFloat = 12
    static let progressLabelLineHeight: CGFloat = 12

    static let reviewButtonTopInset: CGFloat = 318
    static let reviewButtonHeight: CGFloat = 56
    static let reviewButtonCornerRadius: CGFloat = 12
    static let reviewButtonInnerCornerRadius: CGFloat = 11
    static let reviewButtonIconSize: CGFloat = 18
    static let reviewButtonItemGap: CGFloat = 8
    static let reviewButtonTitleLineHeight: CGFloat = 20

    static let ringTrack = Color(red: 0.09, green: 0.09, blue: 0.14)
    static let ringGradientLime = Color(red: 216.0 / 255.0, green: 255.0 / 255.0, blue: 61.0 / 255.0)
    static let ringGradientGreen = Color(red: 30.0 / 255.0, green: 255.0 / 255.0, blue: 0)
}
