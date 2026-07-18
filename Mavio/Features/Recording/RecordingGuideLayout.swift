import SwiftUI

enum RecordingGuideFontWeight: Equatable, Sendable {
    case regular
    case medium
    case semibold
}

enum RecordingGuideMotionCurve: Equatable, Sendable {
    case easeInOut
}

enum RecordingGuidelineKind: Equatable, Sendable {
    case height
    case zoom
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

    static let backgroundHex = RecordingDesign.Color.backgroundHex
    static let reminderCardHex = RecordingDesign.Color.reminderCardHex
    static let secondaryTextOpacity = RecordingDesign.Color.secondaryTextOpacity
    static let controlBackgroundOpacity = RecordingDesign.Color.controlBackgroundOpacity
    static let controlPressedBackgroundOpacity = RecordingDesign.Color.controlPressedBackgroundOpacity
    static let closeBackgroundHex: UInt32 = 0xD9D9D9
    static let navigationBackgroundHex: UInt32 = 0xFFFFFF

    static let titleSafeTop = RecordingDesign.Spacing.titleTopSafeArea
    static let titleFontSize = RecordingDesign.Typography.titleSize
    static let titleLineHeight = RecordingDesign.Typography.titleLineHeight
    static let titleFontWeight = RecordingGuideFontWeight.semibold

    static let closeControlSize: CGFloat = 44
    static let closeIconSize: CGFloat = 18
    static let closeSafeLeading: CGFloat = 24
    static let closeSafeTop: CGFloat = 56

    static let skipSafeTop = RecordingDesign.Spacing.skipTopSafeArea
    static let skipSafeTrailing: CGFloat = 32
    static let skipHitSize: CGFloat = 44
    static let skipFontSize = RecordingDesign.Typography.skipSize
    static let skipLineHeight = RecordingDesign.Typography.skipLineHeight
    static let skipFontWeight = RecordingGuideFontWeight.regular
    static let skipOpacity = 0.5
    static let skipPressedOpacity = 0.8

    static let navigationControlDiameter = RecordingDesign.Size.navigationControlDiameter
    static let backIconSize: CGFloat = 20
    static let navigationIconSize = RecordingDesign.Size.navigationIcon
    static let navigationOuterScreenEdge = RecordingDesign.Spacing.navigationHorizontalSafeEdge
    static let finalActionDiameter = RecordingDesign.Size.finalActionDiameter
    static let finalActionIconSize = RecordingDesign.Size.reminderIcon

    static let tripodSize = RecordingDesign.Size.tripod
    static let tripodCenterYOffset: CGFloat = -3
    static let tripodCaptionTop = RecordingDesign.Spacing.tripodCaptionTop
    static let tripodCaptionFontSize = RecordingDesign.Typography.bodySize
    static let tripodCaptionLineHeight = RecordingDesign.Typography.bodyLineHeight
    static let tripodCaptionFontWeight = RecordingGuideFontWeight.regular
    static let tripodCaptionOpacity = RecordingDesign.Color.secondaryTextOpacity

    static let guidelineMaximumSize = RecordingDesign.Size.guidelineImage
    static let guidelineImageGap = RecordingDesign.Spacing.guidelineImage
    static let guidelineOuterImageGap: CGFloat = 23
    static let guidelineLabelTop: CGFloat = 12
    static let guidelineLabelFontSize = RecordingDesign.Typography.bodySize
    static let guidelineLabelLineHeight = RecordingDesign.Typography.labelLineHeight
    static let guidelineLabelFontWeight = RecordingGuideFontWeight.medium
    static let guidelineDescriptionTop = RecordingDesign.Spacing.guidelineDescriptionTop
    static let guidelineDescriptionFontSize = RecordingDesign.Typography.bodySize
    static let guidelineDescriptionLineHeight = RecordingDesign.Typography.bodyLineHeight
    static let guidelineDescriptionFontWeight = RecordingGuideFontWeight.regular
    static let guidelineDescriptionOpacity = RecordingDesign.Color.secondaryTextOpacity
    static let heightDescriptionWidth: CGFloat = 377
    static let zoomDescriptionWidth: CGFloat = 378
    static let guidelineDescriptionMaximumLines = 2

