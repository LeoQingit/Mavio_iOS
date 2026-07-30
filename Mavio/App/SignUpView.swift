import SwiftUI

struct SignUpView: View {
    enum Metrics {
        static let backButtonLeading: CGFloat = 32
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 18
        static let titleTopPadding: CGFloat = 32
        static let titleHorizontalPadding: CGFloat = 32
        static let titleHeight: CGFloat = 27
        static let titleBottomPadding: CGFloat = 32
        static let fieldHorizontalPadding: CGFloat = 32
        static let fieldHeight: CGFloat = 56
        static let fieldCornerRadius: CGFloat = 32
        static let fieldSpacing: CGFloat = 16
        static let fieldIconSize: CGFloat = 18
        static let fieldLeadingPadding: CGFloat = 24
        static let fieldIconTextSpacing: CGFloat = 12
        static let passwordToggleSize: CGFloat = 16
        static let passwordToggleTrailingPadding: CGFloat = 24
        static let privacyTopPadding: CGFloat = 19
        static let privacyHeight: CGFloat = 32
        static let privacyLineSpacing: CGFloat = 4
        static let createButtonTopPadding: CGFloat = 26
        static let createButtonHorizontalPadding: CGFloat = 32
        static let createButtonHeight: CGFloat = 56
        static let createButtonCornerRadius: CGFloat = 30
    }

    enum Copy {
        static let title = "Sign up to Volosophy"
        static let emailPlaceholder = "Email"
        static let passwordPlaceholder = "Password"
        static let confirmPasswordPlaceholder = "Confirm Password"
        static let privacy = "By continuing you agree to our Terms & Conditions and Privacy Policy."
        static let terms = "Terms & Conditions"
        static let termsURL = URL(string: "https://volosophy.ai/terms-of-service")!
        static let privacyPolicy = "Privacy Policy"
        static let privacyPolicyURL = termsURL
        static let createAccount = "Create account"
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var flowModel: AuthenticationFlowModel
    @State private var isPasswordVisible = false
    @State private var isPasswordConfirmationVisible = false
    var onGetStarted: () -> Void = {}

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
                        .accessibilityIdentifier("mavio.auth.signup.screen")
                        .frame(height: Metrics.titleHeight, alignment: .leading)
                        .padding(.top, Metrics.titleTopPadding)
                        .padding(.horizontal, Metrics.titleHorizontalPadding)
                        .padding(.bottom, Metrics.titleBottomPadding)

                    SignUpInputField(
                        text: $flowModel.registrationEmail,
                        placeholder: Copy.emailPlaceholder,
                        iconName: MavioUI.Assets.iconInputEmail,
                        accessibilityIdentifier: "mavio.auth.signup.email"
                    )
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    SignUpPasswordField(
                        password: $flowModel.registrationPassword,
                        placeholder: Copy.passwordPlaceholder,
                        accessibilityIdentifier: "mavio.auth.signup.password",
                        isPasswordVisible: $isPasswordVisible
                    )
                    .padding(.top, Metrics.fieldSpacing)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    SignUpPasswordField(
                        password: $flowModel.registrationPasswordConfirmation,
                        placeholder: Copy.confirmPasswordPlaceholder,
                        accessibilityIdentifier: "mavio.auth.signup.password-confirmation",
                        isPasswordVisible: $isPasswordConfirmationVisible
                    )
                    .padding(.top, Metrics.fieldSpacing)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    Text(privacyText)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.overline))
                        .lineSpacing(Metrics.privacyLineSpacing)
                        .frame(maxWidth: .infinity, minHeight: Metrics.privacyHeight, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Metrics.privacyTopPadding)
                        .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    MavioPrimaryButton(
                        title: Copy.createAccount,
                        cornerRadius: Metrics.createButtonCornerRadius,
                        action: flowModel.requestRegistrationCode
                    )
                        .accessibilityIdentifier("mavio.auth.signup.submit")
                        .frame(height: Metrics.createButtonHeight)
                        .padding(.top, Metrics.createButtonTopPadding)
                        .padding(.horizontal, Metrics.createButtonHorizontalPadding)
                        .disabled(flowModel.registrationIsRequestingCode)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: registrationNavigationBinding) {
            VerificationCodeView(flowModel: flowModel, onGetStarted: onGetStarted)
        }
        .onDisappear(perform: flowModel.signUpPageDisappeared)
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

    private var registrationNavigationBinding: Binding<Bool> {
        Binding(
            get: { flowModel.registrationDestination != nil },
            set: { isPresented in
                if !isPresented {
                    flowModel.registrationNavigationDismissed()
                }
            }
        )
    }

    private var privacyText: AttributedString {
        var text = AttributedString(Copy.privacy)
        text.foregroundColor = MavioUI.Colors.textSecondary
        text.font = MavioUI.Typography.inter(MavioUI.Typography.Size.caption)

        let highlight = Color(red: 0.85, green: 1, blue: 0.24)
        for linkText in [Copy.terms, Copy.privacyPolicy] {
            if let range = text.range(of: linkText) {
                text[range].foregroundColor = highlight
                text[range].underlineStyle = Text.LineStyle(pattern: .solid, color: highlight)
            }
        }

        if let range = text.range(of: Copy.terms) {
            text[range].link = Copy.termsURL
        }
        if let range = text.range(of: Copy.privacyPolicy) {
            text[range].link = Copy.privacyPolicyURL
        }

        return text
    }
}

private struct SignUpInputField: View {
    @Binding var text: String
    let placeholder: String
    let iconName: String
    let accessibilityIdentifier: String

    var body: some View {
        HStack(spacing: SignUpView.Metrics.fieldIconTextSpacing) {
            Image(iconName)
                .resizable()
                .scaledToFit()
                .frame(
                    width: SignUpView.Metrics.fieldIconSize,
                    height: SignUpView.Metrics.fieldIconSize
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
        .padding(.leading, SignUpView.Metrics.fieldLeadingPadding)
        .padding(.trailing, SignUpView.Metrics.fieldLeadingPadding)
        .frame(height: SignUpView.Metrics.fieldHeight)
        .background(fieldBackground)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }
}

private struct SignUpPasswordField: View {
    @Binding var password: String
    let placeholder: String
    let accessibilityIdentifier: String
    @Binding var isPasswordVisible: Bool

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
                    TextField(
                        "",
                        text: $password,
                        prompt: passwordPrompt
                    )
                    .accessibilityIdentifier(accessibilityIdentifier)
                } else {
                    SecureField(
                        "",
                        text: $password,
                        prompt: passwordPrompt
                    )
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
        .background(fieldBackground)
    }

    private var passwordPrompt: Text {
        Text(placeholder)
            .foregroundStyle(MavioUI.Colors.textSecondary)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: SignUpView.Metrics.fieldCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }
}
