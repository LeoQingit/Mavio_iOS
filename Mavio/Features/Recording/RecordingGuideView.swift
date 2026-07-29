import SwiftUI

enum RecordingGuideAccessibilityIdentifier {
    static let close = "recording-guide-close"
    static let back = "recording-guide-back"
    static let next = "recording-guide-next"
    static let finalAction = "recording-guide-final-action"
    static let skip = "recording-guide-skip"
    static let indicator = "recording-guide-indicator"

    static func content(for page: RecordingGuidePage) -> String {
        "recording-guide-content-\(page)"
    }
}

struct RecordingGuideView: View {
    let page: RecordingGuidePage
    let isTransitioning: Bool
    let skipNextTime: Bool
    let finalActionTitle: String
    let onSkipNextTime: (Bool) -> Void
    let onAction: (RecordingFlowViewAction) -> Void

    @Environment(\.displayScale) private var displayScale
    @Environment(\.recordingGuideViewportOverride) private var viewportOverride

    init(
        page: RecordingGuidePage,
        isTransitioning: Bool,
        skipNextTime: Bool = false,
        finalActionTitle: String = "Start",
        onSkipNextTime: @escaping (Bool) -> Void = { _ in },
        onAction: @escaping (RecordingFlowViewAction) -> Void
    ) {
        self.page = page
        self.isTransitioning = isTransitioning
        self.skipNextTime = skipNextTime
        self.finalActionTitle = finalActionTitle
        self.onSkipNextTime = onSkipNextTime
        self.onAction = onAction
    }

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

            ZStack(alignment: .topLeading) {
                Color.recordingGuide(hex: RecordingGuideLayout.designBackgroundHex)
                RecordingGuidePageLayer(
                    page: page,
                    viewport: viewport,
                    controlsEnabled: !isTransitioning,
                    skipNextTime: skipNextTime,
                    finalActionTitle: finalActionTitle,
                    onSkipNextTime: onSkipNextTime,
                    onAction: onAction
                )
                RecordingGuideFixedChrome(
                    fromPage: page,
                    toPage: page,
                    progress: 0,
                    viewport: viewport,
                    controlsEnabled: !isTransitioning,
                    onClose: { onAction(.closeGuide) }
                )
            }
            .frame(width: viewport.size.width, height: viewport.size.height)
            .clipped()
        }
        .background(
            Color.recordingGuide(hex: RecordingGuideLayout.designBackgroundHex)
                .ignoresSafeArea()
        )
        .ignoresSafeArea()
        .dynamicTypeSize(.medium)
        .preferredColorScheme(.dark)
    }
}

