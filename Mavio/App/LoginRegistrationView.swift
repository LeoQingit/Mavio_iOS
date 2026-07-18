import SwiftUI

struct LoginRegistrationView: View {
    enum Metrics {
        static let buttonHorizontalPadding: CGFloat = 24
        static let buttonHeight: CGFloat = 56
        static let buttonCornerRadius: CGFloat = 30
        static let loginButtonBottomPadding: CGFloat = 26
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

        static func buttonWidth(in containerWidth: CGFloat) -> CGFloat {
            max(0, containerWidth - buttonHorizontalPadding * 2)
        }
    }

    enum Copy {
        static let title = "Skip the dead time.\nReview every clip faster."
        static let subtitle = "Turn long tennis videos into easy-to-review clips, automatically."
    }

    var onGetStarted: () -> Void = {}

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

                VStack(alignment: .leading, spacing: 0) {
                    Spacer()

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
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                        .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                        .multilineTextAlignment(.leading)
                        .lineSpacing(Metrics.subtitleLineSpacing)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Metrics.textHorizontalPadding)
                        .padding(.bottom, Metrics.subtitleBottomPadding)

                    NavigationLink {
                        SignUpView(onGetStarted: onGetStarted)
                    } label: {
                        MavioPrimaryButtonContent(title: "Sign up")
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, Metrics.buttonHorizontalPadding)
                    .padding(.leading, Metrics.buttonHorizontalPadding)
                    .padding(.bottom, Metrics.signupButtonBottomPadding)

                    NavigationLink {
                        LoginView()
                    } label: {
                        LoginRegistrationButtonContent(title: "Log in", kind: .login)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, Metrics.buttonHorizontalPadding)
                    .padding(.leading, Metrics.buttonHorizontalPadding)
                    .padding(.bottom, Metrics.loginButtonBottomPadding)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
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
