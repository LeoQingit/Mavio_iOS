import SwiftUI

struct ClipsSummaryTimelineCard: View {
    let snapshot: ClipsSummarySnapshot

    var body: some View {
        ZStack(alignment: .topLeading) {
            SummaryCardSurface()

            Text("Activity timeline")
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(ClipsSummaryMetrics.primaryText)
                .frame(height: ClipsSummaryMetrics.timelineTitleLineHeight)
                .padding(.leading, ClipsSummaryMetrics.cardContentInset)
                .padding(.top, ClipsSummaryMetrics.timelineTitleTopInset)

            Text("SHOTS PER MINUTE")
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: ClipsSummaryMetrics.timelineUnitLineHeight)
                .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
                .padding(.top, ClipsSummaryMetrics.timelineUnitTopInset)

            if let peak = snapshot.peak {
                SummaryPeakRow(peak: peak)
                    .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
                    .padding(.top, ClipsSummaryMetrics.timelinePeakTopInset)
            }

            SummaryMinuteChart(
                counts: snapshot.minuteShotCounts,
                peak: snapshot.peak
            )
            .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
            .padding(.top, ClipsSummaryMetrics.timelineChartTopInset)

            SummaryTimelineAxis(originalSeconds: snapshot.originalSeconds)
                .padding(.horizontal, ClipsSummaryMetrics.cardContentInset)
                .padding(.top, ClipsSummaryMetrics.timelineAxisTopInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: ClipsSummaryMetrics.timelineCardHeight)
    }
}

private struct SummaryPeakRow: View {
    let peak: ClipsSummarySnapshot.Peak

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text(ClipsSummaryFormatting.peakRange(bucketIndex: peak.bucketIndex))
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                .truncationMode(.tail)
                .frame(height: ClipsSummaryMetrics.timelinePeakTextLineHeight)

            Text(ClipsSummaryFormatting.peakShots(peak.shotCount))
                .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.caption, weight: .bold))
                .foregroundStyle(ClipsSummaryMetrics.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                .truncationMode(.tail)
                .frame(height: ClipsSummaryMetrics.timelinePeakCountLineHeight)
                .padding(.leading, ClipsSummaryMetrics.timelinePeakCountGap)

            HStack(spacing: ClipsSummaryMetrics.timelinePeakBadgeIconGap) {
                Image(MavioUI.Assets.iconSummaryPeakIntensity)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: ClipsSummaryMetrics.timelinePeakBadgeIconSize,
                        height: ClipsSummaryMetrics.timelinePeakBadgeIconSize
                    )

                Text("PEAK INTENSITY")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.overline))
                    .foregroundStyle(ClipsSummaryMetrics.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                    .truncationMode(.tail)
                    .frame(height: ClipsSummaryMetrics.timelinePeakBadgeTextLineHeight)
            }
            .padding(.leading, ClipsSummaryMetrics.timelinePeakBadgeLeadingInset)
            .padding(.trailing, ClipsSummaryMetrics.timelinePeakBadgeTrailingInset)
            .frame(height: ClipsSummaryMetrics.timelinePeakBadgeHeight)
            .background(ClipsSummaryMetrics.primary.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: ClipsSummaryMetrics.timelinePeakBadgeCornerRadius))
            .padding(.leading, ClipsSummaryMetrics.timelinePeakBadgeGap)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SummaryMinuteChart: View {
    let counts: [Int]
    let peak: ClipsSummarySnapshot.Peak?

    var body: some View {
        GeometryReader { geometry in
            let layout = ClipsSummaryTimelineLayout.make(
                bucketCount: counts.count,
                availableWidth: geometry.size.width
            )
            let maximum = peak?.shotCount ?? 0

            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(counts.enumerated()), id: \.offset) { index, count in
                    RoundedRectangle(cornerRadius: layout.barCornerRadius)
                        .fill(index == peak?.bucketIndex ? ClipsSummaryMetrics.primary : ClipsSummaryMetrics.timelineNormal)
                        .frame(width: layout.barWidth, height: ClipsSummaryTimelineLayout.height(count: count, maximum: maximum))
                        .frame(
                            width: layout.slotWidth,
                            height: ClipsSummaryMetrics.timelineChartMaximumHeight,
                            alignment: .bottom
                        )
                }
            }
            .frame(width: geometry.size.width, height: ClipsSummaryMetrics.timelineChartMaximumHeight, alignment: .leading)
        }
        .frame(height: ClipsSummaryMetrics.timelineChartMaximumHeight)
    }
}

private struct SummaryTimelineAxis: View {
    let originalSeconds: Double

    var body: some View {
        GeometryReader { geometry in
            let anchorWidth = geometry.size.width / ClipsSummaryMetrics.timelineAxisAnchorCount

            HStack(spacing: 0) {
                axisLabel("0:00", alignment: .leading)
                    .frame(width: anchorWidth)
                axisLabel(ClipsSummaryFormatting.axis(originalSeconds / 2), alignment: .center)
                    .frame(width: anchorWidth)
                axisLabel(ClipsSummaryFormatting.axis(originalSeconds), alignment: .trailing)
                    .frame(width: anchorWidth)
            }
        }
        .frame(height: ClipsSummaryMetrics.timelineAxisLineHeight)
    }

    private func axisLabel(_ value: String, alignment: Alignment) -> some View {
        Text(value)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
            .foregroundStyle(ClipsSummaryMetrics.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: alignment)
            .frame(height: ClipsSummaryMetrics.timelineAxisLineHeight)
    }
}

private extension ClipsSummaryMetrics {
    static let timelineTitleTopInset: CGFloat = 12
    static let timelineTitleLineHeight: CGFloat = 17
    static let timelineUnitTopInset: CGFloat = 15
    static let timelineUnitLineHeight: CGFloat = 13

    static let timelinePeakTopInset: CGFloat = 40
    static let timelinePeakTextLineHeight: CGFloat = 13
    static let timelinePeakCountLineHeight: CGFloat = 13
    static let timelinePeakCountGap: CGFloat = 4
    static let timelinePeakBadgeGap: CGFloat = 12
    static let timelinePeakBadgeHeight: CGFloat = 18
    static let timelinePeakBadgeCornerRadius: CGFloat = 14
    static let timelinePeakBadgeLeadingInset: CGFloat = 5
    static let timelinePeakBadgeIconSize: CGFloat = 14
    static let timelinePeakBadgeIconGap: CGFloat = 3
    static let timelinePeakBadgeTrailingInset: CGFloat = 5
    static let timelinePeakBadgeTextLineHeight: CGFloat = 13

    static let timelineBaseline: CGFloat = 201
    static let timelineChartMaximumHeight: CGFloat = 128
    static let timelineChartTopInset = timelineBaseline - timelineChartMaximumHeight
    static let timelineAxisBottomInset: CGFloat = 12
    static let timelineAxisLineHeight: CGFloat = 14
    static let timelineAxisTopInset = timelineCardHeight - timelineAxisBottomInset - timelineAxisLineHeight
    static let timelineAxisAnchorCount: CGFloat = 3
}
