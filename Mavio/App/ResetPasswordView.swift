import SwiftUI

struct ResetPasswordView: View {
    enum Metrics {
        static let codeToPasswordSpacing: CGFloat = 24
        static let passwordFieldSpacing: CGFloat = 16
    }

    enum Copy {
        static let title = "Create a new password"
        static let subtitle = "Enter the six-digit code sent to your email."
        static let newPassword = "New Password"
        static let confirmPassword = "Confirm Password"
        static let submit = "Reset Password"
        static let resend = "Resend code"
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var flowModel: AuthenticationFlowModel

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                MavioUI.Colors.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        backButton
                            .padding(
                                .top,
                                MavioUI.Layout.topPadding(
                                    safeAreaTop: geometry.safeAreaInsets.top
                                )
                            )

                        Text(Copy.title)
                            .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.largeTitle))
                            .foregroundStyle(MavioUI.Colors.primary)
                            .accessibilityIdentifier("mavio.auth.reset.screen")
                            .padding(.top, VerificationCodeView.Metrics.titleTopPadding)

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                            .foregroundStyle(MavioUI.Colors.textPrimaryMuted)
                            .padding(.top, VerificationCodeView.Metrics.subtitleTopPadding)

                        VerificationCodeInput(
                            code: $flowModel.resetCode,
                            accessibilityIdentifier: "mavio.auth.reset.code"
                        )
                            .padding(.top, VerificationCodeView.Metrics.codeTopPadding)

                        ResetPasswordField(
                            password: $flowModel.resetNewPassword,
                            placeholder: Copy.newPassword,
                            accessibilityIdentifier: "mavio.auth.reset.password"
                        )
                        .padding(.top, Metrics.codeToPasswordSpacing)

                        ResetPasswordField(
                            password: $flowModel.resetPasswordConfirmation,
                            placeholder: Copy.confirmPassword,
                            accessibilityIdentifier: "mavio.auth.reset.confirmation"
                        )
                        .padding(.top, Metrics.passwordFieldSpacing)

                        MavioPrimaryButton(
                            title: Copy.submit,
                            cornerRadius: VerificationCodeView.Metrics.submitCornerRadius,
                            action: flowModel.submitPasswordReset
                        )
                        .accessibilityIdentifier("mavio.auth.reset.submit")
                        .frame(height: VerificationCodeView.Metrics.submitHeight)
                        .padding(.top, VerificationCodeView.Metrics.submitTopPadding)
                        .disabled(flowModel.resetIsSubmitting || flowModel.resetIsRequestingCode)

                        resendControl
                            .padding(.top, VerificationCodeView.Metrics.resendTopPadding)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, VerificationCodeView.Metrics.horizontalPadding)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear(perform: flowModel.resetPasswordPageDisappeared)
    }

    private var backButton: some View {
        Button {
            flowModel.passwordResetNavigationDismissed()
            dismiss()
        } label: {
            Image(MavioUI.Assets.iconNavBack)
                .resizable()
                .scaledToFit()
                .frame(
                    width: VerificationCodeView.Metrics.backIconSize,
                    height: VerificationCodeView.Metrics.backIconSize
                )
                .frame(
                    width: VerificationCodeView.Metrics.backButtonSize,
                    height: VerificationCodeView.Metrics.backButtonSize
                )
                .background(MavioUI.Colors.inputFill, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(flowModel.resetIsSubmitting)
    }

    private var resendControl: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = flowModel.resetResendSecondsRemaining()
            Button(action: flowModel.requestPasswordResetCode) {
                Text(seconds > 0 ? "Resend in \(seconds)s" : Copy.resend)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                    .foregroundStyle(seconds > 0 ? MavioUI.Colors.textSecondary : MavioUI.Colors.textPrimaryMuted)
            }
            .buttonStyle(.plain)
            .disabled(seconds > 0 || flowModel.resetIsRequestingCode || flowModel.resetIsSubmitting)
        }
    }
}

private struct ResetPasswordField: View {
    @Binding var password: String
    let placeholder: String
    let accessibilityIdentifier: String
    @State private var isPasswordVisible = false

    var body: some View {
        HStack(spacing: SignUpView.Metrics.fieldIconTextSpacing) {
            Image(MavioUI.Assets.iconInputPassword)
                .resizable()
                .scaledToFit()
                .frame(
                    width: SignUpView.Metrics.fieldIconSize,
                    height: SignUpView.Metrics.fieldIconSize
                )

            Group {
                if isPasswordVisible {
                    TextField("", text: $password, prompt: passwordPrompt)
                        .accessibilityIdentifier(accessibilityIdentifier)
                } else {
                    SecureField("", text: $password, prompt: passwordPrompt)
                        .accessibilityIdentifier(accessibilityIdentifier)
                }
            }
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
            .foregroundStyle(MavioUI.Colors.textPrimary)

            Button {
                isPasswordVisible.toggle()
            } label: {
                Image(isPasswordVisible ? MavioUI.Assets.iconPasswordVisible : MavioUI.Assets.iconPasswordHidden)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: SignUpView.Metrics.passwordToggleSize,
                        height: SignUpView.Metrics.passwordToggleSize
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, SignUpView.Metrics.fieldLeadingPadding)
        .padding(.trailing, SignUpView.Metrics.passwordToggleTrailingPadding)
        .frame(height: SignUpView.Metrics.fieldHeight)
        .background {
            RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
                .fill(MavioUI.Colors.inputFill)
                .overlay {
                    RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
                        .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
                }
        }
    }

    private var passwordPrompt: Text {
        Text(placeholder).foregroundStyle(MavioUI.Colors.textSecondary)
    }
}
