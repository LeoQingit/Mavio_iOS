import SwiftUI

struct SignUpView: View {
    enum Metrics {
        static let backButtonTopPadding: CGFloat = 24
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
        static let orTopPadding: CGFloat = 16
        static let orHeight: CGFloat = 16
        static let appleButtonTopPadding: CGFloat = 16
        static let appleButtonHorizontalPadding: CGFloat = 32
        static let appleButtonHeight: CGFloat = 56
        static let appleButtonCornerRadius: CGFloat = 32
        static let appleIconSize: CGFloat = 16
        static let appleIconTextSpacing: CGFloat = 12
    }

    enum Copy {
        static let title = "Sign up to Volosophy"
        static let usernamePlaceholder = "Username"
        static let emailPlaceholder = "Email"
        static let passwordPlaceholder = "Password"
        static let privacy = "By continuing you agree to our Terms & Conditions and Privacy Policy."
        static let terms = "Terms & Conditions"
        static let privacyPolicy = "Privacy Policy"
        static let createAccount = "Create account"
        static let or = "or"
        static let signUpWithApple = "Sign up with Apple"
    }

    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var didCreateAccount = false
    var onGetStarted: () -> Void = {}

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                MavioUI.Colors.background
                    .ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    backButton
                        .padding(.top, geometry.safeAreaInsets.top + Metrics.backButtonTopPadding)
                        .padding(.leading, Metrics.backButtonLeading)

                    Text(Copy.title)
                        .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.title))
                        .foregroundStyle(MavioUI.Colors.primary)
                        .frame(height: Metrics.titleHeight, alignment: .leading)
                        .padding(.top, Metrics.titleTopPadding)
                        .padding(.horizontal, Metrics.titleHorizontalPadding)
                        .padding(.bottom, Metrics.titleBottomPadding)

                    SignUpInputField(
                        text: $username,
                        placeholder: Copy.usernamePlaceholder,
                        iconName: MavioUI.Assets.iconInputUser
                    )
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    SignUpInputField(
                        text: $email,
                        placeholder: Copy.emailPlaceholder,
                        iconName: MavioUI.Assets.iconInputEmail
                    )
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .padding(.top, Metrics.fieldSpacing)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    SignUpPasswordField(
                        password: $password,
                        isPasswordVisible: $isPasswordVisible
                    )
                    .padding(.top, Metrics.fieldSpacing)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    Text(privacyText)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.captionSmall))
                        .lineSpacing(Metrics.privacyLineSpacing)
                        .frame(maxWidth: .infinity, minHeight: Metrics.privacyHeight, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Metrics.privacyTopPadding)
                        .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    MavioPrimaryButton(
                        title: Copy.createAccount,
                        cornerRadius: Metrics.createButtonCornerRadius,
                        action: submitRegistrationForUITest
                    )
                        .frame(height: Metrics.createButtonHeight)
                        .padding(.top, Metrics.createButtonTopPadding)
                        .padding(.horizontal, Metrics.createButtonHorizontalPadding)

                    Text(Copy.or)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                        .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .frame(height: Metrics.orHeight)
                        .padding(.top, Metrics.orTopPadding)

                    appleButton
                        .padding(.top, Metrics.appleButtonTopPadding)
                        .padding(.horizontal, Metrics.appleButtonHorizontalPadding)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $didCreateAccount) {
            SignUpSuccessView(onGetStarted: onGetStarted)
        }
    }

    private func submitRegistrationForUITest() {
        // Temporary UI-test seam. Replace with the real registration success callback later.
        didCreateAccount = true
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

    private var appleButton: some View {
        Button(action: {}) {
            HStack(spacing: Metrics.appleIconTextSpacing) {
                Image(MavioUI.Assets.logoApple)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.appleIconSize, height: Metrics.appleIconSize)

                Text(Copy.signUpWithApple)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Metrics.appleButtonHeight)
            .background {
                RoundedRectangle(cornerRadius: Metrics.appleButtonCornerRadius)
                    .fill(MavioUI.Colors.inputFill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.appleButtonCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.appleButtonCornerRadius))
        }
        .buttonStyle(.plain)
    }

    private var privacyText: AttributedString {
        var text = AttributedString(Copy.privacy)
        text.foregroundColor = MavioUI.Colors.textSecondary
        text.font = MavioUI.Typography.inter(MavioUI.Typography.Size.captionSmall)

        let highlight = Color(red: 0.85, green: 1, blue: 0.24)
        for linkText in [Copy.terms, Copy.privacyPolicy] {
            if let range = text.range(of: linkText) {
                text[range].foregroundColor = highlight
                text[range].underlineStyle = Text.LineStyle(pattern: .solid, color: highlight)
            }
        }

        return text
    }
}

private struct SignUpInputField: View {
    @Binding var text: String
    let placeholder: String
    let iconName: String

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
                } else {
                    SecureField(
                        "",
                        text: $password,
                        prompt: passwordPrompt
                    )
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
        Text(SignUpView.Copy.passwordPlaceholder)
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
