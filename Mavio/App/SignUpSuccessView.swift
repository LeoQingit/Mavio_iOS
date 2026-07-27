import SwiftUI

struct SignUpSuccessView: View {
    enum Metrics {
        static let horizontalPadding: CGFloat = 24
        static let successIconTopPadding: CGFloat = 120
        static let successIconSize: CGFloat = 64
        static let titleTopPadding: CGFloat = 24
        static let titleFontSize: CGFloat = 24
        static let titleLineSpacing: CGFloat = 6
        static let subtitleTopPadding: CGFloat = 16
        static let subtitleLineSpacing: CGFloat = 4
        static let referralButtonBottomPadding: CGFloat = 18
        static let referralButtonTopPadding: CGFloat = 12
        static let referralButtonHeight: CGFloat = 56
        static let referralButtonCornerRadius: CGFloat = 32
        static let referralButtonIconSize: CGFloat = 16
        static let referralButtonIconTextSpacing: CGFloat = 12
        static let getStartedHeight: CGFloat = 56
        static let getStartedCornerRadius: CGFloat = 30
        static let emailOptInBottomPadding: CGFloat = 32
        static let checkboxSize: CGFloat = 20
        static let checkboxCornerRadius: CGFloat = 6
        static let checkboxIconSize: CGFloat = 18
        static let checkboxTextSpacing: CGFloat = 12
        static let emailOptInLineSpacing: CGFloat = 4
        static let referralModalCornerRadius: CGFloat = 32
        static let referralModalBorderWidth: CGFloat = 1
        static let referralModalHorizontalPadding: CGFloat = 24
        static let referralModalTopPadding: CGFloat = 24
        static let referralModalTitleHeight: CGFloat = 27
        static let referralModalCloseSize: CGFloat = 24
        static let referralModalSubtitleTopPadding: CGFloat = 14
        static let referralModalSubtitleHeight: CGFloat = 32
        static let referralModalSubtitleLineSpacing: CGFloat = 4
        static let referralModalInputTopPadding: CGFloat = 24
        static let referralModalInputHeight: CGFloat = 56
        static let referralModalInputCornerRadius: CGFloat = 32
        static let referralModalInputIconSize: CGFloat = 18
        static let referralModalInputLeadingPadding: CGFloat = 24
        static let referralModalInputIconTextSpacing: CGFloat = 12
        static let referralModalVerifyTopPadding: CGFloat = 16
        static let referralModalVerifyHeight: CGFloat = 56
        static let referralModalVerifyBottomPadding: CGFloat = 10
        static let referralBackdropBlurRadius: CGFloat = 8
        static let referralBackdropScrimOpacity: Double = 0.45
        static let referralModalAnimationDuration: Double = 0.2
        static let backgroundImageAspectRatio: CGFloat = 330.0 / 375.0
    }

    enum Copy {
        static let title = "Welcome to the club,\nVolosophy."
        static let subtitle = "Clip your sessions, skip the dead time, and review every rally in a fraction of the time."
        static let emailOptIn = "Join our email list for tips, product updates and early features."
        static let getStarted = "Get started"
        static let enterReferralCode = "Enter referral code"
        static let referralModalTitle = "Enter your code"
        static let referralModalSubtitle = "Enter a valid referral code to unlock free weeks of Volosophy."
        static let referralCodePlaceholder = "REFERRAL CODE"
        static let verify = "Verify"
    }

    struct ReferralPresentation: Equatable {
        let showsEntryPoint: Bool
        let showsModal: Bool
        let verifyIsLoading: Bool
    }

    @ObservedObject var flowModel: AuthenticationFlowModel
    @State private var isEmailOptInSelected = true
    var onGetStarted: () -> Void = {}

