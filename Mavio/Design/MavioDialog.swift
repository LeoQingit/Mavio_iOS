import SwiftUI

/// Shared geometry and motion for Mavio's custom modal dialogs.
///
/// Mirrors the approved confirmation-card geometry used by the delete and stop
/// confirmations so every in-app prompt reads as one system instead of the iOS
/// default `.alert`.
enum MavioDialogLayout {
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
    static let messagePrimaryButtonGap: CGFloat = 24

    static let primaryButtonSize = CGSize(width: 235, height: 52)
    static let primaryButtonCornerRadius: CGFloat = 26
    static let primaryLabelFontSize: CGFloat = 16
    static let primaryLabelHeight: CGFloat = 20
    static let secondaryLabelTopGap: CGFloat = 24
    static let secondaryLabelFontSize: CGFloat = 14
    static let secondaryLabelHeight: CGFloat = 17
    static let secondaryHitExpansion: CGFloat = 12

    static let backgroundBlurRadius: CGFloat = 8
    static let maximumBackdropOpacity = 0.6
    static let initialScale: CGFloat = 0.96
    static let animationDuration: TimeInterval = 0.2

    static func backdropOpacity(isPresented: Bool) -> Double {
        isPresented ? maximumBackdropOpacity : 0
    }

    static func cardOpacity(isPresented: Bool) -> Double {
        isPresented ? 1 : 0
    }

    static func cardScale(isPresented: Bool) -> CGFloat {
        isPresented ? 1 : initialScale
    }

    static let cardFill = Color(
        red: 18.0 / 255.0,
        green: 18.0 / 255.0,
        blue: 24.0 / 255.0,
        opacity: 0.9
    )
    static let cardBorder = Color.white.opacity(0.05)
    static let primaryFill = Color(
        red: 203.0 / 255.0,
        green: 1,
        blue: 61.0 / 255.0
    )
    static let primaryLabel = Color(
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

/// A custom modal dialog that replaces the iOS system `.alert` for permission
/// and error prompts.
///
/// Presents an emphasized primary action with an optional secondary (text)
/// action, self-animating in on appear and out before invoking a handler so the
/// host can clear its presentation state.
struct MavioDialogView: View {
    let title: String
    let message: String
    let primaryTitle: String
    let onPrimary: () -> Void
    let secondaryTitle: String?
    let onSecondary: (() -> Void)?

    @State private var isPresented = false
    @AccessibilityFocusState private var isTitleFocused: Bool

    init(
        title: String,
        message: String,
        primaryTitle: String,
        onPrimary: @escaping () -> Void,
        secondaryTitle: String? = nil,
        onSecondary: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.primaryTitle = primaryTitle
        self.onPrimary = onPrimary
        self.secondaryTitle = secondaryTitle
        self.onSecondary = onSecondary
    }

    var body: some View {
        ZStack {
            Color.black
                .opacity(MavioDialogLayout.backdropOpacity(isPresented: isPresented))
                .ignoresSafeArea()
                .contentShape(Rectangle())

            card
                .opacity(MavioDialogLayout.cardOpacity(isPresented: isPresented))
                .scaleEffect(MavioDialogLayout.cardScale(isPresented: isPresented))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            .easeInOut(duration: MavioDialogLayout.animationDuration),
            value: isPresented
        )
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismissWithCancel() }
        .accessibilityIdentifier("mavio.dialog.modal")
        .onAppear {
            isPresented = true
            isTitleFocused = true
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(MavioUI.Typography.inter(MavioDialogLayout.titleFontSize, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(
                    width: MavioDialogLayout.primaryButtonSize.width,
                    height: MavioDialogLayout.titleHeight
                )
                .padding(.top, MavioDialogLayout.contentInset)
                .accessibilityHeading(.h1)
                .accessibilityFocused($isTitleFocused)
                .accessibilityIdentifier("mavio.dialog.title")

            Text(message)
                .font(MavioUI.Typography.inter(MavioDialogLayout.messageFontSize))
                .foregroundStyle(MavioDialogLayout.secondaryLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(
                    width: MavioDialogLayout.primaryButtonSize.width,
                    height: MavioDialogLayout.messageHeight,
                    alignment: .top
                )
                .padding(.top, MavioDialogLayout.titleMessageGap)
                .accessibilityIdentifier("mavio.dialog.message")

            Button {
                dismiss(perform: onPrimary)
            } label: {
                Text(primaryTitle)
                    .font(
                        MavioUI.Typography.inter(
                            MavioDialogLayout.primaryLabelFontSize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(MavioDialogLayout.primaryLabel)
                    .frame(height: MavioDialogLayout.primaryLabelHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(
                width: MavioDialogLayout.primaryButtonSize.width,
                height: MavioDialogLayout.primaryButtonSize.height
            )
            .background(MavioDialogLayout.primaryFill)
            .clipShape(
                RoundedRectangle(cornerRadius: MavioDialogLayout.primaryButtonCornerRadius)
            )
            .padding(.top, MavioDialogLayout.messagePrimaryButtonGap)
            .accessibilityIdentifier("mavio.dialog.primary")

            if let secondaryTitle {
                Button {
                    dismiss(perform: onSecondary ?? {})
                } label: {
                    Text(secondaryTitle)
                        .font(MavioUI.Typography.inter(MavioDialogLayout.secondaryLabelFontSize))
                        .foregroundStyle(MavioDialogLayout.secondaryLabel)
                        .frame(height: MavioDialogLayout.secondaryLabelHeight)
                        .padding(MavioDialogLayout.secondaryHitExpansion)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(
                    .top,
                    MavioDialogLayout.secondaryLabelTopGap - MavioDialogLayout.secondaryHitExpansion
                )
                .accessibilityIdentifier("mavio.dialog.secondary")
            }
        }
        .frame(
            width: MavioDialogLayout.cardSize.width,
            height: MavioDialogLayout.cardSize.height,
            alignment: .top
        )
        .background {
            RoundedRectangle(cornerRadius: MavioDialogLayout.cardCornerRadius)
                .fill(MavioDialogLayout.cardFill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: MavioDialogLayout.cardCornerRadius)
                .strokeBorder(
                    MavioDialogLayout.cardBorder,
                    lineWidth: MavioDialogLayout.cardBorderWidth
                )
        }
    }

    private func dismissWithCancel() {
        dismiss(perform: onSecondary ?? onPrimary)
    }

    private func dismiss(perform action: @escaping () -> Void) {
        guard isPresented else { return }
        isPresented = false
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(MavioDialogLayout.animationDuration))
            action()
        }
    }
}
