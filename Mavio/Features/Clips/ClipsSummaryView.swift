import SwiftUI

enum ClipsSummaryMetrics {
    static let screenInset: CGFloat = 24
    static let cardContentInset: CGFloat = 12
    static let cardCornerRadius: CGFloat = 12
    static let cardInnerCornerRadius: CGFloat = 11
    static let cardBorderInset: CGFloat = 1

    static let headingTopInset: CGFloat = 16
    static let headingLineHeight: CGFloat = 17
    static let headingToStatsGap: CGFloat = 16

    static let statsColumnGap: CGFloat = 13
    static let statsCardHeight: CGFloat = 102
    static let statsRowGap: CGFloat = 12
    static let statsContentInset: CGFloat = 12
    static let statsLabelLineHeight: CGFloat = 15
    static let statsLabelToValueGap: CGFloat = 6
    static let statsValueLineHeight: CGFloat = 36
    static let statsValueToDescriptionGap: CGFloat = 6
    static let statsDescriptionLineHeight: CGFloat = 15

    static let cardGap: CGFloat = 12
    static let ratioCardHeight: CGFloat = 386
    static let timelineCardHeight: CGFloat = 233
    static let bottomInset: CGFloat = 12
    static let minimumTextScale: CGFloat = 0.7

    static let cardFill = Color(red: 21.0 / 255.0, green: 23.0 / 255.0, blue: 29.0 / 255.0)
    static let cardBorderStart = Color.white.opacity(0.05)
    static let cardBorderEnd = Color.white.opacity(0)
    static let primaryText = Color.white
    static let secondaryText = Color(red: 114.0 / 255.0, green: 114.0 / 255.0, blue: 133.0 / 255.0)
    static let primary = Color(red: 203.0 / 255.0, green: 255.0 / 255.0, blue: 61.0 / 255.0)
    static let inactive = Color(red: 38.0 / 255.0, green: 42.0 / 255.0, blue: 53.0 / 255.0)
    static let timelineNormal = Color(red: 98.0 / 255.0, green: 117.0 / 255.0, blue: 72.0 / 255.0)
    static let buttonFill = Color(red: 18.0 / 255.0, green: 18.0 / 255.0, blue: 24.0 / 255.0).opacity(0.90)
}

struct SummaryCardSurface: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: ClipsSummaryMetrics.cardCornerRadius)
                .fill(
                    LinearGradient(
                        colors: [ClipsSummaryMetrics.cardBorderStart, ClipsSummaryMetrics.cardBorderEnd],
                        startPoint: .init(x: 0.5, y: 0),
                        endPoint: .bottomTrailing
                    )
                )

            RoundedRectangle(cornerRadius: ClipsSummaryMetrics.cardInnerCornerRadius)
                .fill(ClipsSummaryMetrics.cardFill)
                .padding(ClipsSummaryMetrics.cardBorderInset)
        }
        .clipShape(RoundedRectangle(cornerRadius: ClipsSummaryMetrics.cardCornerRadius))
    }
}

struct ClipsSummaryView: View {
    let session: AnalysisSession
    let reviewClips: () -> Void

    var body: some View {
        let snapshot = ClipsSummarySnapshot.make(session: session)

        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Text("Session summary")
                    .font(MavioUI.Typography.inter(14, weight: .semibold))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.headingLineHeight)
                    .padding(.horizontal, ClipsSummaryMetrics.screenInset)
                    .padding(.top, ClipsSummaryMetrics.headingTopInset)
                    .padding(.bottom, ClipsSummaryMetrics.headingToStatsGap)

                SummaryStatsGrid(snapshot: snapshot)
                    .padding(.horizontal, ClipsSummaryMetrics.screenInset)

                ClipsSummaryRatioCard(snapshot: snapshot, reviewClips: reviewClips)
                    .padding(.horizontal, ClipsSummaryMetrics.screenInset)
                    .padding(.top, ClipsSummaryMetrics.cardGap)

                ClipsSummaryTimelineCard(snapshot: snapshot)
                    .padding(.horizontal, ClipsSummaryMetrics.screenInset)
                    .padding(.top, ClipsSummaryMetrics.cardGap)
            }
            .padding(.bottom, ClipsSummaryMetrics.bottomInset)
        }
    }
}

private struct SummaryStatsGrid: View {
    let snapshot: ClipsSummarySnapshot

    var body: some View {
        GeometryReader { geometry in
            let columnWidth = (geometry.size.width - ClipsSummaryMetrics.statsColumnGap) / 2

            VStack(spacing: ClipsSummaryMetrics.statsRowGap) {
                HStack(spacing: ClipsSummaryMetrics.statsColumnGap) {
                    SummaryStatCard(
                        title: "TOTAL SHOTS",
                        value: String(snapshot.totalShots),
                        description: ClipsSummaryFormatting.foundShots(snapshot.totalShots)
                    )
                    .frame(width: columnWidth, height: ClipsSummaryMetrics.statsCardHeight)

                    SummaryStatCard(
                        title: "SESSION LENGTH",
                        value: ClipsSummaryFormatting.clock(snapshot.originalSeconds),
                        description: "full video"
                    )
                    .frame(width: columnWidth, height: ClipsSummaryMetrics.statsCardHeight)
                }

                HStack(spacing: ClipsSummaryMetrics.statsColumnGap) {
                    SummaryStatCard(
                        title: "CLIPS FOUND",
                        value: String(snapshot.clipCount),
                        description: ClipsSummaryFormatting.activeSegments(snapshot.clipCount)
                    )
                    .frame(width: columnWidth, height: ClipsSummaryMetrics.statsCardHeight)

                    SummaryStatCard(
                        title: "LONGEST CLIP",
                        value: String(snapshot.longestClipShotCount),
                        description: ClipsSummaryFormatting.longestClip(
                            shots: snapshot.longestClipShotCount,
                            seconds: snapshot.longestClipSeconds
                        )
                    )
                    .frame(width: columnWidth, height: ClipsSummaryMetrics.statsCardHeight)
                }
            }
        }
        .frame(height: ClipsSummaryMetrics.statsCardHeight * 2 + ClipsSummaryMetrics.statsRowGap)
    }
}

private struct SummaryStatCard: View {
    let title: String
    let value: String
    let description: String

    var body: some View {
        ZStack {
            SummaryCardSurface()

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(MavioUI.Typography.inter(12, weight: .semibold))
                    .foregroundStyle(ClipsSummaryMetrics.secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.statsLabelLineHeight)

                Text(value)
                    .font(MavioUI.Typography.sansation(32, weight: .bold))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.statsValueLineHeight)
                    .padding(.top, ClipsSummaryMetrics.statsLabelToValueGap)

                Text(description)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
                    .foregroundStyle(ClipsSummaryMetrics.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(ClipsSummaryMetrics.minimumTextScale)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: ClipsSummaryMetrics.statsDescriptionLineHeight)
                    .padding(.top, ClipsSummaryMetrics.statsValueToDescriptionGap)
            }
            .padding(ClipsSummaryMetrics.statsContentInset)
        }
    }
}
