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

enum ClipStopConfirmationLayout {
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
