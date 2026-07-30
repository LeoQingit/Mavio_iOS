import SwiftUI

struct RecordingGuidePageDesign {
    let title: String
    let cardAssetNames: [String]
    let badgeAssetNames: [String]
    let cardWidth: CGFloat
}

extension RecordingGuidePage {
    var design: RecordingGuidePageDesign {
        switch self {
        case .mountItHigh:
            RecordingGuidePageDesign(
                title: "Mount it high",
                cardAssetNames: [
                    MavioUI.Assets.recordingGuideMountTooLowCard,
                    MavioUI.Assets.recordingGuideMountHighCard
                ],
                badgeAssetNames: [
                    MavioUI.Assets.recordingGuideMountWrongBadge,
                    MavioUI.Assets.recordingGuideMountCorrectBadge
                ],
                cardWidth: 320
            )
        case .fillTheFrame:
            RecordingGuidePageDesign(
                title: "Fill the frame",
                cardAssetNames: [
                    MavioUI.Assets.recordingGuideFrameTooWideCard,
                    MavioUI.Assets.recordingGuideFrameCorrectCard,
                    MavioUI.Assets.recordingGuideFrameTooTightCard
                ],
                badgeAssetNames: [
                    MavioUI.Assets.recordingGuideFrameTooWideBadge,
                    MavioUI.Assets.recordingGuideFrameCorrectBadge,
                    MavioUI.Assets.recordingGuideFrameTooTightBadge
                ],
                cardWidth: 208
            )
        case .betterResults:
            RecordingGuidePageDesign(
                title: "For better results",
                cardAssetNames: [
                    MavioUI.Assets.recordingGuideShadeCard,
                    MavioUI.Assets.recordingGuideCallsMutedCard,
                    MavioUI.Assets.recordingGuideSteadyMountCard
                ],
                badgeAssetNames: [],
                cardWidth: 208
            )
        }
    }
}

struct RecordingGuidePageContent: View {
    let page: RecordingGuidePage
    let viewport: RecordingGuideViewport

    var body: some View {
        let design = page.design
        let cardFrames = RecordingGuideLayout.cardFrames(for: page, in: viewport)
        let badgeFrames = RecordingGuideLayout.badgeFrames(for: page, in: viewport)
        let cardCornerRadius = RecordingGuideLayout.cardCornerRadius
            * RecordingGuideLayout.cardScale(for: page, in: viewport)

        ZStack(alignment: .topLeading) {
            ForEach(Array(design.cardAssetNames.enumerated()), id: \.offset) { index, assetName in
                Image(assetName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: cardCornerRadius))
                    .recordingGuideFrame(cardFrames[index])
                    .accessibilityHidden(true)
            }

            ForEach(Array(design.badgeAssetNames.enumerated()), id: \.offset) { index, assetName in
                Image(assetName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .recordingGuideFrame(badgeFrames[index])
                    .accessibilityHidden(true)
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }
}

enum RecordingGuideTypography {
    static func font(size: CGFloat, weight: RecordingGuideFontWeight) -> Font {
        Font.custom(
            MavioUI.Typography.interFontName(for: swiftUIWeight(weight)),
            fixedSize: size
        )
    }

    private static func swiftUIWeight(_ weight: RecordingGuideFontWeight) -> Font.Weight {
        switch weight {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        }
    }
}

extension View {
    func recordingGuideFrame(
        _ frame: CGRect,
        alignment: Alignment = .center
    ) -> some View {
        self
            .frame(width: frame.width, height: frame.height, alignment: alignment)
            .position(x: frame.midX, y: frame.midY)
    }
}
