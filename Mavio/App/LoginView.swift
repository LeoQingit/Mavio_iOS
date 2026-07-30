import SwiftUI

struct LoginView: View {
    enum Metrics {
        static let backButtonLeading: CGFloat = 32
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 18
        static let titleTopPadding: CGFloat = 32
        static let titleHorizontalPadding: CGFloat = 32
        static let titleHeight: CGFloat = 27
        static let subtitleTopPadding: CGFloat = 8
        static let subtitleHeight: CGFloat = 16
        static let subtitleBottomPadding: CGFloat = 32
        static let fieldHorizontalPadding: CGFloat = 32
        static let fieldHeight: CGFloat = 56
        static let fieldCornerRadius: CGFloat = 32
        static let fieldSpacing: CGFloat = 16
        static let fieldIconSize: CGFloat = 18
        static let fieldLeadingPadding: CGFloat = 24
        static let fieldIconTextSpacing: CGFloat = 12
        static let passwordToggleSize: CGFloat = 16
        static let passwordToggleTrailingPadding: CGFloat = 24
        static let loginButtonTopPadding: CGFloat = 32
        static let loginButtonHorizontalPadding: CGFloat = 32
        static let loginButtonHeight: CGFloat = 56
        static let loginButtonCornerRadius: CGFloat = 30
        static let forgotPasswordTopPadding: CGFloat = 34
        static let forgotPasswordHeight: CGFloat = 20
    }

    enum Copy {
        static let title = "Welcome back"
        static let subtitle = "Sign in to review your clipped sessions."
        static let emailPlaceholder = "Email"
        static let passwordPlaceholder = "Password"
        static let login = "Log In"
        static let forgotPassword = "Forgot password?"
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var flowModel: AuthenticationFlowModel
    @State private var isPasswordVisible = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                MavioUI.Colors.background
                    .ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    backButton
                        .padding(
                            .top,
                            MavioUI.Layout.topPadding(safeAreaTop: geometry.safeAreaInsets.top)
                        )
                        .padding(.leading, Metrics.backButtonLeading)

                    Text(Copy.title)
                        .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.largeTitle))
                        .foregroundStyle(MavioUI.Colors.primary)
                        .accessibilityIdentifier("mavio.auth.login.screen")
                        .frame(height: Metrics.titleHeight, alignment: .leading)
                        .padding(.top, Metrics.titleTopPadding)
                        .padding(.horizontal, Metrics.titleHorizontalPadding)

                    Text(Copy.subtitle)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                        .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                        .frame(height: Metrics.subtitleHeight, alignment: .leading)
                        .padding(.top, Metrics.subtitleTopPadding)
                        .padding(.horizontal, Metrics.titleHorizontalPadding)
                        .padding(.bottom, Metrics.subtitleBottomPadding)

                    LoginInputField(
                        text: $flowModel.loginEmail,
                        placeholder: Copy.emailPlaceholder,
                        iconName: MavioUI.Assets.iconInputEmail,
                        accessibilityIdentifier: "mavio.auth.login.email"
                    )
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    LoginPasswordField(
                        password: $flowModel.loginPassword,
                        isPasswordVisible: $isPasswordVisible
                    )
                    .padding(.top, Metrics.fieldSpacing)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    MavioPrimaryButton(
                        title: Copy.login,
                        cornerRadius: Metrics.loginButtonCornerRadius,
                        action: flowModel.submitLogin
                    )
                        .accessibilityIdentifier("mavio.auth.login.submit")
                        .frame(height: Metrics.loginButtonHeight)
                        .padding(.top, Metrics.loginButtonTopPadding)
                        .padding(.horizontal, Metrics.loginButtonHorizontalPadding)
                        .disabled(flowModel.loginIsSubmitting)

                    Button(action: flowModel.showForgotPassword) {
                        Text(forgotPasswordText)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                            .frame(maxWidth: .infinity)
                            .frame(height: Metrics.forgotPasswordHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mavio.auth.login.forgot")
                    .padding(.top, Metrics.forgotPasswordTopPadding)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear(perform: flowModel.loginPageDisappeared)
    }

    private var backButton: some View {
        Button {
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
    }

    private var forgotPasswordText: AttributedString {
        var text = AttributedString(Copy.forgotPassword)
        text.foregroundColor = MavioUI.Colors.textSecondary
        text.underlineStyle = Text.LineStyle(pattern: .solid, color: MavioUI.Colors.textSecondary)
        return text
    }
}

struct LoginInputField: View {
    @Binding var text: String
    let placeholder: String
    let iconName: String
    let accessibilityIdentifier: String

    var body: some View {
        HStack(spacing: LoginView.Metrics.fieldIconTextSpacing) {
            Image(iconName)
                .resizable()
                .scaledToFit()
                .frame(
                    width: LoginView.Metrics.fieldIconSize,
                    height: LoginView.Metrics.fieldIconSize
                )

            TextField(
                "",
                text: $text,
                prompt: Text(placeholder)
                    .foregroundStyle(MavioUI.Colors.textSecondary)
            )
            .accessibilityIdentifier(accessibilityIdentifier)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
            .foregroundStyle(MavioUI.Colors.textPrimary)
        }
        .padding(.leading, LoginView.Metrics.fieldLeadingPadding)
        .padding(.trailing, LoginView.Metrics.fieldLeadingPadding)
        .frame(height: LoginView.Metrics.fieldHeight)
        .background(fieldBackground)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }
}

private struct LoginPasswordField: View {
    @Binding var password: String
    @Binding var isPasswordVisible: Bool

    var body: some View {
        HStack(spacing: LoginView.Metrics.fieldIconTextSpacing) {
            Image(MavioUI.Assets.iconInputPassword)
                .resizable()
                .scaledToFit()
                .frame(
                    width: LoginView.Metrics.fieldIconSize,
                    height: LoginView.Metrics.fieldIconSize
                )

            Group {
                if isPasswordVisible {
                    TextField(
                        "",
                        text: $password,
                        prompt: passwordPrompt
                    )
                    .accessibilityIdentifier("mavio.auth.login.password")
                } else {
                    SecureField(
                        "",
                        text: $password,
                        prompt: passwordPrompt
                    )
                    .accessibilityIdentifier("mavio.auth.login.password")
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
                        width: LoginView.Metrics.passwordToggleSize,
                        height: LoginView.Metrics.passwordToggleSize
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, LoginView.Metrics.fieldLeadingPadding)
        .padding(.trailing, LoginView.Metrics.passwordToggleTrailingPadding)
        .frame(height: LoginView.Metrics.fieldHeight)
        .background(fieldBackground)
    }

    private var passwordPrompt: Text {
        Text(LoginView.Copy.passwordPlaceholder)
            .foregroundStyle(MavioUI.Colors.textSecondary)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: LoginView.Metrics.fieldCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }
}
