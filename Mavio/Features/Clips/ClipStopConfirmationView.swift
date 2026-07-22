import SwiftUI

enum ClipStopScope: Equatable {
    case currentBatch
    case allAndLeave
}

struct ClipStopRequest: Identifiable, Equatable {
    let id: UUID
    let batchID: UUID
    let operation: ClipTaskOperation
    let scope: ClipStopScope

    init(
        id: UUID = UUID(),
        batchID: UUID,
        operation: ClipTaskOperation,
        scope: ClipStopScope
    ) {
        self.id = id
        self.batchID = batchID
        self.operation = operation
        self.scope = scope
    }
}

enum ClipStopCopy {
    static func title(for operation: ClipTaskOperation) -> String {
        switch operation {
        case .download:
            "Stop downloading?"
        case .delete:
            "Stop deleting?"
        case .stitch:
            "Stop creating video?"
        }
    }

    static func message(for operation: ClipTaskOperation) -> String {
        switch operation {
        case .download:
            "Your download is still in progress. Are you sure you want to stop?"
        case .delete:
            "Your deletion is still in progress. Are you sure you want to stop?"
        case .stitch:
            "Your video is still being created. Are you sure you want to stop?"
        }
    }
}

enum ClipStopConfirmationAction {
    case continueTask
    case stop

    func perform(
        request: ClipStopRequest,
        onContinue: (ClipStopRequest) -> Void,
        onStop: (ClipStopRequest) -> Void
    ) {
        switch self {
        case .continueTask:
            onContinue(request)
        case .stop:
            onStop(request)
        }
    }
}

/// Stop-confirmation geometry, motion, and palette.
///
/// A thin alias over ``MavioDialogLayout`` — the single source of truth for the
/// approved confirmation-card values — re-exposing the members this feature (and
/// `ClipStopConfirmationTests`) reference, including the presentation helpers.
enum ClipStopConfirmationLayout {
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
    static let messagePrimaryButtonGap = MavioDialogLayout.messagePrimaryButtonGap

    static let primaryButtonSize = MavioDialogLayout.primaryButtonSize
    static let primaryButtonCornerRadius = MavioDialogLayout.primaryButtonCornerRadius
    static let primaryLabelFontSize = MavioDialogLayout.primaryLabelFontSize
    static let primaryLabelHeight = MavioDialogLayout.primaryLabelHeight
    static let secondaryLabelTopGap = MavioDialogLayout.secondaryLabelTopGap
    static let secondaryLabelFontSize = MavioDialogLayout.secondaryLabelFontSize
    static let secondaryLabelHeight = MavioDialogLayout.secondaryLabelHeight
    static let secondaryHitExpansion = MavioDialogLayout.secondaryHitExpansion

    static let backgroundBlurRadius = MavioDialogLayout.backgroundBlurRadius
    static let maximumBackdropOpacity = MavioDialogLayout.maximumBackdropOpacity
    static let initialScale = MavioDialogLayout.initialScale
    static let animationDuration = MavioDialogLayout.animationDuration

    static func backdropOpacity(isPresented: Bool) -> Double {
        MavioDialogLayout.backdropOpacity(isPresented: isPresented)
    }

    static func cardOpacity(isPresented: Bool) -> Double {
        MavioDialogLayout.cardOpacity(isPresented: isPresented)
    }

    static func cardScale(isPresented: Bool) -> CGFloat {
        MavioDialogLayout.cardScale(isPresented: isPresented)
    }

    static let cardFill = MavioDialogLayout.cardFill
    static let cardBorder = MavioDialogLayout.cardBorder
    static let primaryFill = MavioDialogLayout.primaryFill
    static let primaryLabel = MavioDialogLayout.primaryLabel
    static let secondaryLabel = MavioDialogLayout.secondaryLabel
}

struct ClipStopConfirmationView: View {
    let request: ClipStopRequest
    let onContinue: (ClipStopRequest) -> Void
    let onStop: (ClipStopRequest) -> Void
    @State private var isPresented = false