struct RecordingGuidePageLayer: View {
    let page: RecordingGuidePage
    let viewport: RecordingGuideViewport
    let controlsEnabled: Bool
    let skipNextTime: Bool
    let finalActionTitle: String
    let onSkipNextTime: (Bool) -> Void
    let onAction: (RecordingFlowViewAction) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            RecordingGuidePageContent(page: page, viewport: viewport)
            title
            RecordingGuideBottomActions(
                page: page,
                viewport: viewport,
                controlsEnabled: controlsEnabled,
                skipNextTime: skipNextTime,
                finalActionTitle: finalActionTitle,
                onSkipNextTime: onSkipNextTime,
                onAction: onAction
            )
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .allowsHitTesting(controlsEnabled)
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.content(for: page))
    }

    private var title: some View {
        Text(page.design.title)
            .font(RecordingGuideTypography.font(
                size: RecordingGuideLayout.designTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(.white)
            .lineLimit(1)
            .multilineTextAlignment(.center)
            .recordingGuideFrame(RecordingGuideLayout.designTitleFrame(in: viewport))
    }
}

struct RecordingGuideFixedChrome: View {
    let fromPage: RecordingGuidePage
    let toPage: RecordingGuidePage
    let progress: Double
    let viewport: RecordingGuideViewport
    let controlsEnabled: Bool
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            RecordingGuideIndicator(
                fromPage: fromPage,
                toPage: toPage,
                progress: progress,
                viewport: viewport
            )
            closeButton
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }

    private var closeButton: some View {
        let frame = RecordingGuideLayout.closeHitFrame(in: viewport)
        return Button(action: onClose) {
            Image(MavioUI.Assets.recordingGuideCloseIcon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(
                    width: RecordingGuideLayout.closeVisualSize,
                    height: RecordingGuideLayout.closeVisualSize
                )
                .frame(width: frame.width, height: frame.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordingGuidePressedOpacityButtonStyle())
        .disabled(!controlsEnabled)
        .position(x: frame.midX, y: frame.midY)
        .accessibilityLabel("Close")
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.close)
    }
}

struct RecordingGuideIndicator: View {
    let fromPage: RecordingGuidePage
    let toPage: RecordingGuidePage
    let progress: Double
    let viewport: RecordingGuideViewport

    var body: some View {
        let progress = min(max(progress, 0), 1)
        let fromFrames = RecordingGuideLayout.indicatorSegmentFrames(
            activeIndex: fromPage.rawValue,
            in: viewport
        )
        let toFrames = RecordingGuideLayout.indicatorSegmentFrames(
            activeIndex: toPage.rawValue,
            in: viewport
        )

        ZStack(alignment: .topLeading) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: RecordingGuideLayout.indicatorCornerRadius)
                    .fill(indicatorColor(for: index, progress: progress))
                    .recordingGuideFrame(
                        interpolatedFrame(
                            from: fromFrames[index],
                            to: toFrames[index],
                            progress: progress
                        )
                    )
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(toPage.rawValue + 1) of \(RecordingGuidePage.allCases.count)")
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.indicator)
    }

    private func indicatorColor(for index: Int, progress: Double) -> Color {
        let fromActive = index == fromPage.rawValue ? 1.0 : 0
        let toActive = index == toPage.rawValue ? 1.0 : 0
        let active = fromActive + ((toActive - fromActive) * progress)
        let inactiveRed = Double((RecordingGuideLayout.secondaryHex >> 16) & 0xFF)
        let inactiveGreen = Double((RecordingGuideLayout.secondaryHex >> 8) & 0xFF)
        let inactiveBlue = Double(RecordingGuideLayout.secondaryHex & 0xFF)

        return Color(
            red: (inactiveRed + ((255 - inactiveRed) * active)) / 255,
            green: (inactiveGreen + ((255 - inactiveGreen) * active)) / 255,
            blue: (inactiveBlue + ((255 - inactiveBlue) * active)) / 255
        )
    }

    private func interpolatedFrame(from: CGRect, to: CGRect, progress: Double) -> CGRect {
        CGRect(
            x: from.minX + ((to.minX - from.minX) * progress),
            y: from.minY + ((to.minY - from.minY) * progress),
            width: from.width + ((to.width - from.width) * progress),
            height: from.height + ((to.height - from.height) * progress)
        )
    }
}

private struct RecordingGuideBottomActions: View {
    let page: RecordingGuidePage
    let viewport: RecordingGuideViewport
    let controlsEnabled: Bool
    let skipNextTime: Bool
    let finalActionTitle: String
    let onSkipNextTime: (Bool) -> Void
    let onAction: (RecordingFlowViewAction) -> Void

    var body: some View {
        let frames = RecordingGuideLayout.bottomButtonFrames(for: page, in: viewport)

        ZStack(alignment: .topLeading) {
            backButton(frame: frames.back)
            primaryButton(frame: frames.primary)

            if page == .betterResults {
                skipButton
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }

    private func backButton(frame: CGRect) -> some View {
        let enabled = page != .mountItHigh
        return Button {
            onAction(.backGuide)
        } label: {
            Image(
                enabled
                    ? MavioUI.Assets.recordingGuideBackActiveIcon
                    : MavioUI.Assets.recordingGuideBackDisabledIcon
            )
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 24, height: 24)
        }
        .buttonStyle(RecordingGuidePillButtonStyle(
            size: frame.size,
            backgroundHex: enabled
                ? RecordingGuideLayout.accentHex
                : RecordingGuideLayout.disabledBackHex,
            borderOpacity: enabled ? 0 : RecordingGuideLayout.disabledBackBorderOpacity
        ))
        .disabled(!enabled || !controlsEnabled)
        .position(x: frame.midX, y: frame.midY)
        .accessibilityLabel("Back")
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.back)
    }

