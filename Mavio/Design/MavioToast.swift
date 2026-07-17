import SwiftUI

enum MavioToastAnchor {
    case screenBottom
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
    static let cardIdentifierPrefix = "mavio.toast.card"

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

    var cardIdentifier: String {
        "\(Self.cardIdentifierPrefix).\(iconAssetName)"
    }
}

enum MavioToastLayout {
    static let height: CGFloat = 36
    static let cornerRadius: CGFloat = 6
    static let iconSize: CGFloat = 16
    static let horizontalPadding: CGFloat = 12
    static let iconTextSpacing: CGFloat = 4
    static let fontSize: CGFloat = 12
    static let lineHeight: CGFloat = 16
    static let screenBottomSpacing: CGFloat = 34
    static let taskCardSpacing: CGFloat = 8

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
        }
    }

    static func frame(aboveTaskCard taskCardFrame: CGRect, textWidth: CGFloat) -> CGRect {
        let width = width(for: textWidth)
        return CGRect(
            x: taskCardFrame.midX - width / 2,
            y: taskCardFrame.minY - taskCardSpacing - height,
            width: width,
            height: height
        )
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
            Image(presentation.iconAssetName)
                .resizable()
                .scaledToFit()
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
        .accessibilityIdentifier(presentation.cardIdentifier)
    }
}
