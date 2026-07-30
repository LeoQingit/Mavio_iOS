import SwiftUI

enum RecordingGuideFontWeight: Equatable, Sendable {
    case regular
    case medium
    case semibold
}

struct RecordingGuideSafeArea: Equatable, Sendable {
    let top: CGFloat
    let leading: CGFloat
    let bottom: CGFloat
    let trailing: CGFloat

    static let zero = RecordingGuideSafeArea(top: 0, leading: 0, bottom: 0, trailing: 0)
}

struct RecordingGuideViewport: Equatable, Sendable {
    let size: CGSize
    let safeArea: RecordingGuideSafeArea
    let displayScale: CGFloat
    let landscapeOrientation: RecordingLandscapeOrientation

    init(
        size: CGSize,
        safeArea: RecordingGuideSafeArea,
        displayScale: CGFloat,
        landscapeOrientation: RecordingLandscapeOrientation = .landscapeRight
    ) {
        self.size = size
        self.safeArea = safeArea
        self.displayScale = displayScale
        self.landscapeOrientation = landscapeOrientation
    }
}

enum RecordingLandscapePhysicalEdge {
    case leading
    case trailing
}

enum RecordingLandscapeEdgeLayout {
    static let cameraSafeEdgeSpacing: CGFloat = 16
    static let nonCameraScreenEdgeSpacing: CGFloat = 32

    static func controlInset(
        from edge: RecordingLandscapePhysicalEdge,
        orientation: RecordingLandscapeOrientation,
        safeAreaLeading: CGFloat,
        safeAreaTrailing: CGFloat
    ) -> CGFloat {
        switch (orientation, edge) {
        case (.landscapeRight, .leading):
            safeAreaLeading + cameraSafeEdgeSpacing
        case (.landscapeLeft, .trailing):
            safeAreaTrailing + cameraSafeEdgeSpacing
        case (.landscapeRight, .trailing), (.landscapeLeft, .leading):
            nonCameraScreenEdgeSpacing
        }
    }
}

enum RecordingGuideLayout {
    static let referenceCanvas = CGSize(width: 812, height: 375)
    static let compactCanvas = CGSize(width: 667, height: 375)

    static let designBackgroundHex: UInt32 = 0x0C0C10
    static let accentHex: UInt32 = 0xCBFF3D
    static let activeContentHex: UInt32 = 0x1D1D1D
    static let secondaryHex: UInt32 = 0x727285
    static let disabledBackHex: UInt32 = 0x202026
    static let disabledBackBorderOpacity = 0.05

    static let designTitleTop: CGFloat = 60
    static let designTitleHeight: CGFloat = 24
    static let designTitleFontSize: CGFloat = 20
    static let closeVisualSize: CGFloat = 20
    static let closeVisualLeading: CGFloat = 24
    static let closeVisualTop: CGFloat = 62
    static let closeHitTargetSize: CGFloat = 44
    static let indicatorSize = CGSize(width: 48, height: 4)
    static let indicatorTrailing: CGFloat = 24
    static let indicatorTop: CGFloat = 70
    static let indicatorActiveWidth: CGFloat = 20
    static let indicatorInactiveWidth: CGFloat = 10
    static let indicatorGap: CGFloat = 4
    static let indicatorCornerRadius: CGFloat = 2

    static let cardHorizontalMargin: CGFloat = 78
    static let cardGap: CGFloat = 16
    static let cardHeight: CGFloat = 148
    static let cardCornerRadius: CGFloat = 12
    static let cardGroupCenterYOffset: CGFloat = -2.5
    static let badgeSize: CGFloat = 40

    static let bottomButtonHeight: CGFloat = 48
    static let bottomButtonBottom: CGFloat = 32
    static let bottomButtonCornerRadius: CGFloat = 30
    static let backButtonWidth: CGFloat = 86
    static let pagePrimaryButtonWidth: CGFloat = 86
    static let finalPrimaryMaximumWidth: CGFloat = 260
    static let bottomButtonGap: CGFloat = 16
    static let skipSize = CGSize(width: 122, height: 20)
    static let skipTrailing: CGFloat = 24
    static let skipCheckboxSize: CGFloat = 20
    static let skipCheckboxCornerRadius: CGFloat = 6
    static let skipTextGap: CGFloat = 8

    static let pressDuration = 0.1
    static let allowsScroll = false
    static let allowsSwipe = false

