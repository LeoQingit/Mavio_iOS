import SwiftUI

/// Delete-confirmation geometry, motion, and palette.
///
/// A thin alias over ``MavioDialogLayout`` — the single source of truth for the
/// approved confirmation-card values — exposing the delete/cancel member names
/// this feature (and its spec tests) reference. Keeping the names local means
/// call sites and `ClipDeleteConfirmationTests` stay unchanged while the values
/// live in one place.
enum ClipDeleteConfirmationLayout {
    static let cardSize = MavioDialogLayout.cardSize
    static let cardCornerRadius = MavioDialogLayout.cardCornerRadius
    static let cardBorderWidth = MavioDialogLayout.cardBorderWidth
    static let contentInset = MavioDialogLayout.contentInset

    static let titleFontSize = MavioDialogLayout.titleFontSize
    static let titleHeight = MavioDialogLayout.titleHeight
    static let titleMessageGap = MavioDialogLayout.titleMessageGap
    static let messageFontSize = MavioDialogLayout.messageFontSize
    static let messageLineHeight = MavioDialogLayout.messageLineHeight
    static let messageHeight = MavioDialogLayout.messageHeight
    static let messageDeleteGap = MavioDialogLayout.messagePrimaryButtonGap

    static let deleteButtonSize = MavioDialogLayout.primaryButtonSize
    static let deleteButtonCornerRadius = MavioDialogLayout.primaryButtonCornerRadius
    static let deleteLabelFontSize = MavioDialogLayout.primaryLabelFontSize
    static let deleteLabelHeight = MavioDialogLayout.primaryLabelHeight
    static let cancelLabelTopGap = MavioDialogLayout.secondaryLabelTopGap
    static let cancelLabelFontSize = MavioDialogLayout.secondaryLabelFontSize
    static let cancelLabelHeight = MavioDialogLayout.secondaryLabelHeight
    static let cancelHitExpansion = MavioDialogLayout.secondaryHitExpansion

    static let backgroundBlurRadius = MavioDialogLayout.backgroundBlurRadius
    static let backdropOpacity = MavioDialogLayout.maximumBackdropOpacity
    static let initialScale = MavioDialogLayout.initialScale
    static let animationDuration = MavioDialogLayout.animationDuration

    static let cardFill = MavioDialogLayout.cardFill
    static let cardBorder = MavioDialogLayout.cardBorder
    static let deleteFill = MavioDialogLayout.primaryFill
    static let deleteLabel = MavioDialogLayout.primaryLabel
    static let secondaryLabel = MavioDialogLayout.secondaryLabel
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
                .accessibilityIdentifier("mavio.destructive-confirmation.message")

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
                    .contentShape(Rectangle())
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
            .accessibilityIdentifier("mavio.destructive-confirmation.cancel")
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
        .accessibilityElement(children: .contain)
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
