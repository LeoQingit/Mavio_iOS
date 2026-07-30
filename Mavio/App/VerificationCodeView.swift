import SwiftUI

struct VerificationCodeView: View {
    enum Context {
        case registration
        case passwordReset
    }

    enum Metrics {
        static let codeBoxCount = 6
        static let horizontalPadding: CGFloat = 32
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 18
        static let titleTopPadding: CGFloat = 32
        static let subtitleTopPadding: CGFloat = 12
        static let codeTopPadding: CGFloat = 32
        static let codeBoxWidth: CGFloat = 44
        static let codeBoxHeight: CGFloat = 48
        static let codeBoxCornerRadius: CGFloat = 8
        static let submitTopPadding: CGFloat = 32
        static let submitHeight: CGFloat = 56
        static let submitCornerRadius: CGFloat = 30
        static let resendTopPadding: CGFloat = 34
    }

    enum Copy {
        static let title = "Verify your email"
        static let subtitle = "Enter the six-digit code sent to your email."
        static let submit = "Verify"
        static let resend = "Resend code"
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var flowModel: AuthenticationFlowModel
    let onGetStarted: () -> Void
    let context: Context

    init(
        flowModel: AuthenticationFlowModel,
        onGetStarted: @escaping () -> Void,
        context: Context = .registration
    ) {
        self.flowModel = flowModel
        self.onGetStarted = onGetStarted
        self.context = context
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                MavioUI.Colors.background
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        backButton
                            .padding(
                                .top,
                                MavioUI.Layout.topPadding(safeAreaTop: geometry.safeAreaInsets.top)
                            )

                        Text(Copy.title)
                            .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.largeTitle))
                            .foregroundStyle(MavioUI.Colors.primary)
                            .accessibilityIdentifier(screenIdentifier)
                            .padding(.top, Metrics.titleTopPadding)

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                            .foregroundStyle(MavioUI.Colors.textPrimaryMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Metrics.subtitleTopPadding)

                        codeInput
                            .padding(.top, Metrics.codeTopPadding)

                        MavioPrimaryButton(
                            title: submitTitle,
                            cornerRadius: Metrics.submitCornerRadius,
                            action: submit
                        )
                        .accessibilityIdentifier(submitIdentifier)
                        .accessibilityLabel(Copy.submit)
                        .accessibilityValue(resetCheckIsLoading ? "Loading" : "")
                        .frame(height: Metrics.submitHeight)
                        .padding(.top, Metrics.submitTopPadding)
                        .disabled(isSubmitting)
                        .overlay {
                            if resetCheckIsLoading {
                                ProgressView()
                                    .tint(MavioUI.Colors.buttonText)
                                    .accessibilityIdentifier("mavio.auth.reset.verification.loading")
                            }
                        }