    static func designTitleFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: 0,
            y: designTitleTop,
            width: viewport.size.width,
            height: designTitleHeight
        )
    }

    static func closeVisualFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: closeVisualLeading,
            y: closeVisualTop,
            width: closeVisualSize,
            height: closeVisualSize
        )
    }

    static func closeHitFrame(in viewport: RecordingGuideViewport) -> CGRect {
        let visual = closeVisualFrame(in: viewport)
        return CGRect(
            x: visual.midX - (closeHitTargetSize / 2),
            y: visual.midY - (closeHitTargetSize / 2),
            width: closeHitTargetSize,
            height: closeHitTargetSize
        )
    }

    static func indicatorFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: viewport.size.width - indicatorTrailing - indicatorSize.width,
            y: indicatorTop,
            width: indicatorSize.width,
            height: indicatorSize.height
        )
    }

    static func indicatorSegmentFrames(
        activeIndex: Int,
        in viewport: RecordingGuideViewport
    ) -> [CGRect] {
        let activeIndex = min(max(activeIndex, 0), 2)
        var x = indicatorFrame(in: viewport).minX
        return (0..<3).map { index in
            let width = index == activeIndex ? indicatorActiveWidth : indicatorInactiveWidth
            defer { x += width + indicatorGap }
            return CGRect(x: x, y: indicatorTop, width: width, height: indicatorSize.height)
        }
    }

    static func cardScale(
        for page: RecordingGuidePage,
        in viewport: RecordingGuideViewport
    ) -> CGFloat {
        let design = page.design
        let count = CGFloat(design.cardAssetNames.count)
        let fixedWidth = (2 * cardHorizontalMargin) + ((count - 1) * cardGap)
        let availableScale = (viewport.size.width - fixedWidth) / (count * design.cardWidth)
        return min(1, max(0, availableScale))
    }

    static func cardFrames(
        for page: RecordingGuidePage,
        in viewport: RecordingGuideViewport
    ) -> [CGRect] {
        let design = page.design
        let scale = cardScale(for: page, in: viewport)
        let count = design.cardAssetNames.count
        let width = design.cardWidth * scale
        let height = cardHeight * scale
        let groupWidth = (CGFloat(count) * width) + (CGFloat(count - 1) * cardGap)
        let origin = CGPoint(
            x: (viewport.size.width - groupWidth) / 2,
            y: (viewport.size.height / 2) + cardGroupCenterYOffset - (height / 2)
        )

        return (0..<count).map { index in
            CGRect(
                x: origin.x + (CGFloat(index) * (width + cardGap)),
                y: origin.y,
                width: width,
                height: height
            )
        }
    }

    static func badgeFrames(
        for page: RecordingGuidePage,
        in viewport: RecordingGuideViewport
    ) -> [CGRect] {
        guard !page.design.badgeAssetNames.isEmpty else { return [] }
        let size = badgeSize * cardScale(for: page, in: viewport)
        return cardFrames(for: page, in: viewport).map { card in
            CGRect(
                x: card.midX - (size / 2),
                y: card.maxY - (size / 2),
                width: size,
                height: size
            )
        }
    }

    static func primaryActionWidth(
        for page: RecordingGuidePage,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard page == .betterResults else { return pagePrimaryButtonWidth }
        return max(0, min(finalPrimaryMaximumWidth, viewportWidth - 426))
    }

    static func bottomButtonFrames(
        for page: RecordingGuidePage,
        in viewport: RecordingGuideViewport
    ) -> (back: CGRect, primary: CGRect) {
        let primaryWidth = primaryActionWidth(for: page, viewportWidth: viewport.size.width)
        let groupWidth = backButtonWidth + bottomButtonGap + primaryWidth
        let origin = CGPoint(
            x: (viewport.size.width - groupWidth) / 2,
            y: viewport.size.height - bottomButtonBottom - bottomButtonHeight
        )
        return (
            CGRect(
                x: origin.x,
                y: origin.y,
                width: backButtonWidth,
                height: bottomButtonHeight
            ),
            CGRect(
                x: origin.x + backButtonWidth + bottomButtonGap,
                y: origin.y,
                width: primaryWidth,
                height: bottomButtonHeight
            )
        )
    }

    static func skipFrame(in viewport: RecordingGuideViewport) -> CGRect {
        let buttons = bottomButtonFrames(for: .betterResults, in: viewport)
        return CGRect(
            x: viewport.size.width - skipTrailing - skipSize.width,
            y: buttons.primary.midY - (skipSize.height / 2),
            width: skipSize.width,
            height: skipSize.height
        )
    }
}

private struct RecordingGuideViewportOverrideKey: EnvironmentKey {
    static let defaultValue: RecordingGuideViewport? = nil
}

extension EnvironmentValues {
    var recordingGuideViewportOverride: RecordingGuideViewport? {
        get { self[RecordingGuideViewportOverrideKey.self] }
        set { self[RecordingGuideViewportOverrideKey.self] = newValue }
    }
}

extension Color {
    static func recordingGuide(hex: UInt32, opacity: Double = 1) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
