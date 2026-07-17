import SwiftUI

struct RecordingGuideChromeState: Equatable, Sendable {
    let backOpacity: Double
    let skipOpacity: Double
    let nextOpacity: Double
    let finalActionOpacity: Double

    init(page: RecordingGuidePage) {
        switch page {
        case .tripod:
            self.init(backOpacity: 0, skipOpacity: 1, nextOpacity: 1, finalActionOpacity: 0)
        case .height, .zoom:
            self.init(backOpacity: 1, skipOpacity: 1, nextOpacity: 1, finalActionOpacity: 0)
        case .reminders:
            self.init(backOpacity: 1, skipOpacity: 0, nextOpacity: 0, finalActionOpacity: 1)
        }
    }

    init(
        backOpacity: Double,
        skipOpacity: Double,
        nextOpacity: Double,
        finalActionOpacity: Double
    ) {
        self.backOpacity = backOpacity
        self.skipOpacity = skipOpacity
        self.nextOpacity = nextOpacity
        self.finalActionOpacity = finalActionOpacity
    }
}

struct RecordingGuideTransitionPresentation: Equatable, Sendable {
    let contentOpacities: RecordingGuideTransitionOpacities
    let outgoingContentOffset: CGSize
    let incomingContentOffset: CGSize
    let chrome: RecordingGuideChromeState
    let controlsEnabled: Bool
}

extension RecordingGuideTransition {
    func presentation(at progress: Double) -> RecordingGuideTransitionPresentation {
        let progress = min(max(progress, 0), 1)
        let source = RecordingGuideChromeState(page: fromPage)
        let destination = RecordingGuideChromeState(page: toPage)

        func opacity(_ keyPath: KeyPath<RecordingGuideChromeState, Double>) -> Double {
            let start = source[keyPath: keyPath]
            return start + (destination[keyPath: keyPath] - start) * progress
        }

        return RecordingGuideTransitionPresentation(
            contentOpacities: opacities(at: progress),
            outgoingContentOffset: .zero,
            incomingContentOffset: .zero,
            chrome: RecordingGuideChromeState(
                backOpacity: opacity(\.backOpacity),
                skipOpacity: opacity(\.skipOpacity),
                nextOpacity: opacity(\.nextOpacity),
                finalActionOpacity: opacity(\.finalActionOpacity)
            ),
            controlsEnabled: false
        )
    }
}

enum RecordingGuideAccessibilityIdentifier {
    static let close = "recording-guide-close"
    static let back = "recording-guide-back"
    static let next = "recording-guide-next"
    static let finalAction = "recording-guide-final-action"
    static let skip = "recording-guide-skip"

    static func content(for page: RecordingGuidePage) -> String {
        "recording-guide-content-\(page)"
    }
}

struct RecordingGuideView: View {
    let page: RecordingGuidePage
    let isTransitioning: Bool
    let onAction: (RecordingFlowViewAction) -> Void

    @Environment(\.displayScale) private var displayScale
    @Environment(\.recordingGuideViewportOverride) private var viewportOverride

    var body: some View {
        GeometryReader { geometry in
            let viewport = viewportOverride ?? RecordingGuideViewport(
                size: geometry.size,
                safeArea: RecordingGuideSafeArea(
                    top: geometry.safeAreaInsets.top,
                    leading: geometry.safeAreaInsets.leading,
                    bottom: geometry.safeAreaInsets.bottom,
                    trailing: geometry.safeAreaInsets.trailing
                ),
                displayScale: displayScale
            )

            guide(in: viewport)
                .frame(width: viewport.size.width, height: viewport.size.height)
        }
        .background(Color.recordingGuide(hex: RecordingGuideLayout.backgroundHex).ignoresSafeArea())
        .ignoresSafeArea()
        .dynamicTypeSize(.medium)
        .preferredColorScheme(.dark)
    }

    private func guide(in viewport: RecordingGuideViewport) -> some View {
        ZStack(alignment: .topLeading) {
            Color.recordingGuide(hex: RecordingGuideLayout.backgroundHex)

            RecordingGuideContent(page: page, viewport: viewport)
            RecordingGuideChrome(
                page: page,
                state: RecordingGuideChromeState(page: page),
                viewport: viewport,
                controlsEnabled: !isTransitioning,
                onAction: onAction
            )
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .clipped()
    }
}

struct RecordingGuideContent: View {
    let page: RecordingGuidePage
    let viewport: RecordingGuideViewport

    var body: some View {
        ZStack(alignment: .topLeading) {
            RecordingGuidePageContent(page: page, viewport: viewport)
            title
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.content(for: page))
    }

