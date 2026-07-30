import SwiftUI

struct LoginRegistrationView: View {
    enum Metrics {
        static let buttonHorizontalPadding: CGFloat = 24
        static let buttonHeight: CGFloat = 56
        static let buttonCornerRadius: CGFloat = 30
        static let signupButtonBottomPadding: CGFloat = 16
        static let textHorizontalPadding: CGFloat = 32
        static let subtitleLineSpacing: CGFloat = 4
        static let subtitleBottomPadding: CGFloat = 32
        static let titleBottomPadding: CGFloat = 14
        static let logoBottomPadding: CGFloat = 36
        static let logoSize: CGFloat = 84
        static let signupShadowOpacity = 0.14
        static let signupShadowYOffset: CGFloat = 10
        static let signupShadowRadius: CGFloat = 32
        static let orHeight: CGFloat = 16
        static let orVerticalSpacing: CGFloat = 16
        static let orDividerTextSpacing: CGFloat = 9
        static let orDividerHeight: CGFloat = 1
        static let orDividerOpacity = 0.05
        static let appleButtonHeight: CGFloat = 56
        static let appleButtonBottomPadding: CGFloat = 26
        static let appleButtonCornerRadius: CGFloat = 32
        static let appleIconSize: CGFloat = 16
        static let appleIconTextSpacing: CGFloat = 12

        static func buttonWidth(in containerWidth: CGFloat) -> CGFloat {
            max(0, containerWidth - buttonHorizontalPadding * 2)
        }
    }

    enum Copy {
        static let title = "Skip the dead time.\nReview every clip faster."
        static let subtitle = "Turn long tennis videos into easy-to-review clips, automatically."
        static let or = "or"
        static let continueWithApple = "Continue with Apple"
    }

    var onGetStarted: () -> Void = {}
    var onSignUp: () -> Void = {}
    var onLogin: () -> Void = {}
    var onApple: () -> Void = {}
    var appleIsSubmitting = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                MavioUI.Colors.background
                    .ignoresSafeArea()

                Image(MavioUI.Assets.loginRegistrationBackground)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: 0)

                        Image(MavioUI.Assets.logo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: Metrics.logoSize, height: Metrics.logoSize)
                            .padding(.leading, Metrics.textHorizontalPadding)
                            .padding(.bottom, Metrics.logoBottomPadding)

                        gradientTitle
                            .padding(.horizontal, Metrics.textHorizontalPadding)
                            .padding(.bottom, Metrics.titleBottomPadding)

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                            .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                            .multilineTextAlignment(.leading)
                            .lineSpacing(Metrics.subtitleLineSpacing)
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Metrics.textHorizontalPadding)
                            .padding(.bottom, Metrics.subtitleBottomPadding)

                        Button(action: onSignUp) {
                            MavioPrimaryButtonContent(title: "Sign up")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mavio.auth.landing.sign-up")
                        .padding(.trailing, Metrics.buttonHorizontalPadding)
                        .padding(.leading, Metrics.buttonHorizontalPadding)
                        .padding(.bottom, Metrics.signupButtonBottomPadding)

                        Button(action: onLogin) {
                            LoginRegistrationButtonContent(title: "Log in", kind: .login)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mavio.auth.landing.log-in")
                        .padding(.trailing, Metrics.buttonHorizontalPadding)
                        .padding(.leading, Metrics.buttonHorizontalPadding)
                        .padding(.bottom, Metrics.orVerticalSpacing)

                        HStack(spacing: Metrics.orDividerTextSpacing) {
                            orDivider

                            Text(Copy.or)
                                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                                .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))

                            orDivider
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: Metrics.orHeight)
                        .padding(.horizontal, Metrics.buttonHorizontalPadding)
                        .padding(.bottom, Metrics.orVerticalSpacing)

                        Button(action: onApple) {
                            HStack(spacing: Metrics.appleIconTextSpacing) {
                                Image(MavioUI.Assets.logoApple)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: Metrics.appleIconSize, height: Metrics.appleIconSize)

                                Text(Copy.continueWithApple)
                                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                                    .foregroundStyle(MavioUI.Colors.textPrimary)
                                    .lineLimit(nil)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: Metrics.appleButtonHeight)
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
                        .accessibilityIdentifier("mavio.auth.landing.apple")
                        .disabled(appleIsSubmitting)
                        .padding(.horizontal, Metrics.buttonHorizontalPadding)
                        .padding(.bottom, Metrics.appleButtonBottomPadding)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height, alignment: .bottomLeading)
                }
                .scrollIndicators(.hidden)
            }
            .accessibilityIdentifier("mavio.auth.landing.screen")
        }
    }

    private var orDivider: some View {
        Rectangle()
            .fill(MavioUI.Colors.textPrimary.opacity(Metrics.orDividerOpacity))
            .frame(height: Metrics.orDividerHeight)
    }

    private var gradientTitle: some View {
        Text(Copy.title)
            .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.display, weight: .bold))
            .multilineTextAlignment(.leading)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.clear)
            .overlay(alignment: .leading) {
                LinearGradient(
                    colors: [
                        MavioUI.Colors.textPrimary,
                        MavioUI.Colors.textPrimary.opacity(0.5)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .mask {
                    Text(Copy.title)
                        .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.display, weight: .bold))
                        .multilineTextAlignment(.leading)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
    }
}

private struct LoginRegistrationButtonContent: View {
    enum Kind {
        case login
        case signup
    }

    let title: String
    let kind: Kind

    var body: some View {
        Text(title)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout, weight: .semibold))
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity)
            .frame(height: LoginRegistrationView.Metrics.buttonHeight)
            .background {
                RoundedRectangle(cornerRadius: LoginRegistrationView.Metrics.buttonCornerRadius)
                    .fill(fillColor)
            }
            .overlay {
                if kind == .login {
                    RoundedRectangle(cornerRadius: LoginRegistrationView.Metrics.buttonCornerRadius)
                        .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: LoginRegistrationView.Metrics.buttonCornerRadius))
            .shadow(
                color: shadowColor,
                radius: LoginRegistrationView.Metrics.signupShadowRadius,
                x: 0,
                y: LoginRegistrationView.Metrics.signupShadowYOffset
            )
    }

    private var fillColor: Color {
        switch kind {
        case .login:
            MavioUI.Colors.inputFill
        case .signup:
            MavioUI.Colors.primary
        }
    }

    private var textColor: Color {
        switch kind {
        case .login:
            MavioUI.Colors.textPrimary
        case .signup:
            MavioUI.Colors.buttonText
        }
    }

    private var shadowColor: Color {
        switch kind {
        case .login:
            .clear
        case .signup:
            MavioUI.Colors.primary.opacity(LoginRegistrationView.Metrics.signupShadowOpacity)
        }
    }
}