    static func referralPresentation(
        isModalPresented: Bool,
        isSubmitting: Bool,
        wasRedeemed: Bool
    ) -> ReferralPresentation {
        ReferralPresentation(
            showsEntryPoint: !wasRedeemed,
            showsModal: isModalPresented && !wasRedeemed,
            verifyIsLoading: isSubmitting
        )
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                MavioUI.Colors.background
                    .ignoresSafeArea()

                pageContent(
                    screenWidth: geometry.size.width,
                    safeAreaTop: geometry.safeAreaInsets.top
                )
                .blur(
                    radius: referralPresentation.showsModal
                        ? Metrics.referralBackdropBlurRadius
                        : 0
                )
                .animation(referralModalAnimation, value: referralPresentation.showsModal)

                referralBackdropScrim

                referralModalOverlay(safeAreaBottom: geometry.safeAreaInsets.bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear(perform: flowModel.registrationSuccessPageDisappeared)
    }

    private func successBackgroundImage(screenWidth: CGFloat) -> some View {
        Image(MavioUI.Assets.signupSuccessBackground)
            .resizable()
            .scaledToFit()
            .frame(
                width: screenWidth,
                height: screenWidth * Metrics.backgroundImageAspectRatio,
                alignment: .top
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
    }

    private func pageContent(screenWidth: CGFloat, safeAreaTop: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            successBackgroundImage(screenWidth: screenWidth)

            topContent(safeAreaTop: safeAreaTop)

            bottomContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var referralBackdropScrim: some View {
        Color.black
            .opacity(
                referralPresentation.showsModal
                    ? Metrics.referralBackdropScrimOpacity
                    : 0
            )
            .ignoresSafeArea()
            .animation(referralModalAnimation, value: referralPresentation.showsModal)
            .allowsHitTesting(false)
    }

    private func topContent(safeAreaTop: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(MavioUI.Assets.iconSuccessCheck)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.successIconSize, height: Metrics.successIconSize)
                .padding(.top, safeAreaTop + Metrics.successIconTopPadding)

            Text(Copy.title)
                .font(MavioUI.Typography.sansation(Metrics.titleFontSize, weight: .bold))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .accessibilityIdentifier("mavio.auth.success.screen")
                .lineSpacing(Metrics.titleLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Metrics.titleTopPadding)

            Text(Copy.subtitle)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                .lineSpacing(Metrics.subtitleLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Metrics.subtitleTopPadding)
        }
        .padding(.horizontal, Metrics.horizontalPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var bottomContent: some View {
        VStack(spacing: 0) {
            emailOptInRow
                .padding(.bottom, Metrics.emailOptInBottomPadding)

            MavioPrimaryButton(title: Copy.getStarted, cornerRadius: Metrics.getStartedCornerRadius, action: onGetStarted)
                .accessibilityIdentifier("mavio.auth.success.continue")
                .frame(height: Metrics.getStartedHeight)

            if referralPresentation.showsEntryPoint {
                referralButton
                    .frame(height: Metrics.referralButtonHeight)
                    .padding(.top, Metrics.referralButtonTopPadding)
                    .padding(.bottom, Metrics.referralButtonBottomPadding)
            }
        }
        .padding(.horizontal, Metrics.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func referralModalOverlay(safeAreaBottom: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            if referralPresentation.showsModal {
                ReferralCodeModal(
                    referralCode: $flowModel.referralCode,
                    safeAreaBottom: safeAreaBottom,
                    isSubmitting: referralPresentation.verifyIsLoading,
                    onVerify: flowModel.submitReferralCode,
                    onClose: flowModel.dismissReferralModal
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(referralPresentation.showsModal)
    }

    private var referralModalAnimation: Animation {
        .easeInOut(duration: Metrics.referralModalAnimationDuration)
    }

    private var referralPresentation: ReferralPresentation {
        Self.referralPresentation(
            isModalPresented: flowModel.referralModalIsPresented,
            isSubmitting: flowModel.referralIsSubmitting,
            wasRedeemed: flowModel.referralWasRedeemed
        )
    }

    private var emailOptInRow: some View {
        HStack(alignment: .center, spacing: Metrics.checkboxTextSpacing) {
            Button {
                isEmailOptInSelected.toggle()
            } label: {
                checkbox
            }
            .buttonStyle(.plain)

            Text(Copy.emailOptIn)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
                .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                .lineSpacing(Metrics.emailOptInLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var checkbox: some View {
        RoundedRectangle(cornerRadius: Metrics.checkboxCornerRadius)
            .fill(MavioUI.Colors.primary)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.checkboxCornerRadius)
                    .stroke(MavioUI.Colors.primary, lineWidth: 1)
            }
            .overlay {
                if isEmailOptInSelected {
                    Image(MavioUI.Assets.iconCheck)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.checkboxIconSize, height: Metrics.checkboxIconSize)
                }
            }
            .frame(width: Metrics.checkboxSize, height: Metrics.checkboxSize)
    }

    private var referralButton: some View {
        MavioSecondaryIconButton(
            title: Copy.enterReferralCode,
            iconName: MavioUI.Assets.iconGift,
            iconSize: Metrics.referralButtonIconSize,
            iconTextSpacing: Metrics.referralButtonIconTextSpacing,
            height: Metrics.referralButtonHeight,
            cornerRadius: Metrics.referralButtonCornerRadius,
            action: flowModel.presentReferralModal
        )
        .accessibilityIdentifier("mavio.auth.success.referral.open")
    }
}

private struct ReferralCodeModal: View {
    @Binding var referralCode: String
    let safeAreaBottom: CGFloat
    let isSubmitting: Bool
    let onVerify: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Text(SignUpSuccessView.Copy.referralModalSubtitle)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                .lineSpacing(SignUpSuccessView.Metrics.referralModalSubtitleLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    maxWidth: .infinity,
                    minHeight: SignUpSuccessView.Metrics.referralModalSubtitleHeight,
                    alignment: .leading
                )
                .padding(.top, SignUpSuccessView.Metrics.referralModalSubtitleTopPadding)

            ReferralCodeInputField(text: $referralCode)
                .padding(.top, SignUpSuccessView.Metrics.referralModalInputTopPadding)

            MavioPrimaryButton(
                title: isSubmitting ? "" : SignUpSuccessView.Copy.verify,
                cornerRadius: SignUpSuccessView.Metrics.getStartedCornerRadius,
                action: onVerify
            )
            .accessibilityIdentifier("mavio.auth.success.referral.verify")
            .overlay {
                if isSubmitting {
                    ProgressView()
                        .tint(MavioUI.Colors.buttonText)
                        .allowsHitTesting(false)
                }
            }
            .disabled(isSubmitting)
            .frame(height: SignUpSuccessView.Metrics.referralModalVerifyHeight)
            .padding(.top, SignUpSuccessView.Metrics.referralModalVerifyTopPadding)
            .padding(
                .bottom,
                safeAreaBottom + SignUpSuccessView.Metrics.referralModalVerifyBottomPadding
            )
        }
        .padding(.top, SignUpSuccessView.Metrics.referralModalTopPadding)
        .padding(.horizontal, SignUpSuccessView.Metrics.referralModalHorizontalPadding)
        .frame(maxWidth: .infinity)
        .background(modalBackground)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(SignUpSuccessView.Copy.referralModalTitle)
                .font(MavioUI.Typography.sansation(
                    SignUpSuccessView.Metrics.titleFontSize,
                    weight: .bold
                ))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .accessibilityIdentifier("mavio.auth.success.referral.modal")
                .frame(
                    height: SignUpSuccessView.Metrics.referralModalTitleHeight,
                    alignment: .leading
                )

            Spacer(minLength: 12)

            Button(action: onClose) {
                Image(MavioUI.Assets.iconClose)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: SignUpSuccessView.Metrics.referralModalCloseSize,
                        height: SignUpSuccessView.Metrics.referralModalCloseSize
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mavio.auth.success.referral.close")
        }
    }

    private var modalBackground: some View {
        RoundedRectangle(cornerRadius: SignUpSuccessView.Metrics.referralModalCornerRadius)
            .fill(MavioUI.Colors.background)
            .overlay {
                RoundedRectangle(cornerRadius: SignUpSuccessView.Metrics.referralModalCornerRadius)
                    .stroke(
                        MavioUI.Colors.inputStroke,
                        lineWidth: SignUpSuccessView.Metrics.referralModalBorderWidth
                    )
            }
    }
}

private struct ReferralCodeInputField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: SignUpSuccessView.Metrics.referralModalInputIconTextSpacing) {
            Image(MavioUI.Assets.iconGiftMuted)
                .resizable()
                .scaledToFit()
                .frame(
                    width: SignUpSuccessView.Metrics.referralModalInputIconSize,
                    height: SignUpSuccessView.Metrics.referralModalInputIconSize
                )

            TextField(
                "",
                text: $text,
                prompt: Text(SignUpSuccessView.Copy.referralCodePlaceholder)
                    .foregroundStyle(MavioUI.Colors.textSecondary)
            )
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
            .foregroundStyle(MavioUI.Colors.textPrimary)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .accessibilityIdentifier("mavio.auth.success.referral.code")
        }
        .padding(.leading, SignUpSuccessView.Metrics.referralModalInputLeadingPadding)
        .padding(.trailing, SignUpSuccessView.Metrics.referralModalInputLeadingPadding)
        .frame(height: SignUpSuccessView.Metrics.referralModalInputHeight)
        .background(inputBackground)
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: SignUpSuccessView.Metrics.referralModalInputCornerRadius)
            .fill(MavioUI.Colors.inputFill)
            .overlay {
                RoundedRectangle(cornerRadius: SignUpSuccessView.Metrics.referralModalInputCornerRadius)
                    .stroke(MavioUI.Colors.inputStroke, lineWidth: 1)
            }
    }
}
