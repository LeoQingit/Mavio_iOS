import SwiftUI

struct ResetPasswordView: View {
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
                            .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.title))
                            .foregroundStyle(MavioUI.Colors.primary)
                            .padding(.top, VerificationCodeView.Metrics.titleTopPadding)

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                            .foregroundStyle(MavioUI.Colors.textSecondary)
                            .padding(.top, VerificationCodeView.Metrics.subtitleTopPadding)

                        VerificationCodeInput(code: $flowModel.resetCode)
                            .padding(.top, VerificationCodeView.Metrics.codeTopPadding)

                        ResetPasswordField(
                            password: $flowModel.resetNewPassword,
                            placeholder: Copy.newPassword
                        )
                        .padding(.top, LoginView.Metrics.fieldSpacing)

                        ResetPasswordField(
                            password: $flowModel.resetPasswordConfirmation,
                            placeholder: Copy.confirmPassword
                        )
                        .padding(.top, LoginView.Metrics.fieldSpacing)

                        MavioPrimaryButton(
                            title: Copy.submit,
                            cornerRadius: VerificationCodeView.Metrics.submitCornerRadius,
                            action: flowModel.submitPasswordReset
                        )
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
                    .foregroundStyle(MavioUI.Colors.textSecondary)
            }
            .buttonStyle(.plain)
            .disabled(seconds > 0 || flowModel.resetIsRequestingCode || flowModel.resetIsSubmitting)
        }
    }
}

private struct ResetPasswordField: View {
    @Binding var password: String
    let placeholder: String

    var body: some View {
        HStack(spacing: LoginView.Metrics.fieldIconTextSpacing) {
            Image(MavioUI.Assets.iconInputPassword)
                .resizable()
                .scaledToFit()
                .frame(width: LoginView.Metrics.fieldIconSize, height: LoginView.Metrics.fieldIconSize)

            SecureField(
                "",
                text: $password,
                prompt: Text(placeholder).foregroundStyle(MavioUI.Colors.textSecondary)
            )
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
            .foregroundStyle(MavioUI.Colors.textPrimary)
        }
        .padding(.horizontal, LoginView.Metrics.fieldLeadingPadding)
        .frame(height: LoginView.Metrics.fieldHeight)
        .background {
            RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
                .fill(MavioUI.Colors.inputFill)
                .overlay {
                    RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
                        .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
                }
        }
    }
}
