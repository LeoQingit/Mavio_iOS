import SwiftUI

struct MavioPrimaryButtonContent: View {
    let title: String
    var cornerRadius: CGFloat = 30

    var body: some View {
        Text(title)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout, weight: .semibold))
            .foregroundStyle(MavioUI.Colors.buttonText)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(MavioUI.Colors.primary)
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(
                color: MavioUI.Colors.primary.opacity(0.14),
                radius: 32,
                x: 0,
                y: 10
            )
    }
}

struct MavioPrimaryButton: View {
    let title: String
    var cornerRadius: CGFloat = 30
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MavioPrimaryButtonContent(title: title, cornerRadius: cornerRadius)
        }
        .buttonStyle(.plain)
    }
}

struct MavioSecondaryIconButton: View {
    let title: String
    let iconName: String
    var iconSize: CGFloat = 16
    var iconTextSpacing: CGFloat = 12
    var height: CGFloat = 56
    var cornerRadius: CGFloat = 32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: iconTextSpacing) {
                Image(iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)

                Text(title)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout, weight: .semibold))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(MavioUI.Colors.inputFill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(.plain)
    }
}