    @ViewBuilder
    private func primaryButton(frame: CGRect) -> some View {
        if page == .betterResults {
            Button {
                onAction(.advanceGuide)
            } label: {
                HStack(spacing: 8) {
                    Image(MavioUI.Assets.recordingGuideStartIcon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 18, height: 18)

                    Text(finalActionTitle)
                        .font(RecordingGuideTypography.font(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .frame(height: 20)
                }
                .foregroundStyle(Color.recordingGuide(hex: RecordingGuideLayout.activeContentHex))
            }
            .buttonStyle(RecordingGuidePillButtonStyle(
                size: frame.size,
                backgroundHex: RecordingGuideLayout.accentHex
            ))
            .disabled(!controlsEnabled)
            .position(x: frame.midX, y: frame.midY)
            .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.finalAction)
        } else {
            Button {
                onAction(.advanceGuide)
            } label: {
                Image(MavioUI.Assets.recordingGuideNextActiveIcon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(RecordingGuidePillButtonStyle(
                size: frame.size,
                backgroundHex: RecordingGuideLayout.accentHex
            ))
            .disabled(!controlsEnabled)
            .position(x: frame.midX, y: frame.midY)
            .accessibilityLabel("Next")
            .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.next)
        }
    }

    private var skipButton: some View {
        let frame = RecordingGuideLayout.skipFrame(in: viewport)
        return Button {
            onSkipNextTime(!skipNextTime)
        } label: {
            HStack(spacing: RecordingGuideLayout.skipTextGap) {
                if skipNextTime {
                    Image(MavioUI.Assets.recordingGuideCheckboxChecked)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            width: RecordingGuideLayout.skipCheckboxSize,
                            height: RecordingGuideLayout.skipCheckboxSize
                        )
                } else {
                    RoundedRectangle(
                        cornerRadius: RecordingGuideLayout.skipCheckboxCornerRadius
                    )
                    .strokeBorder(
                        Color.recordingGuide(hex: RecordingGuideLayout.secondaryHex),
                        lineWidth: 1
                    )
                    .frame(
                        width: RecordingGuideLayout.skipCheckboxSize,
                        height: RecordingGuideLayout.skipCheckboxSize
                    )
                }

                Text("Skip next time")
                    .font(RecordingGuideTypography.font(size: 14, weight: .regular))
                    .foregroundStyle(Color.recordingGuide(hex: RecordingGuideLayout.secondaryHex))
                    .lineLimit(1)
                    .frame(height: 16)
            }
            .frame(width: frame.width, height: frame.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RecordingGuidePressedOpacityButtonStyle())
        .disabled(!controlsEnabled)
        .position(x: frame.midX, y: frame.midY)
        .accessibilityLabel("Skip next time")
        .accessibilityValue(skipNextTime ? "Selected" : "Not selected")
        .accessibilityIdentifier(RecordingGuideAccessibilityIdentifier.skip)
    }
}

private struct RecordingGuidePillButtonStyle: ButtonStyle {
    let size: CGSize
    let backgroundHex: UInt32
    var borderOpacity = 0.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size.width, height: size.height)
            .background(Color.recordingGuide(hex: backgroundHex))
            .overlay {
                RoundedRectangle(cornerRadius: RecordingGuideLayout.bottomButtonCornerRadius)
                    .strokeBorder(.white.opacity(borderOpacity), lineWidth: borderOpacity > 0 ? 1 : 0)
            }
            .clipShape(RoundedRectangle(cornerRadius: RecordingGuideLayout.bottomButtonCornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: RecordingGuideLayout.bottomButtonCornerRadius))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(
                .easeInOut(duration: RecordingGuideLayout.pressDuration),
                value: configuration.isPressed
            )
    }
}

private struct RecordingGuidePressedOpacityButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(
                .easeInOut(duration: RecordingGuideLayout.pressDuration),
                value: configuration.isPressed
            )
    }
}
