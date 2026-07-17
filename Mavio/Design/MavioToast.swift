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

    var body: some View {
        HStack(spacing: MavioToastLayout.iconTextSpacing) {
            Image(style.assetName)
                .resizable()
                .scaledToFit()
                .frame(
                    width: MavioToastLayout.iconSize,
                    height: MavioToastLayout.iconSize
                )

            Text(text)
                .font(MavioUI.Typography.inter(MavioToastLayout.fontSize))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(height: MavioToastLayout.lineHeight)
        }
        .padding(.horizontal, MavioToastLayout.horizontalPadding)
        .frame(height: MavioToastLayout.height)
        .background {
            RoundedRectangle(cornerRadius: MavioToastLayout.cornerRadius)
                .fill(MavioUI.Colors.toastFill)
                .overlay {
                    RoundedRectangle(cornerRadius: MavioToastLayout.cornerRadius)
                        .strokeBorder(
                            MavioUI.Colors.textPrimary.opacity(MavioUI.Colors.toastBorderOpacity),
                            lineWidth: 1
                        )
                }
                .shadow(
                    color: .black.opacity(MavioUI.Colors.toastShadowOpacity),
                    radius: 16,
                    x: 0,
                    y: 8
                )
        }
    }
}
