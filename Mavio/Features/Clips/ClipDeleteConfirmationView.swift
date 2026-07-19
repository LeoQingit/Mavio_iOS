import SwiftUI

enum ClipDeleteConfirmationLayout {
    static let cardSize = CGSize(width: 283, height: 226)
    static let cardCornerRadius: CGFloat = 24
    static let cardBorderWidth: CGFloat = 1
    static let contentInset: CGFloat = 24

    static let titleFontSize: CGFloat = 16
    static let titleHeight: CGFloat = 19
    static let titleMessageGap: CGFloat = 12
    static let messageFontSize: CGFloat = 12
    static let messageLineHeight: CGFloat = 15
    static let messageHeight = messageLineHeight * 2
    static let messageDeleteGap: CGFloat = 24

    static let deleteButtonSize = CGSize(width: 235, height: 52)
    static let deleteButtonCornerRadius: CGFloat = 26
    static let deleteLabelFontSize: CGFloat = 16
    static let deleteLabelHeight: CGFloat = 20
    static let cancelLabelTopGap: CGFloat = 24
    static let cancelLabelFontSize: CGFloat = 14
    static let cancelLabelHeight: CGFloat = 17
    static let cancelHitExpansion: CGFloat = 12

    static let backgroundBlurRadius: CGFloat = 8
    static let backdropOpacity = 0.6
    static let initialScale: CGFloat = 0.96
    static let animationDuration: TimeInterval = 0.2

    static let cardFill = Color(
        red: 18.0 / 255.0,
        green: 18.0 / 255.0,
        blue: 24.0 / 255.0,
        opacity: 0.9
    )
    static let cardBorder = Color.white.opacity(0.05)
    static let deleteFill = Color(
        red: 203.0 / 255.0,
        green: 1,
        blue: 61.0 / 255.0
    )
    static let deleteLabel = Color(
        red: 29.0 / 255.0,
        green: 29.0 / 255.0,
        blue: 29.0 / 255.0
    )
    static let secondaryLabel = Color(
        red: 114.0 / 255.0,
        green: 114.0 / 255.0,
        blue: 133.0 / 255.0
    )
}

struct DestructiveConfirmationView: View {
    let title: String
    let message: String
    let confirmTitle: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(
                    MavioUI.Typography.inter(
                        ClipDeleteConfirmationLayout.titleFontSize,
                        weight: .semibold
                    )
                )
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(
                    width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                    height: ClipDeleteConfirmationLayout.titleHeight
                )
                .padding(.top, ClipDeleteConfirmationLayout.contentInset)
                .accessibilityHeading(.h1)
                .accessibilityFocused($isTitleFocused)
                .accessibilityIdentifier("mavio.destructive-confirmation.title")

            Text(message)
                .font(MavioUI.Typography.inter(ClipDeleteConfirmationLayout.messageFontSize))
                .foregroundStyle(ClipDeleteConfirmationLayout.secondaryLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(
                    width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                    height: ClipDeleteConfirmationLayout.messageHeight,
                    alignment: .top
                )
                .padding(.top, ClipDeleteConfirmationLayout.titleMessageGap)

            Button(role: .destructive, action: onConfirm) {
                Text(confirmTitle)
                    .font(
                        MavioUI.Typography.inter(
                            ClipDeleteConfirmationLayout.deleteLabelFontSize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(ClipDeleteConfirmationLayout.deleteLabel)
                    .frame(height: ClipDeleteConfirmationLayout.deleteLabelHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mavio.destructive-confirmation.confirm")
            .frame(
                width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                height: ClipDeleteConfirmationLayout.deleteButtonSize.height
            )
            .background(ClipDeleteConfirmationLayout.deleteFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: ClipDeleteConfirmationLayout.deleteButtonCornerRadius
                )
            )
            .padding(.top, ClipDeleteConfirmationLayout.messageDeleteGap)

            Button(action: onCancel) {
                Text("Cancel")
                    .font(
                        MavioUI.Typography.inter(
                            ClipDeleteConfirmationLayout.cancelLabelFontSize
                        )
                    )
                    .foregroundStyle(ClipDeleteConfirmationLayout.secondaryLabel)
                    .frame(height: ClipDeleteConfirmationLayout.cancelLabelHeight)
                    .padding(ClipDeleteConfirmationLayout.cancelHitExpansion)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .top,
                ClipDeleteConfirmationLayout.cancelLabelTopGap
                    - ClipDeleteConfirmationLayout.cancelHitExpansion
            )
        }
        .frame(
            width: ClipDeleteConfirmationLayout.cardSize.width,
            height: ClipDeleteConfirmationLayout.cardSize.height,
            alignment: .top
        )
        .background {
            RoundedRectangle(cornerRadius: ClipDeleteConfirmationLayout.cardCornerRadius)
                .fill(ClipDeleteConfirmationLayout.cardFill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: ClipDeleteConfirmationLayout.cardCornerRadius)
                .strokeBorder(
                    ClipDeleteConfirmationLayout.cardBorder,
                    lineWidth: ClipDeleteConfirmationLayout.cardBorderWidth
                )
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onCancel)
        .accessibilityIdentifier("mavio.destructive-confirmation.modal")
        .onAppear { isTitleFocused = true }
    }
}

struct ClipDeleteConfirmationView: View {
    let request: ClipDeletionRequest
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        DestructiveConfirmationView(
            title: request.title,
            message: request.message,
            confirmTitle: "Delete",
            onConfirm: onDelete,
            onCancel: onCancel
        )
    }
}