    static let reminderCardSize = RecordingDesign.Size.reminderCard
    static let reminderCardFreeSpaceDifference: CGFloat = 37
    static let reminderCardCornerRadius = RecordingDesign.Spacing.reminderCardCornerRadius
    static let reminderIconSize = RecordingDesign.Size.reminderIcon
    static let reminderIconLeading = RecordingDesign.Spacing.reminderIconLeading
    static let reminderFirstTop: CGFloat = 27
    static let reminderRowCenterSpacing = RecordingDesign.Spacing.reminderRowCenterSpacing
    static let reminderIconTextGap = RecordingDesign.Spacing.reminderIconTextGap
    static let reminderTextTrailing: CGFloat = 24
    static let reminderLastBottom: CGFloat = 27
    static let reminderTextMaximumLines = 2

    static let pressDuration = RecordingDesign.Motion.controlPressedDuration
    static let transitionDuration = RecordingDesign.Motion.guideTransitionDuration
    static let pressCurve = RecordingGuideMotionCurve.easeInOut
    static let transitionCurve = RecordingGuideMotionCurve.easeInOut
    static let pressedScale: CGFloat = 1
    static let allowsScroll = false
    static let allowsSwipe = false
    static let showsPageControl = false
    static let allowsSystemEdgePop = false
    static let usesFixedTypography = true

    static func controlsEnabled(isTransitioning: Bool) -> Bool {
        !isTransitioning
    }

