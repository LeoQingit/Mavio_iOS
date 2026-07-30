import SwiftUI

struct ForgotPasswordView: View {
    enum Metrics {
        static let backButtonLeading: CGFloat = LoginView.Metrics.backButtonLeading
        static let backButtonSize: CGFloat = LoginView.Metrics.backButtonSize
        static let backIconSize: CGFloat = LoginView.Metrics.backIconSize
        static let titleTopPadding: CGFloat = LoginView.Metrics.titleTopPadding
        static let titleHorizontalPadding: CGFloat = LoginView.Metrics.titleHorizontalPadding
        static let titleHeight: CGFloat = LoginView.Metrics.titleHeight
        static let subtitleTopPadding: CGFloat = LoginView.Metrics.subtitleTopPadding
        static let subtitleHeight: CGFloat = LoginView.Metrics.subtitleHeight
        static let subtitleBottomPadding: CGFloat = LoginView.Metrics.subtitleBottomPadding
        static let fieldHorizontalPadding: CGFloat = LoginView.Metrics.fieldHorizontalPadding
        static let resetButtonTopPadding: CGFloat = 32
        static let resetButtonHorizontalPadding: CGFloat = 32
        static let resetButtonHeight: CGFloat = 56
        static let resetButtonCornerRadius: CGFloat = 30
    }

    enum Copy {
        static let title = "Reset your password"
        static let subtitle = "Enter your email and we'll send a reset link. "
        static let emailPlaceholder = "Email"
        static let sendResetLink = "Send Reset Link"
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject var flowModel: AuthenticationFlowModel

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
                        .accessibilityIdentifier("mavio.auth.forgot.screen")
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
                        text: $flowModel.forgotPasswordEmail,
                        placeholder: Copy.emailPlaceholder,
                        iconName: MavioUI.Assets.iconInputEmail,
                        accessibilityIdentifier: "mavio.auth.forgot.email"
                    )
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, Metrics.fieldHorizontalPadding)

                    MavioPrimaryButton(
                        title: Copy.sendResetLink,
                        cornerRadius: Metrics.resetButtonCornerRadius,
                        action: flowModel.requestPasswordResetCode
                    )
                        .accessibilityIdentifier("mavio.auth.forgot.submit")
                        .frame(height: Metrics.resetButtonHeight)
                        .padding(.top, Metrics.resetButtonTopPadding)
                        .padding(.horizontal, Metrics.resetButtonHorizontalPadding)
                        .disabled(
                            flowModel.resetIsRequestingCode || flowModel.resetIsCheckingCode
                                || flowModel.resetIsSubmitting
                        )

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: resetDestinationBinding) {
            VerificationCodeView(
                flowModel: flowModel,
                onGetStarted: {},
                context: .passwordReset
            )
        }
        .onDisappear(perform: flowModel.forgotPasswordPageDisappeared)
    }

    private var backButton: some View {
        Button {
            flowModel.forgotPasswordNavigationDismissed()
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

    private var resetDestinationBinding: Binding<Bool> {
        Binding(
            get: { flowModel.resetDestinationIsPresented },
            set: { isPresented in
                if !isPresented { flowModel.passwordResetNavigationDismissed() }
            }
        )
    }
}