                        resendControl
                            .padding(.top, Metrics.resendTopPadding)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, Metrics.horizontalPadding)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: nextDestinationBinding) {
            switch context {
            case .registration:
                SignUpSuccessView(flowModel: flowModel, onGetStarted: onGetStarted)
            case .passwordReset:
                ResetPasswordView(flowModel: flowModel)
            }
        }
        .onDisappear {
            switch context {
            case .registration:
                flowModel.verificationPageDisappeared()
            case .passwordReset:
                flowModel.resetVerificationPageDisappeared()
            }
        }
    }

    private var resendControl: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = resendSecondsRemaining
            Button {
                resend()
            } label: {
                Text(seconds > 0 ? "Resend in \(seconds)s" : Copy.resend)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                    .foregroundStyle(seconds > 0 ? MavioUI.Colors.textSecondary : MavioUI.Colors.textPrimaryMuted)
            }
            .buttonStyle(.plain)
            .disabled(seconds > 0 || isRequestingCode || isSubmitting)
        }
    }

    private var backButton: some View {
        Button {
            if context == .passwordReset {
                flowModel.passwordResetNavigationDismissed()
            }
            dismiss()
        } label: {
            Image(MavioUI.Assets.iconNavBack)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                .background(MavioUI.Colors.inputFill, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
    }

    @ViewBuilder
    private var codeInput: some View {
        switch context {
        case .registration:
            VerificationCodeInput(
                code: $flowModel.registrationCode,
                accessibilityIdentifier: "mavio.auth.verification.code"
            )
        case .passwordReset:
            VerificationCodeInput(
                code: $flowModel.resetCode,
                accessibilityIdentifier: "mavio.auth.reset.verification.code"
            )
        }
    }

    private var screenIdentifier: String {
        context == .registration
            ? "mavio.auth.verification.screen"
            : "mavio.auth.reset.verification.screen"
    }

    private var submitIdentifier: String {
        context == .registration
            ? "mavio.auth.verification.submit"
            : "mavio.auth.reset.verification.submit"
    }

    private var resetCheckIsLoading: Bool {
        context == .passwordReset && flowModel.resetIsCheckingCode
    }

    private var submitTitle: String {
        resetCheckIsLoading ? "" : Copy.submit
    }

    private var isSubmitting: Bool {
        switch context {
        case .registration:
            flowModel.registrationIsSubmitting
        case .passwordReset:
            flowModel.resetIsCheckingCode
        }
    }

    private var isRequestingCode: Bool {
        context == .registration
            ? flowModel.registrationIsRequestingCode
            : flowModel.resetIsRequestingCode
    }

    private var resendSecondsRemaining: Int {
        context == .registration
            ? flowModel.registrationResendSecondsRemaining()
            : flowModel.resetResendSecondsRemaining()
    }

    private func submit() {
        switch context {
        case .registration:
            flowModel.submitRegistration()
        case .passwordReset:
            flowModel.verifyPasswordResetCode()
        }
    }

    private func resend() {
        switch context {
        case .registration:
            flowModel.requestRegistrationCode()
        case .passwordReset:
            flowModel.requestPasswordResetCode()
        }
    }

    private var nextDestinationBinding: Binding<Bool> {
        Binding(
            get: {
                switch context {
                case .registration:
                    flowModel.registrationDestination == .success
                case .passwordReset:
                    flowModel.resetDestination == .password
                }
            },
            set: { isPresented in
                guard !isPresented, context == .passwordReset,
                      flowModel.resetDestination == .password else { return }
                flowModel.returnToPasswordResetVerification()
            }
        )
    }

}

struct VerificationCodeInput: View {
    @Binding var code: String
    let accessibilityIdentifier: String
    @FocusState private var isCodeFocused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isCodeFocused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(maxWidth: .infinity)
                .frame(height: VerificationCodeView.Metrics.codeBoxHeight)
                .contentShape(Rectangle())
                .opacity(0.02)
                .accessibilityLabel("Verification code")
                .accessibilityValue(code)
                .accessibilityHint("Six digits")
                .accessibilityIdentifier(accessibilityIdentifier)
                .zIndex(1)

            HStack(spacing: 0) {
                ForEach(0..<VerificationCodeView.Metrics.codeBoxCount, id: \.self) { index in
                    Text(digit(at: index))
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.largeTitle))
                        .foregroundStyle(MavioUI.Colors.textPrimary)
                        .frame(
                            width: VerificationCodeView.Metrics.codeBoxWidth,
                            height: VerificationCodeView.Metrics.codeBoxHeight
                        )
                        .background(codeBoxBackground)

                    if index < VerificationCodeView.Metrics.codeBoxCount - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onAppear { isCodeFocused = true }
    }

    private var codeBoxBackground: some View {
        RoundedRectangle(cornerRadius: VerificationCodeView.Metrics.codeBoxCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: VerificationCodeView.Metrics.codeBoxCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }

    private func digit(at index: Int) -> String {
        guard index < code.count else { return "" }
        return String(code[code.index(code.startIndex, offsetBy: index)])
    }
}