    static func titleFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: 0,
            y: viewport.safeArea.top + titleSafeTop,
            width: viewport.size.width,
            height: titleLineHeight
        )
    }

    static func closeControlFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: closeSafeLeading,
            y: closeSafeTop,
            width: closeControlSize,
            height: closeControlSize
        )
    }

    static func skipHitFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: viewport.size.width - skipSafeTrailing - skipHitSize,
            y: viewport.safeArea.top + skipSafeTop - ((skipHitSize - skipLineHeight) / 2),
            width: skipHitSize,
            height: skipHitSize
        )
    }

    static func backControlFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: RecordingLandscapeEdgeLayout.controlInset(
                from: .leading,
                orientation: viewport.landscapeOrientation,
                safeAreaLeading: viewport.safeArea.leading,
                safeAreaTrailing: viewport.safeArea.trailing
            ),
            y: (viewport.size.height - navigationControlDiameter) / 2,
            width: navigationControlDiameter,
            height: navigationControlDiameter
        )
    }

    static func primaryControlFrame(
        for page: RecordingGuidePage,
        in viewport: RecordingGuideViewport
    ) -> CGRect {
        let diameter = page.controls.primaryDiameter
        return CGRect(
            x: viewport.size.width
                - RecordingLandscapeEdgeLayout.controlInset(
                    from: .trailing,
                    orientation: viewport.landscapeOrientation,
                    safeAreaLeading: viewport.safeArea.leading,
                    safeAreaTrailing: viewport.safeArea.trailing
                )
                - diameter,
            y: (viewport.size.height - diameter) / 2,
            width: diameter,
            height: diameter
        )
    }

    static func tripodImageFrame(in viewport: RecordingGuideViewport) -> CGRect {
        CGRect(
            x: (viewport.size.width - tripodSize.width) / 2,
            y: ((viewport.size.height - tripodSize.height) / 2) + tripodCenterYOffset,
            width: tripodSize.width,
            height: tripodSize.height
        )
    }

    static func tripodCaptionFrame(in viewport: RecordingGuideViewport) -> CGRect {
        let image = tripodImageFrame(in: viewport)
        return CGRect(
            x: image.minX,
            y: image.maxY + tripodCaptionTop,
            width: image.width,
            height: tripodCaptionLineHeight
        )
    }

    static func guidelineImageSize(
        contentWidth: CGFloat,
        displayScale: CGFloat
    ) -> CGSize {
        let reservedEdges = 2 * (
            navigationOuterScreenEdge +
            navigationControlDiameter +
            guidelineOuterImageGap
        )
        return guidelineImageSize(
            availableRowWidth: contentWidth - reservedEdges,
            displayScale: displayScale
        )
    }

    private static func guidelineImageSize(
        availableRowWidth: CGFloat,
        displayScale: CGFloat
    ) -> CGSize {
        let reservedGaps = 3 * guidelineImageGap
        let unconstrainedWidth = (availableRowWidth - reservedGaps) / 4
        let scale = max(displayScale, 1)
        let pixelAlignedWidth = floor(unconstrainedWidth * scale) / scale
        let width = min(guidelineMaximumSize.width, pixelAlignedWidth)
        let height: CGFloat
        if width == guidelineMaximumSize.width {
            height = guidelineMaximumSize.height
        } else {
            let proportionalHeight = width * guidelineMaximumSize.height / guidelineMaximumSize.width
            height = floor(proportionalHeight * scale) / scale
        }
        return CGSize(width: width, height: height)
    }

    static func guidelineImageFrames(in viewport: RecordingGuideViewport) -> [CGRect] {
        let back = backControlFrame(in: viewport)
        let primary = primaryControlFrame(for: .height, in: viewport)
        let corridor = CGRect(
            x: back.maxX + guidelineOuterImageGap,
            y: 0,
            width: primary.minX - guidelineOuterImageGap
                - (back.maxX + guidelineOuterImageGap),
            height: viewport.size.height
        )
        let imageSize = guidelineImageSize(
            availableRowWidth: corridor.width,
            displayScale: viewport.displayScale
        )
        let rowWidth = (4 * imageSize.width) + (3 * guidelineImageGap)
        let rowOrigin = CGPoint(
            x: corridor.midX - (rowWidth / 2),
            y: (viewport.size.height - imageSize.height) / 2
        )
        return (0..<4).map { index in
            CGRect(
                x: rowOrigin.x + (CGFloat(index) * (imageSize.width + guidelineImageGap)),
                y: rowOrigin.y,
                width: imageSize.width,
                height: imageSize.height
            )
        }
    }

    static func guidelineLabelFrames(in viewport: RecordingGuideViewport) -> [CGRect] {
        guidelineImageFrames(in: viewport).map { image in
            CGRect(
                x: image.minX,
                y: image.maxY + guidelineLabelTop,
                width: image.width,
                height: guidelineLabelLineHeight
            )
        }
    }

    static func guidelineDescriptionFrame(
        for kind: RecordingGuidelineKind,
        in viewport: RecordingGuideViewport
    ) -> CGRect {
        let label = guidelineLabelFrames(in: viewport)[0]
        let width = kind == .height ? heightDescriptionWidth : zoomDescriptionWidth
        return CGRect(
            x: (viewport.size.width - width) / 2,
            y: label.maxY + guidelineDescriptionTop,
            width: width,
            height: CGFloat(guidelineDescriptionMaximumLines) * guidelineDescriptionLineHeight
        )
    }

    static func reminderCardFrame(in viewport: RecordingGuideViewport) -> CGRect {
        let upperFreeSpace = (
            viewport.size.height - reminderCardSize.height + reminderCardFreeSpaceDifference
        ) / 2
        return CGRect(
            x: (viewport.size.width - reminderCardSize.width) / 2,
            y: upperFreeSpace,
            width: reminderCardSize.width,
            height: reminderCardSize.height
        )
    }

    static func reminderIconFrames(in viewport: RecordingGuideViewport) -> [CGRect] {
        let card = reminderCardFrame(in: viewport)
        return (0..<3).map { index in
            CGRect(
                x: card.minX + reminderIconLeading,
                y: card.minY + reminderFirstTop + (CGFloat(index) * reminderRowCenterSpacing),
                width: reminderIconSize,
                height: reminderIconSize
            )
        }
    }

    static func reminderTextFrames(in viewport: RecordingGuideViewport) -> [CGRect] {
        let card = reminderCardFrame(in: viewport)
        let icons = reminderIconFrames(in: viewport)
        let x = icons[0].maxX + reminderIconTextGap
        let width = card.maxX - reminderTextTrailing - x
        let height = CGFloat(reminderTextMaximumLines) * guidelineDescriptionLineHeight
        return icons.map { icon in
            CGRect(
                x: x,
                y: icon.midY - (height / 2),
                width: width,
                height: height
            )
        }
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