    var body: some View {
        ZStack {
            Color.black
                .opacity(ClipStopConfirmationLayout.backdropOpacity(isPresented: isPresented))
                .ignoresSafeArea()

            card
                .opacity(ClipStopConfirmationLayout.cardOpacity(isPresented: isPresented))
                .scaleEffect(ClipStopConfirmationLayout.cardScale(isPresented: isPresented))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            .easeInOut(duration: ClipStopConfirmationLayout.animationDuration),
            value: isPresented
        )
        .onAppear {
            isPresented = true
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            Text(ClipStopCopy.title(for: request.operation))
                .font(MavioUI.Typography.inter(ClipStopConfirmationLayout.titleFontSize, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(
                    width: ClipStopConfirmationLayout.primaryButtonSize.width,
                    height: ClipStopConfirmationLayout.titleHeight
                )
                .padding(.top, ClipStopConfirmationLayout.contentInset)

            Text(ClipStopCopy.message(for: request.operation))
                .font(MavioUI.Typography.inter(ClipStopConfirmationLayout.messageFontSize))
                .foregroundStyle(ClipStopConfirmationLayout.secondaryLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(
                    width: ClipStopConfirmationLayout.primaryButtonSize.width,
                    height: ClipStopConfirmationLayout.messageHeight,
                    alignment: .top
                )
                .padding(.top, ClipStopConfirmationLayout.titleMessageGap)

            Button {
                dismiss {
                    ClipStopConfirmationAction.continueTask.perform(
                        request: request,
                        onContinue: onContinue,
                        onStop: onStop
                    )
                }
            } label: {
                Text("Continue")
                    .font(
                        MavioUI.Typography.inter(
                            ClipStopConfirmationLayout.primaryLabelFontSize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(ClipStopConfirmationLayout.primaryLabel)
                    .frame(height: ClipStopConfirmationLayout.primaryLabelHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(
                width: ClipStopConfirmationLayout.primaryButtonSize.width,
                height: ClipStopConfirmationLayout.primaryButtonSize.height
            )
            .background(ClipStopConfirmationLayout.primaryFill)
            .clipShape(
                RoundedRectangle(cornerRadius: ClipStopConfirmationLayout.primaryButtonCornerRadius)
            )
            .padding(.top, ClipStopConfirmationLayout.messagePrimaryButtonGap)

            Button {
                dismiss {
                    ClipStopConfirmationAction.stop.perform(
                        request: request,
                        onContinue: onContinue,
                        onStop: onStop
                    )
                }
            } label: {
                Text("Stop")
                    .font(MavioUI.Typography.inter(ClipStopConfirmationLayout.secondaryLabelFontSize))
                    .foregroundStyle(ClipStopConfirmationLayout.secondaryLabel)
                    .frame(height: ClipStopConfirmationLayout.secondaryLabelHeight)
                    .padding(ClipStopConfirmationLayout.secondaryHitExpansion)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .top,
                ClipStopConfirmationLayout.secondaryLabelTopGap
                    - ClipStopConfirmationLayout.secondaryHitExpansion
            )
        }
        .frame(
            width: ClipStopConfirmationLayout.cardSize.width,
            height: ClipStopConfirmationLayout.cardSize.height,
            alignment: .top
        )
        .background {
            RoundedRectangle(cornerRadius: ClipStopConfirmationLayout.cardCornerRadius)
                .fill(ClipStopConfirmationLayout.cardFill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: ClipStopConfirmationLayout.cardCornerRadius)
                .strokeBorder(
                    ClipStopConfirmationLayout.cardBorder,
                    lineWidth: ClipStopConfirmationLayout.cardBorderWidth
                )
        }
    }

    private func dismiss(perform action: @escaping () -> Void) {
        guard isPresented else { return }
        isPresented = false
        Task { @MainActor in
            try? await Task.sleep(
                for: .seconds(ClipStopConfirmationLayout.animationDuration)
            )
            action()
        }
    }
}
