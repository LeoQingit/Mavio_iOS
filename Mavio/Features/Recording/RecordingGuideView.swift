import SwiftUI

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

            RecordingGuidePageContent(page: page, viewport: viewport)

            title(in: viewport)
            closeButton(in: viewport)

            if page.controls.showsSkip {
                skipButton(in: viewport)
            }

            if page.controls.showsBack {
                backButton(in: viewport)
            }

            primaryButton(in: viewport)
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .clipped()
        .disabled(isTransitioning)
        .allowsHitTesting(RecordingGuideLayout.controlsEnabled(isTransitioning: isTransitioning))
    }

    private func title(in viewport: RecordingGuideViewport) -> some View {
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

    private func closeButton(in viewport: RecordingGuideViewport) -> some View {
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
    }

    private func skipButton(in viewport: RecordingGuideViewport) -> some View {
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
    }

    private func backButton(in viewport: RecordingGuideViewport) -> some View {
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
    }

    private func primaryButton(in viewport: RecordingGuideViewport) -> some View {
        let controls = page.controls
        let frame = RecordingGuideLayout.primaryControlFrame(for: page, in: viewport)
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