    private var title: some View {
        Text(page.title)
            .font(RecordingGuideTypography.font(
                size: RecordingGuideLayout.titleFontSize,
                weight: RecordingGuideLayout.titleFontWeight
            ))
            .foregroundStyle(.white)
            .lineLimit(1)
            .multilineTextAlignment(.center)
            .recordingGuideFrame(RecordingGuideLayout.titleFrame(in: viewport))
    }
}

struct RecordingGuideChrome: View {
    let page: RecordingGuidePage
    let state: RecordingGuideChromeState
    let viewport: RecordingGuideViewport
    let controlsEnabled: Bool
    let onAction: (RecordingFlowViewAction) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            closeButton
            backButton
                .opacity(state.backOpacity)
                .accessibilityHidden(state.backOpacity == 0)
                .allowsHitTesting(state.backOpacity > 0)
            skipButton
                .opacity(state.skipOpacity)
                .accessibilityHidden(state.skipOpacity == 0)
                .allowsHitTesting(state.skipOpacity > 0)
            nextButton
                .opacity(state.nextOpacity)
                .accessibilityHidden(state.nextOpacity == 0)
                .allowsHitTesting(state.nextOpacity > 0)
            finalActionButton
                .opacity(state.finalActionOpacity)
                .accessibilityHidden(state.finalActionOpacity == 0)
                .allowsHitTesting(state.finalActionOpacity > 0)
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .disabled(!controlsEnabled)
        .allowsHitTesting(controlsEnabled)
    }

    private var closeButton: some View {
        let frame = RecordingGuideLayout.closeControlFrame(in: viewport)
        return Button {
            onAction(.closeGuide)
        } label: {
            Image(MavioUI.Assets.recordingGuideClose)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(
                    width: RecordingGuideLayout.closeIconSize,
                    height: RecordingGuideLayout.closeIconSize
                )
        }
        .buttonStyle(RecordingGuideCircleButtonStyle(
            diameter: RecordingGuideLayout.closeControlSize,
            backgroundHex: RecordingGuideLayout.closeBackgroundHex
        ))
        .position(x: frame.midX, y: frame.midY)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.close)
    }

    private var skipButton: some View {
        let frame = RecordingGuideLayout.skipHitFrame(in: viewport)
        return Button("Skip") {
            onAction(.skipGuide)
        }
        .font(RecordingGuideTypography.font(
            size: RecordingGuideLayout.skipFontSize,
            weight: RecordingGuideLayout.skipFontWeight
        ))
        .buttonStyle(RecordingGuideSkipButtonStyle())
        .position(x: frame.midX, y: frame.midY)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.skip)
    }

    private var backButton: some View {
        let frame = RecordingGuideLayout.backControlFrame(in: viewport)
        return Button {
            onAction(.backGuide)
        } label: {
            Image(MavioUI.Assets.recordingGuideBack)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(
                    width: RecordingGuideLayout.navigationIconSize,
                    height: RecordingGuideLayout.navigationIconSize
                )
        }
        .buttonStyle(RecordingGuideCircleButtonStyle(
            diameter: RecordingGuideLayout.navigationControlDiameter,
            backgroundHex: RecordingGuideLayout.navigationBackgroundHex
        ))
        .position(x: frame.midX, y: frame.midY)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.back)
    }

    private var nextButton: some View {
        let controls = page == .tripod ? RecordingGuidePage.tripod.controls : RecordingGuidePage.height.controls
        let frame = RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport)
        return Button {
            onAction(.advanceGuide)
        } label: {
            Image(controls.primaryAssetName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: controls.primaryIconSize, height: controls.primaryIconSize)
        }
        .buttonStyle(RecordingGuideCircleButtonStyle(
            diameter: controls.primaryDiameter,
            backgroundHex: RecordingGuideLayout.navigationBackgroundHex
        ))
        .position(x: frame.midX, y: frame.midY)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.next)
    }

    private var finalActionButton: some View {
        let controls = RecordingGuidePage.reminders.controls
        let frame = RecordingGuideLayout.primaryControlFrame(for: .reminders, in: viewport)
        return Button {
            onAction(.advanceGuide)
        } label: {
            Image(controls.primaryAssetName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: controls.primaryIconSize, height: controls.primaryIconSize)
        }
        .buttonStyle(RecordingGuideCircleButtonStyle(
            diameter: controls.primaryDiameter,
            backgroundHex: RecordingGuideLayout.navigationBackgroundHex
        ))
        .position(x: frame.midX, y: frame.midY)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.finalAction)
    }
}

private struct RecordingGuideCircleButtonStyle: ButtonStyle {
    let diameter: CGFloat
    let backgroundHex: UInt32

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: diameter, height: diameter)
            .background(
                Color.recordingGuide(
                    hex: backgroundHex,
                    opacity: configuration.isPressed
                        ? RecordingGuideLayout.controlPressedBackgroundOpacity
                        : RecordingGuideLayout.controlBackgroundOpacity
                )
            )
            .clipShape(Circle())
            .contentShape(Circle())
            .animation(
                .easeInOut(duration: RecordingGuideLayout.pressDuration),
                value: configuration.isPressed
            )
    }
}

private struct RecordingGuideSkipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(
                .white.opacity(
                    configuration.isPressed
                        ? RecordingGuideLayout.skipPressedOpacity
                        : RecordingGuideLayout.skipOpacity
                )
            )
            .lineLimit(1)
            .frame(
                width: RecordingGuideLayout.skipHitSize,
                height: RecordingGuideLayout.skipHitSize,
                alignment: .trailing
            )
            .contentShape(Rectangle())
            .animation(
                .easeInOut(duration: RecordingGuideLayout.pressDuration),
                value: configuration.isPressed
            )
    }
}
