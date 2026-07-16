import CoreGraphics

enum CameraPreviewContentMode: Equatable, Sendable {
    case aspectFill
}

enum CameraFontWeight: Equatable, Sendable {
    case semibold
}

enum CameraMotionCurve: Equatable, Sendable {
    case easeInOut
}

struct CameraSafeArea: Equatable, Sendable {
    let top: CGFloat
    let leading: CGFloat
    let bottom: CGFloat
    let trailing: CGFloat

    static let zero = CameraSafeArea(top: 0, leading: 0, bottom: 0, trailing: 0)
}

struct CameraViewport: Equatable, Sendable {
    let size: CGSize
    let safeArea: CameraSafeArea
}

enum CameraLayout {
    static let previewContentMode = CameraPreviewContentMode.aspectFill
    static let backgroundHex: UInt32 = 0x0C0C10
    static let entryMaskHex: UInt32 = 0x000000
    static let entryMaskOpacity = 0.8

    static let alignmentSize = CGSize(width: 430, height: 16)
    static let alignmentHex: UInt32 = 0x93E003
    static let alignmentStrokeWidth: CGFloat = 1
    static let alignmentFillOpacity = 0.1
    static let alignmentCornerRadius: CGFloat = 8

    static let captionTopSpacing: CGFloat = 34
    static let caption = "Align the near service line to sit just inside the box"
    static let captionFontSize: CGFloat = 14
    static let captionLineHeight: CGFloat = 17
    static let captionFontWeight = CameraFontWeight.semibold
    static let captionMaximumLines = 1
    static let usesFixedTypography = true

    static let closeControlSize: CGFloat = 44
    static let closeIconSize: CGFloat = 18
    static let closeSafeLeading: CGFloat = 24
    static let closeSafeTop: CGFloat = 56
    static let closeBackgroundHex: UInt32 = 0xD9D9D9
    static let closeBackgroundOpacity = 0.1

    static let recordControlSize: CGFloat = 68
    static let recordSafeTrailing: CGFloat = 24
    static let recordOuterStrokeWidth: CGFloat = 2
    static let recordOuterHex: UInt32 = 0xFFFFFF
    static let recordIdleDiameter: CGFloat = 40
    static let recordActiveSize: CGFloat = 24
    static let recordActiveCornerRadius: CGFloat = 4
    static let recordActiveHex: UInt32 = 0xFF3B30
    static let spinnerSize: CGFloat = 32

    static let contentTransitionDuration = 0.2
    static let guidanceFadeDuration = 0.2
    static let recordMorphDuration = 0.2
    static let exitDuration = 0.2
    static let motionCurve = CameraMotionCurve.easeInOut
    static let recordMorphUsesCrossfade = true
    static let recordMorphUsesScale = true
    static let guidanceMovement = CGVector.zero

    static let showsCountdown = false
    static let playsStartSound = false
    static let usesFlash = false
    static let showsDuration = false
    static let showsFrameRate = false
    static let showsZoomHUD = false
    static let allowsTapFocus = false
    static let allowsVolumeButtonRecording = false

    static func alignmentFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: (viewport.size.width - alignmentSize.width) / 2,
            y: (viewport.size.height - alignmentSize.height) / 2,
            width: alignmentSize.width,
            height: alignmentSize.height
        )
    }

    static func captionFrame(in viewport: CameraViewport) -> CGRect {
        let alignment = alignmentFrame(in: viewport)
        return CGRect(
            x: 0,
            y: alignment.maxY + captionTopSpacing,
            width: viewport.size.width,
            height: captionLineHeight
        )
    }

    static func closeControlFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: viewport.safeArea.leading + closeSafeLeading,
            y: viewport.safeArea.top + closeSafeTop,
            width: closeControlSize,
            height: closeControlSize
        )
    }

    static func recordControlFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: viewport.size.width
                - viewport.safeArea.trailing
                - recordSafeTrailing
                - recordControlSize,
            y: (viewport.size.height - recordControlSize) / 2,
            width: recordControlSize,
            height: recordControlSize
        )
    }
}
