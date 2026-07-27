import SwiftUI

struct VerificationCodeView: View {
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
                            .accessibilityIdentifier("mavio.auth.verification.screen")
                            .padding(.top, Metrics.titleTopPadding)

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                            .foregroundStyle(MavioUI.Colors.textPrimaryMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Metrics.subtitleTopPadding)

                        VerificationCodeInput(
                            code: $flowModel.registrationCode,
                            accessibilityIdentifier: "mavio.auth.verification.code"
                        )
                            .padding(.top, Metrics.codeTopPadding)

                        MavioPrimaryButton(
                            title: Copy.submit,
                            cornerRadius: Metrics.submitCornerRadius,
                            action: flowModel.submitRegistration
                        )
                        .accessibilityIdentifier("mavio.auth.verification.submit")
                        .frame(height: Metrics.submitHeight)
                        .padding(.top, Metrics.submitTopPadding)
                        .disabled(flowModel.registrationIsSubmitting)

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
        .navigationDestination(isPresented: successBinding) {
            SignUpSuccessView(flowModel: flowModel, onGetStarted: onGetStarted)
        }
        .onDisappear(perform: flowModel.verificationPageDisappeared)
    }

    private var resendControl: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = flowModel.registrationResendSecondsRemaining()
            Button {
                flowModel.requestRegistrationCode()
            } label: {
                Text(seconds > 0 ? "Resend in \(seconds)s" : Copy.resend)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout))
                    .foregroundStyle(seconds > 0 ? MavioUI.Colors.textSecondary : MavioUI.Colors.textPrimaryMuted)
            }
            .buttonStyle(.plain)
            .disabled(seconds > 0 || flowModel.registrationIsRequestingCode)
        }
    }

    private var backButton: some View {
        Button(action: dismiss.callAsFunction) {
            Image(MavioUI.Assets.iconNavBack)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                .background(MavioUI.Colors.inputFill, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(flowModel.registrationIsSubmitting)
    }

    private var successBinding: Binding<Bool> {
        Binding(
            get: { flowModel.registrationDestination == .success },
            set: { _ in }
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
