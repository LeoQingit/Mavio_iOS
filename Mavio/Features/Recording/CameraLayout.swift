import CoreGraphics

enum CameraAccessibilityIdentifier {
    static let caption = "camera.caption"
    static let close = "camera.close"
    static let record = "camera.record"
    static let initializationSpinner = "camera.initialization-spinner"
    static let stoppingSpinner = "camera.stopping-spinner"
}

enum CameraRecordControlVisual: Equatable, Sendable {
    case hidden
    case idle
    case active
    case stoppingSpinner
}

struct CameraVisualState: Equatable, Sendable {
    let previewOpacity: Double
    let guidanceOpacity: Double
    let showsInitializationSpinner: Bool
    let showsClose: Bool
    let recordControl: CameraRecordControlVisual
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
    let landscapeOrientation: RecordingLandscapeOrientation

    init(
        size: CGSize,
        safeArea: CameraSafeArea,
        landscapeOrientation: RecordingLandscapeOrientation = .landscapeRight
    ) {
        self.size = size
        self.safeArea = safeArea
        self.landscapeOrientation = landscapeOrientation
    }
}

struct CameraRenderModel: Equatable, Sendable {
    let viewportFrame: CGRect
    let previewFrame: CGRect
    let alignmentFrame: CGRect
    let captionFrame: CGRect
    let closeFrame: CGRect
    let recordFrame: CGRect
    let visualState: CameraVisualState
    let caption: String
    let backgroundHex: UInt32
    let entryMaskHex: UInt32
    let entryMaskOpacity: Double
    let alignmentHex: UInt32
    let alignmentStrokeWidth: CGFloat
    let alignmentFillOpacity: Double
    let alignmentCornerRadius: CGFloat
    let captionFontSize: CGFloat
    let captionLineHeight: CGFloat
    let closeControlSize: CGFloat
    let closeIconSize: CGFloat
    let closeBackgroundHex: UInt32
    let closeBackgroundOpacity: Double
    let recordControlSize: CGFloat
    let recordOuterStrokeWidth: CGFloat
    let recordOuterHex: UInt32
    let recordIdleDiameter: CGFloat
    let recordActiveSize: CGFloat
    let recordActiveCornerRadius: CGFloat
    let recordActiveHex: UInt32
    let spinnerSize: CGFloat
    let transitionDuration: Double
}

enum CameraLayout {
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
    static let captionMaximumLines = 1

    static let closeControlSize: CGFloat = 44
    static let closeIconSize: CGFloat = 18
    static let closeSafeLeading: CGFloat = 24
    static let closeSafeTop: CGFloat = 56
    static let closeBackgroundHex: UInt32 = 0xD9D9D9
    static let closeBackgroundOpacity = 0.1

    static let recordControlSize: CGFloat = 68
    static let recordOuterStrokeWidth: CGFloat = 2
    static let recordOuterHex: UInt32 = 0xFFFFFF
    static let recordIdleDiameter: CGFloat = 40
    static let recordActiveSize: CGFloat = 24
    static let recordActiveCornerRadius: CGFloat = 4
    static let recordActiveHex: UInt32 = 0xFF3B30
    static let spinnerSize: CGFloat = 32
    static let transitionDuration = 0.2

    static func renderModel(
        in viewport: CameraViewport,
        visualState: CameraVisualState
    ) -> CameraRenderModel {
        let viewportFrame = CGRect(origin: .zero, size: viewport.size)
        return CameraRenderModel(
            viewportFrame: viewportFrame,
            previewFrame: viewportFrame,
            alignmentFrame: alignmentFrame(in: viewport),
            captionFrame: captionFrame(in: viewport),
            closeFrame: closeControlFrame(in: viewport),
            recordFrame: recordControlFrame(in: viewport),
            visualState: visualState,
            caption: caption,
            backgroundHex: backgroundHex,
            entryMaskHex: entryMaskHex,
            entryMaskOpacity: entryMaskOpacity,
            alignmentHex: alignmentHex,
            alignmentStrokeWidth: alignmentStrokeWidth,
            alignmentFillOpacity: alignmentFillOpacity,
            alignmentCornerRadius: alignmentCornerRadius,
            captionFontSize: captionFontSize,
            captionLineHeight: captionLineHeight,
            closeControlSize: closeControlSize,
            closeIconSize: closeIconSize,
            closeBackgroundHex: closeBackgroundHex,
            closeBackgroundOpacity: closeBackgroundOpacity,
            recordControlSize: recordControlSize,
            recordOuterStrokeWidth: recordOuterStrokeWidth,
            recordOuterHex: recordOuterHex,
            recordIdleDiameter: recordIdleDiameter,
            recordActiveSize: recordActiveSize,
            recordActiveCornerRadius: recordActiveCornerRadius,
            recordActiveHex: recordActiveHex,
            spinnerSize: spinnerSize,
            transitionDuration: transitionDuration
        )
    }

    private static func alignmentFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: (viewport.size.width - alignmentSize.width) / 2,
            y: (viewport.size.height - alignmentSize.height) / 2,
            width: alignmentSize.width,
            height: alignmentSize.height
        )
    }

    private static func captionFrame(in viewport: CameraViewport) -> CGRect {
        let alignment = alignmentFrame(in: viewport)
        return CGRect(
            x: 0,
            y: alignment.maxY + captionTopSpacing,
            width: viewport.size.width,
            height: captionLineHeight
        )
    }

    private static func closeControlFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: closeSafeLeading,
            y: viewport.safeArea.top + closeSafeTop,
            width: closeControlSize,
            height: closeControlSize
        )
    }

    private static func recordControlFrame(in viewport: CameraViewport) -> CGRect {
        CGRect(
            x: viewport.size.width
                - RecordingLandscapeEdgeLayout.controlInset(
                    from: .trailing,
                    orientation: viewport.landscapeOrientation,
                    safeAreaLeading: viewport.safeArea.leading,
                    safeAreaTrailing: viewport.safeArea.trailing
                )
                - recordControlSize,
            y: (viewport.size.height - recordControlSize) / 2,
            width: recordControlSize,
            height: recordControlSize
        )
    }
}
