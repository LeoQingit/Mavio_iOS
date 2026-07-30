import SwiftUI
import UIKit

private struct MavioKeyboardFrameKey: EnvironmentKey {
    static let defaultValue = CGRect.null
}

extension EnvironmentValues {
    var mavioKeyboardFrame: CGRect {
        get { self[MavioKeyboardFrameKey.self] }
        set { self[MavioKeyboardFrameKey.self] = newValue }
    }
}

enum MavioToastAnchor {
    case screenBottom
    case aboveTaskCard(CGRect)
}

enum MavioToastMotion {
    static let fadeDurationMilliseconds: Int64 = 200
    static let fadeDuration = TimeInterval(fadeDurationMilliseconds) / 1_000
    static let fadeDelay = Duration.milliseconds(fadeDurationMilliseconds)
}

enum MavioToastStyle: Equatable, Sendable {
    case warning
    case success

    var assetName: String {
        switch self {
        case .warning:
            MavioUI.Assets.iconAnalysisWarning
        case .success:
            MavioUI.Assets.iconToastSuccess
        }
    }
}

struct MavioToastPresentation {
    let style: MavioToastStyle
    let iconAssetName: String
    let fillHex: UInt32
    let fill: Color
    let borderWidth: CGFloat
    let borderOpacity: Double
    let border: Color
    let shadowOpacity: Double
    let shadow: Color
    let shadowOffset: CGSize
    let shadowRadius: CGFloat
    let textLineHeight: CGFloat
    let textLineLimit: Int

    init(style: MavioToastStyle) {
        self.style = style
        iconAssetName = style.assetName
        fillHex = MavioUI.Colors.toastFillHex
        fill = MavioUI.Colors.toastFill
        borderWidth = 1
        borderOpacity = MavioUI.Colors.toastBorderOpacity
        border = MavioUI.Colors.textPrimary.opacity(borderOpacity)
        shadowOpacity = MavioUI.Colors.toastShadowOpacity
        shadow = .black.opacity(shadowOpacity)
        shadowOffset = CGSize(width: 0, height: 8)
        shadowRadius = 16
        textLineHeight = MavioToastLayout.lineHeight
        textLineLimit = 1
    }
}

private struct MavioToastIcon: UIViewRepresentable {
    let assetName: String

    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = false
        update(imageView)
        return imageView
    }

    func updateUIView(_ imageView: UIImageView, context: Context) {
        update(imageView)
    }

    private func update(_ imageView: UIImageView) {
        imageView.image = UIImage(named: assetName)
        imageView.accessibilityIdentifier = "mavio.toast.icon.\(assetName)"
    }
}

enum MavioToastLayout {
    static let height: CGFloat = 36
    static let cornerRadius: CGFloat = 6
    static let iconSize: CGFloat = 16
    static let horizontalPadding: CGFloat = 12
    static let iconTextSpacing: CGFloat = 4
    static let fontSize: CGFloat = 14
    static let lineHeight: CGFloat = 16
    static let screenBottomSpacing: CGFloat = 34
    static let taskCardSpacing: CGFloat = 8
    static let keyboardSpacing: CGFloat = 10

    static func width(for textWidth: CGFloat) -> CGFloat {
        horizontalPadding + iconSize + iconTextSpacing + textWidth + horizontalPadding
    }

    static func frame(
        screenSize: CGSize,
        textWidth: CGFloat,
        anchor: MavioToastAnchor = .screenBottom
    ) -> CGRect {
        let width = width(for: textWidth)

        switch anchor {
        case .screenBottom:
            return CGRect(
                x: (screenSize.width - width) / 2,
                y: screenSize.height - screenBottomSpacing - height,
                width: width,
                height: height
            )
        case let .aboveTaskCard(taskCardFrame):
            return CGRect(
                x: taskCardFrame.midX - width / 2,
                y: taskCardFrame.minY - taskCardSpacing - height,
                width: width,
                height: height
            )
        }
    }

    static func center(
        screenSize: CGSize,
        anchor: MavioToastAnchor,
        keyboardTopY: CGFloat? = nil
    ) -> CGPoint {
        let center = switch anchor {
        case .screenBottom:
            CGPoint(
                x: screenSize.width / 2,
                y: screenSize.height - screenBottomSpacing - height / 2
            )
        case let .aboveTaskCard(taskCardFrame):
            CGPoint(
                x: taskCardFrame.midX,
                y: taskCardFrame.minY - taskCardSpacing - height / 2
            )
        }
        guard let keyboardTopY else { return center }
        return CGPoint(
            x: center.x,
            y: min(center.y, keyboardTopY - keyboardSpacing - height / 2)
        )
    }
}

struct MavioToastOverlay: View {
    let text: String
    let style: MavioToastStyle
    var anchor: MavioToastAnchor = .screenBottom
    @Environment(\.mavioKeyboardFrame) private var keyboardFrame

    var body: some View {
        GeometryReader { geometry in
            let globalFrame = geometry.frame(in: .global)
            let keyboardTopY = keyboardFrame.isNull
                ? nil
                : keyboardFrame.minY - globalFrame.minY

            MavioToastView(text: text, style: style)
                .fixedSize()
                .position(MavioToastLayout.center(
                    screenSize: geometry.size,
                    anchor: anchor,
                    keyboardTopY: keyboardTopY
                ))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct MavioToastView: View {
    let text: String
    let style: MavioToastStyle

    var presentation: MavioToastPresentation {
        MavioToastPresentation(style: style)
    }

    var body: some View {
        let presentation = presentation

        HStack(spacing: MavioToastLayout.iconTextSpacing) {
            MavioToastIcon(assetName: presentation.iconAssetName)
                .frame(
                    width: MavioToastLayout.iconSize,
                    height: MavioToastLayout.iconSize
                )

            Text(text)
                .font(MavioUI.Typography.inter(MavioToastLayout.fontSize))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .lineLimit(presentation.textLineLimit)
                .fixedSize(horizontal: true, vertical: false)
                .frame(height: presentation.textLineHeight)
                .accessibilityIdentifier("mavio.toast.message")
        }
        .padding(.horizontal, MavioToastLayout.horizontalPadding)
        .frame(height: MavioToastLayout.height)
        .background {
            RoundedRectangle(cornerRadius: MavioToastLayout.cornerRadius)
                .fill(presentation.fill)
                .overlay {
                    RoundedRectangle(cornerRadius: MavioToastLayout.cornerRadius)
                        .strokeBorder(
                            presentation.border,
                            lineWidth: presentation.borderWidth
                        )
                }
                .shadow(
                    color: presentation.shadow,
                    radius: presentation.shadowRadius,
                    x: presentation.shadowOffset.width,
                    y: presentation.shadowOffset.height
                )
        }
    }
}
