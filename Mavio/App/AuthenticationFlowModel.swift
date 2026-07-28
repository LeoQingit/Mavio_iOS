import Foundation
import MavioNetwork

@MainActor
final class AuthenticationFlowModel: ObservableObject {
    enum Route: Hashable {
        case login
        case signUp
        case forgotPassword
    }

    enum RegistrationDestination: Equatable {
        case verification
        case success
    }

    enum ResetDestination: Equatable {
        case verification
        case password
    }

    @Published var path: [Route] = []
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published private(set) var loginIsSubmitting = false
    @Published private(set) var appleIsSubmitting = false

    @Published var registrationEmail = "" {
        didSet {
            guard AuthenticationSupport.normalizedEmail(oldValue)
                    != AuthenticationSupport.normalizedEmail(registrationEmail) else { return }
            cancelRegistrationCodeRequest()
            registrationCode = ""
            registrationResendDeadline = nil
        }
    }
    @Published var registrationPassword = ""
    @Published var registrationPasswordConfirmation = ""
    @Published var registrationCode = "" {
        didSet {
            let digits = AuthenticationSupport.verificationCodeDigits(registrationCode)
            if registrationCode != digits {
                registrationCode = digits
            }
        }
    }
    @Published private(set) var registrationResendDeadline: ContinuousClock.Instant?
    @Published private(set) var registrationDestination: RegistrationDestination?
    @Published private(set) var registrationIsRequestingCode = false
    @Published private(set) var registrationIsSubmitting = false
    @Published var forgotPasswordEmail = "" {
        didSet {
            guard AuthenticationSupport.normalizedEmail(oldValue)
                    != AuthenticationSupport.normalizedEmail(forgotPasswordEmail) else { return }
            cancelResetCodeRequest()
            resetCode = ""
            resetResendDeadline = nil
            cancelResetCodeCheck()
            verifiedResetCode = nil
            resetDestination = nil
        }
    }
    @Published private(set) var resetResendDeadline: ContinuousClock.Instant?
    @Published private(set) var resetDestination: ResetDestination?
    var resetDestinationIsPresented: Bool { resetDestination != nil }
    @Published private(set) var resetIsRequestingCode = false
    @Published private(set) var resetIsCheckingCode = false
    @Published var resetCode = "" {
        didSet {
            let digits = AuthenticationSupport.verificationCodeDigits(resetCode)
            if resetCode != digits { resetCode = digits }
        }
    }
    @Published var resetNewPassword = ""
    @Published var resetPasswordConfirmation = ""
    @Published private(set) var resetIsSubmitting = false
    @Published var referralCode = ""
    @Published private(set) var referralIsSubmitting = false
    @Published private(set) var referralModalIsPresented = false
    @Published private(set) var referralWasRedeemed = false

    private let network: AuthenticationNetworkAdapter
    private let registrationNow: @MainActor () -> ContinuousClock.Instant
    private let appleAuthorizer: @MainActor @Sendable () async throws -> String
    private let onToast: @MainActor @Sendable (String, MavioToastStyle) -> Void
    private let onRegistrationCommitted: @MainActor @Sendable () async -> Bool
    private let onReferralRedeemed: @MainActor @Sendable (UserView) async -> Bool
    private let onAuthenticated: @MainActor @Sendable () async -> Void
    private let onAppleActionRetired: @MainActor @Sendable () -> Void
    private var loginTask: Task<Void, Never>?
    private var loginTaskID: UInt64 = 0
    private var appleTask: Task<Void, Never>?
    private var appleTaskID: UInt64 = 0
    private var registrationCodeTask: Task<Void, Never>?
    private var registrationCodeTaskID: UInt64 = 0
    private var registrationSubmitTask: Task<Void, Never>?
    private var registrationSubmitTaskID: UInt64 = 0
    private var resetCodeTask: Task<Void, Never>?
    private var resetCodeTaskID: UInt64 = 0
    private var resetCodeCheckTask: Task<Void, Never>?
    private var resetCodeCheckTaskID: UInt64 = 0
    private var resetSubmitTask: Task<Void, Never>?
    private var resetSubmitTaskID: UInt64 = 0
    private var verifiedResetCode: String?
    private var referralTask: Task<Void, Never>?
    private var referralTaskID: UInt64 = 0

    init(
        network: AuthenticationNetworkAdapter = .live,
        appleAuthorizer: @escaping @MainActor @Sendable () async throws -> String = {
            try await AppleAuthorizationAdapter().authorize()
        },
        registrationNow: @escaping @MainActor () -> ContinuousClock.Instant = {
            ContinuousClock.now
        },
        onToast: @escaping @MainActor @Sendable (String, MavioToastStyle) -> Void,
        onRegistrationCommitted: @escaping @MainActor @Sendable () async -> Bool = { true },
        onReferralRedeemed: @escaping @MainActor @Sendable (UserView) async -> Bool = { _ in
            true
        },
        onAuthenticated: @escaping @MainActor @Sendable () async -> Void,
        onAppleActionRetired: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.network = network
        self.appleAuthorizer = appleAuthorizer
        self.registrationNow = registrationNow
        self.onToast = onToast
        self.onRegistrationCommitted = onRegistrationCommitted
        self.onReferralRedeemed = onReferralRedeemed
        self.onAuthenticated = onAuthenticated
        self.onAppleActionRetired = onAppleActionRetired
    }

    deinit {
        loginTask?.cancel()
        appleTask?.cancel()
        registrationCodeTask?.cancel()
        registrationSubmitTask?.cancel()
        resetCodeTask?.cancel()
        resetCodeCheckTask?.cancel()
        resetSubmitTask?.cancel()
        referralTask?.cancel()
    }

    func showLogin() {
        path.append(.login)
    }

    func submitApple() {
        guard !appleIsSubmitting else { return }
        appleTaskID &+= 1
        let taskID = appleTaskID
        appleIsSubmitting = true
        let network = self.network
        let authorizer = appleAuthorizer
        let onAppleActionRetired = self.onAppleActionRetired
        appleTask = Task { @MainActor [weak self] in
            defer { onAppleActionRetired() }
            do {
                var identityToken = try await authorizer()
                defer { identityToken.removeAll(keepingCapacity: false) }
                guard !identityToken.isEmpty else {
                    throw AppleAuthorizationFailure.invalidIdentityToken
                }
                let payload = AuthPayload.apple(identityToken: identityToken)
                identityToken.removeAll(keepingCapacity: false)
                guard let self, isCurrentAppleTask(taskID) else { return }
                let generation = try await network.beginAuthSessionCommit()
                guard isCurrentAppleTask(taskID), generation != 0 else {
                    finishApple(taskID: taskID)
                    return
                }
                let jwt = try await network.signIn(payload)
                guard isCurrentAppleTask(taskID) else {
                    await network.revokeUncommittedSession(jwt)
                    return
                }
                let committed = await network.commitAuthSession(jwt, generation)
                guard committed else {
                    let revokeTask = Task {
                        await network.revokeUncommittedSession(jwt)
                    }
                    await revokeTask.value
                    guard isCurrentAppleTask(taskID) else { return }
                    let generationIsCurrent = await network
                        .isAuthSessionGenerationCurrent(generation)
                    guard isCurrentAppleTask(taskID) else { return }
                    finishApple(taskID: taskID)
                    if generationIsCurrent {
                        onToast(AuthenticationSupport.unknownFailureMessage, .warning)
                    }
                    return
                }
                finishApple(taskID: taskID)
                await onAuthenticated()
            } catch {
                guard let self, isCurrentAppleTask(taskID) else { return }
                finishApple(taskID: taskID)
                if let message = AuthenticationSupport.appleFailureMessage(for: error) {
                    onToast(message, .warning)
                }
            }
        }
    }

    func initialChoicePageDisappeared() {
        cancelApple()
    }

    func showSignUp() {
        path.append(.signUp)
    }

    func showForgotPassword() {
        forgotPasswordEmail = AuthenticationSupport.normalizedEmail(loginEmail)
        path.append(.forgotPassword)
    }

    func requestPasswordResetCode() {
        guard !resetIsRequestingCode, !resetIsCheckingCode, !resetIsSubmitting else { return }
        let email = AuthenticationSupport.normalizedEmail(forgotPasswordEmail)
        if let message = AuthenticationSupport.emailValidationMessage(email) {
            onToast(message, .warning)
            return
        }

        forgotPasswordEmail = email
        if resetResendSecondsRemaining() > 0 {
            resetDestination = .verification
            return
        }
        resetCodeTaskID &+= 1
        let taskID = resetCodeTaskID
        resetIsRequestingCode = true
        let network = self.network
        resetCodeTask = Task { @MainActor [weak self] in
            do {
                try await network.requestCode(email, .resetPassword)
                guard let self, isCurrentResetCodeTask(taskID) else { return }
                resetResendDeadline = registrationNow().advanced(by: .seconds(60))
                resetCode = ""
                verifiedResetCode = nil
                resetDestination = .verification
                finishResetCodeRequest(taskID: taskID)
            } catch is CancellationError {
                self?.finishResetCodeRequest(taskID: taskID)
            } catch {
                guard let self, isCurrentResetCodeTask(taskID) else { return }
                finishResetCodeRequest(taskID: taskID)
                onToast(AuthenticationSupport.failureMessage(for: error), .warning)
            }
        }
    }

    func verifyPasswordResetCode() {
        guard resetDestination == .verification,
              !resetIsCheckingCode,
              !resetIsRequestingCode,
              !resetIsSubmitting else { return }
        if let message = AuthenticationSupport.registrationCodeValidationMessage(resetCode) {
            onToast(message, .warning)
            return
        }

        resetCodeCheckTaskID &+= 1
        let taskID = resetCodeCheckTaskID
        let email = AuthenticationSupport.normalizedEmail(forgotPasswordEmail)
        let code = resetCode
        resetIsCheckingCode = true
        let network = self.network
        resetCodeCheckTask = Task { @MainActor [weak self] in
            do {
                try await network.checkResetCode(email, code)
                guard let self, isCurrentResetCodeCheck(taskID) else { return }
                verifiedResetCode = code
                resetDestination = .password
                finishResetCodeCheck(taskID: taskID)
            } catch is CancellationError {
                self?.finishResetCodeCheck(taskID: taskID)
            } catch {
                guard let self, isCurrentResetCodeCheck(taskID) else { return }
                finishResetCodeCheck(taskID: taskID)
                onToast(AuthenticationSupport.passwordResetFailureMessage(for: error), .warning)
            }
        }
    }

    func resetResendSecondsRemaining() -> Int {
        guard let deadline = resetResendDeadline else { return 0 }
        let remaining = registrationNow().duration(to: deadline)
        guard remaining > .zero else { return 0 }
        let components = remaining.components
        return Int(components.seconds) + (components.attoseconds > 0 ? 1 : 0)
    }

    func forgotPasswordPageDisappeared() {
        guard !resetDestinationIsPresented else { return }
        cancelPasswordReset(clearEmail: true)
    }

    func forgotPasswordNavigationDismissed() {
        cancelPasswordReset(clearEmail: true)
    }

    func passwordResetNavigationDismissed() {
        cancelPasswordResetPage()
    }

    func returnToPasswordResetVerification() {
        guard resetDestination == .password else { return }
        resetSubmitTaskID &+= 1
        resetSubmitTask?.cancel()
        resetSubmitTask = nil
        resetIsSubmitting = false
        verifiedResetCode = nil
        resetNewPassword = ""
        resetPasswordConfirmation = ""
        resetDestination = .verification
    }

    func resetVerificationPageDisappeared() {
        guard resetDestination == .verification else { return }
        cancelResetCodeRequest()
        cancelResetCodeCheck()
    }

    func resetPasswordPageDisappeared() {
        guard resetDestination == .password else { return }
        returnToPasswordResetVerification()
    }

    func submitPasswordReset() {
        guard resetDestination == .password,
              let code = verifiedResetCode,
              !resetIsSubmitting,
              !resetIsRequestingCode,
              !resetIsCheckingCode else { return }
        if let message = AuthenticationSupport.passwordResetValidationMessage(
            newPassword: resetNewPassword,
            confirmation: resetPasswordConfirmation
        ) {
            onToast(message, .warning)
            return
        }

        cancelResetCodeRequest()
        resetSubmitTaskID &+= 1
        let taskID = resetSubmitTaskID
        let email = AuthenticationSupport.normalizedEmail(forgotPasswordEmail)
        var password = resetNewPassword
        resetIsSubmitting = true
        let network = self.network
        resetSubmitTask = Task { @MainActor [weak self] in
            defer { password.removeAll(keepingCapacity: false) }
            do {
                try Task.checkCancellation()
                let passwordHash = AuthenticationSupport.sha256Hex(password)
                try await network.resetPassword(email, code, passwordHash)
                guard let self, isCurrentResetSubmit(taskID) else { return }
                finishResetSubmit(taskID: taskID)
                completePasswordReset(email: email)
            } catch is CancellationError {
                self?.finishResetSubmit(taskID: taskID)
            } catch {
                guard let self, isCurrentResetSubmit(taskID) else { return }
                finishResetSubmit(taskID: taskID)
                if AuthenticationSupport.isResetCodeRejection(error) {
                    verifiedResetCode = nil
                    resetCode = ""
                    resetNewPassword = ""
                    resetPasswordConfirmation = ""
                    resetDestination = .verification
                }
                onToast(AuthenticationSupport.passwordResetFailureMessage(for: error), .warning)
            }
        }
    }

    func requestRegistrationCode() {
        guard !registrationIsRequestingCode else { return }
        let email = AuthenticationSupport.normalizedEmail(registrationEmail)
        if let message = AuthenticationSupport.registrationValidationMessage(
            email: email,
            password: registrationPassword,
            confirmation: registrationPasswordConfirmation
        ) {
            onToast(message, .warning)
            return
        }

        registrationEmail = email
        if registrationResendSecondsRemaining() > 0 {
            registrationDestination = .verification
            return
        }
        registrationCodeTaskID &+= 1
        let taskID = registrationCodeTaskID
        registrationIsRequestingCode = true
        let network = self.network
        registrationCodeTask = Task { @MainActor [weak self] in
            do {
                try await network.requestCode(email, .register)
                guard let self, isCurrentRegistrationCodeTask(taskID) else { return }
                registrationResendDeadline = registrationNow().advanced(by: .seconds(60))
                registrationDestination = .verification
                finishRegistrationCodeRequest(taskID: taskID)
            } catch is CancellationError {
                self?.finishRegistrationCodeRequest(taskID: taskID)
            } catch {
                guard let self, isCurrentRegistrationCodeTask(taskID) else { return }
                finishRegistrationCodeRequest(taskID: taskID)
                onToast(AuthenticationSupport.failureMessage(for: error), .warning)
            }
        }
    }

    func submitReferralCode() {
        guard !referralIsSubmitting, !referralWasRedeemed else { return }
        referralCode = referralCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard !referralCode.isEmpty else {
            onToast("Please enter a referral code.", .warning)
            return
        }

        referralTaskID &+= 1
        let taskID = referralTaskID
        let code = referralCode
        referralIsSubmitting = true
        let network = self.network
        let onReferralRedeemed = self.onReferralRedeemed
        referralTask = Task { @MainActor [weak self] in
            do {
                let user = try await network.redeemInvite(code)
                guard let self, isCurrentReferralTask(taskID) else { return }
                let published = await onReferralRedeemed(user)
                guard isCurrentReferralTask(taskID) else { return }
                finishReferralTask(taskID: taskID)
                guard published else { return }
                referralWasRedeemed = true
                referralModalIsPresented = false
                onToast("Referral code redeemed successfully.", .success)
            } catch is CancellationError {
                self?.finishReferralTask(taskID: taskID)
            } catch {
                guard let self, isCurrentReferralTask(taskID) else { return }
                finishReferralTask(taskID: taskID)
                if let message = AuthenticationSupport.referralFailureMessage(for: error) {
                    onToast(message, .warning)
                }
            }
        }
    }

    func presentReferralModal() {
        guard !referralWasRedeemed else { return }
        referralModalIsPresented = true
    }

    func dismissReferralModal() {
        cancelReferral(clearValues: false)
    }

    func registrationSuccessPageDisappeared() {
        cancelReferral(clearValues: true)
    }

    func submitRegistration() {
        guard registrationDestination == .verification,
              !registrationIsSubmitting else { return }
        if let message = AuthenticationSupport.registrationCodeValidationMessage(
            registrationCode
        ) {
            onToast(message, .warning)
            return
        }

        registrationSubmitTaskID &+= 1
        let taskID = registrationSubmitTaskID
        let email = registrationEmail
        let code = registrationCode
        var password = registrationPassword
        registrationIsSubmitting = true
        let network = self.network
        registrationSubmitTask = Task { @MainActor [weak self] in
            defer { password.removeAll(keepingCapacity: false) }
            do {
                let generation = try await network.beginAuthSessionCommit()
                guard let self, isCurrentRegistrationSubmit(taskID) else { return }
                guard generation != 0 else {
                    finishRegistrationSubmit(taskID: taskID)
                    return
                }
                try Task.checkCancellation()
                let payload = AuthPayload.emailRegister(
                    email: email,
                    passwordHash: AuthenticationSupport.sha256Hex(password),
                    code: code
                )
                let jwt = try await network.signIn(payload)
                guard isCurrentRegistrationSubmit(taskID) else {
                    await network.revokeUncommittedSession(jwt)
                    return
                }
                try Task.checkCancellation()
                let committed = await network.commitAuthSession(jwt, generation)
                guard committed else {
                    let generationIsCurrent = await network
                        .isAuthSessionGenerationCurrent(generation)
                    if isCurrentRegistrationSubmit(taskID) {
                        finishRegistrationSubmit(taskID: taskID)
                        if generationIsCurrent {
                            onToast(AuthenticationSupport.unknownFailureMessage, .warning)
                        }
                    }
                    await network.revokeUncommittedSession(jwt)
                    return
                }

                guard isCurrentRegistrationSubmit(taskID) else { return }

                registrationPassword = ""
                registrationPasswordConfirmation = ""
                let held = await onRegistrationCommitted()
                guard held else {
                    finishRegistrationSubmit(taskID: taskID)
                    registrationDestination = nil
                    return
                }
                registrationDestination = .success
                finishRegistrationSubmit(taskID: taskID)
            } catch is CancellationError {
                self?.finishRegistrationSubmit(taskID: taskID)
            } catch {
                guard let self, isCurrentRegistrationSubmit(taskID) else { return }
                finishRegistrationSubmit(taskID: taskID)
                onToast(AuthenticationSupport.failureMessage(for: error), .warning)
            }
        }
    }

    func registrationNavigationDismissed() {
        guard registrationDestination != .success else { return }
        cancelRegistrationCodeRequest()
        cancelRegistrationSubmit()
        registrationDestination = nil
    }

    func signUpPageDisappeared() {
        guard registrationDestination == nil else { return }
        cancelRegistration(clearValues: true)
    }

    func verificationPageDisappeared() {
        guard registrationDestination == .verification else { return }
        cancelRegistrationCodeRequest()
        cancelRegistrationSubmit()
    }

    func registrationResendSecondsRemaining() -> Int {
        guard let deadline = registrationResendDeadline else { return 0 }
        let remaining = registrationNow().duration(to: deadline)
        guard remaining > .zero else { return 0 }
        let components = remaining.components
        return Int(components.seconds) + (components.attoseconds > 0 ? 1 : 0)
    }

    func submitLogin() {
        guard !loginIsSubmitting else { return }
        let email = AuthenticationSupport.normalizedEmail(loginEmail)
        loginEmail = email
        if let message = AuthenticationSupport.loginValidationMessage(
            email: email,
            password: loginPassword
        ) {
            loginPassword = ""
            onToast(message, .warning)
            return
        }

        loginTaskID &+= 1
        let taskID = loginTaskID
        var password = loginPassword
        loginPassword.removeAll(keepingCapacity: false)
        loginIsSubmitting = true
        let network = self.network
        loginTask = Task { @MainActor [weak self] in
            defer { password.removeAll(keepingCapacity: false) }
            do {
                let generation = try await network.beginAuthSessionCommit()
                guard let self, isCurrentLoginTask(taskID) else { return }
                guard generation != 0 else {
                    finishLogin(taskID: taskID)
                    return
                }
                try Task.checkCancellation()
                let passwordHash = AuthenticationSupport.sha256Hex(password)
                let payload = AuthPayload.emailPassword(
                    email: email,
                    passwordHash: passwordHash
                )
                let jwt = try await network.signIn(payload)
                guard isCurrentLoginTask(taskID) else {
                    await network.revokeUncommittedSession(jwt)
                    return
                }
                try Task.checkCancellation()
                let committed = await network.commitAuthSession(jwt, generation)
                guard committed else {
                    let generationIsCurrent = await network
                        .isAuthSessionGenerationCurrent(generation)
                    if isCurrentLoginTask(taskID) {
                        finishLogin(taskID: taskID)
                        if generationIsCurrent {
                            onToast(AuthenticationSupport.unknownFailureMessage, .warning)
                        }
                    }
                    await network.revokeUncommittedSession(jwt)
                    return
                }
                finishLogin(taskID: taskID)
                await onAuthenticated()
            } catch is CancellationError {
                self?.finishLogin(taskID: taskID)
            } catch {
                guard let self, isCurrentLoginTask(taskID) else { return }
                let message = AuthenticationSupport.failureMessage(for: error)
                finishLogin(taskID: taskID)
                onToast(message, .warning)
            }
        }
    }

    func loginPageDisappeared() {
        cancelLogin(clearEmail: false)
    }

    func reset() {
        cancelApple()
        cancelLogin(clearEmail: true)
        cancelRegistration(clearValues: true)
        cancelPasswordReset(clearEmail: true)
        cancelReferral(clearValues: true)
        path.removeAll()
    }

    private func isCurrentLoginTask(_ taskID: UInt64) -> Bool {
        loginTaskID == taskID && loginIsSubmitting && !Task.isCancelled
    }

    private func isCurrentAppleTask(_ taskID: UInt64) -> Bool {
        appleTaskID == taskID && appleIsSubmitting && !Task.isCancelled
    }

    private func finishApple(taskID: UInt64) {
        guard appleTaskID == taskID else { return }
        appleIsSubmitting = false
        appleTask = nil
    }

    private func cancelApple() {
        appleTaskID &+= 1
        appleTask?.cancel()
        appleTask = nil
        appleIsSubmitting = false
    }

    private func finishLogin(taskID: UInt64) {
        guard loginTaskID == taskID else { return }
        loginPassword = ""
        loginIsSubmitting = false
        loginTask = nil
    }

    private func isCurrentResetCodeTask(_ taskID: UInt64) -> Bool {
        resetCodeTaskID == taskID && resetIsRequestingCode && !Task.isCancelled
    }

    private func finishResetCodeRequest(taskID: UInt64) {
        guard resetCodeTaskID == taskID else { return }
        resetIsRequestingCode = false
        resetCodeTask = nil
    }

    private func cancelResetCodeRequest() {
        resetCodeTaskID &+= 1
        resetCodeTask?.cancel()
        resetCodeTask = nil
        resetIsRequestingCode = false
    }

    private func isCurrentResetCodeCheck(_ taskID: UInt64) -> Bool {
        resetCodeCheckTaskID == taskID && resetIsCheckingCode && !Task.isCancelled
    }

    private func finishResetCodeCheck(taskID: UInt64) {
        guard resetCodeCheckTaskID == taskID else { return }
        resetIsCheckingCode = false
        resetCodeCheckTask = nil
    }

    private func cancelResetCodeCheck() {
        resetCodeCheckTaskID &+= 1
        resetCodeCheckTask?.cancel()
        resetCodeCheckTask = nil
        resetIsCheckingCode = false
    }

    private func isCurrentResetSubmit(_ taskID: UInt64) -> Bool {
        resetSubmitTaskID == taskID && resetIsSubmitting && !Task.isCancelled
    }

    private func finishResetSubmit(taskID: UInt64) {
        guard resetSubmitTaskID == taskID else { return }
        resetIsSubmitting = false
        resetSubmitTask = nil
    }

    private func completePasswordReset(email: String) {
        cancelResetCodeRequest()
        cancelResetCodeCheck()
        verifiedResetCode = nil
        loginEmail = email
        loginPassword = ""
        resetCode = ""
        resetNewPassword = ""
        resetPasswordConfirmation = ""
        resetResendDeadline = nil
        resetDestination = nil
        path = [.login]
        onToast("Password reset successfully.", .success)
    }

    private func cancelPasswordReset(clearEmail: Bool) {
        cancelPasswordResetPage()
        resetResendDeadline = nil
        if clearEmail { forgotPasswordEmail = "" }
    }

    private func cancelPasswordResetPage() {
        cancelResetCodeRequest()
        cancelResetCodeCheck()
        resetSubmitTaskID &+= 1
        resetSubmitTask?.cancel()
        resetSubmitTask = nil
        resetIsSubmitting = false
        resetCode = ""
        resetNewPassword = ""
        resetPasswordConfirmation = ""
        verifiedResetCode = nil
        resetDestination = nil
    }

    private func cancelLogin(clearEmail: Bool) {
        loginTaskID &+= 1
        loginTask?.cancel()
        loginTask = nil
        loginIsSubmitting = false
        loginPassword = ""
        if clearEmail {
            loginEmail = ""
        }
    }


    private func isCurrentRegistrationCodeTask(_ taskID: UInt64) -> Bool {
        registrationCodeTaskID == taskID && registrationIsRequestingCode && !Task.isCancelled
    }

    private func finishRegistrationCodeRequest(taskID: UInt64) {
        guard registrationCodeTaskID == taskID else { return }
        registrationIsRequestingCode = false
        registrationCodeTask = nil
    }

    private func cancelRegistration(clearValues: Bool) {
        cancelRegistrationCodeRequest()
        cancelRegistrationSubmit()
        registrationIsSubmitting = false
        registrationPassword = ""
        registrationPasswordConfirmation = ""
        guard clearValues else { return }
        registrationEmail = ""
        registrationCode = ""
        registrationResendDeadline = nil
        registrationDestination = nil
    }

    private func cancelRegistrationCodeRequest() {
        registrationCodeTaskID &+= 1
        registrationCodeTask?.cancel()
        registrationCodeTask = nil
        registrationIsRequestingCode = false
    }


    private func cancelRegistrationSubmit() {
        registrationSubmitTaskID &+= 1
        registrationSubmitTask?.cancel()
        registrationSubmitTask = nil
        registrationIsSubmitting = false
    }

    private func isCurrentRegistrationSubmit(_ taskID: UInt64) -> Bool {
        registrationSubmitTaskID == taskID && registrationIsSubmitting && !Task.isCancelled
    }

    private func finishRegistrationSubmit(taskID: UInt64) {
        guard registrationSubmitTaskID == taskID else { return }
        registrationIsSubmitting = false
        registrationSubmitTask = nil
    }

    private func isCurrentReferralTask(_ taskID: UInt64) -> Bool {
        referralTaskID == taskID && referralIsSubmitting && !Task.isCancelled
    }

    private func finishReferralTask(taskID: UInt64) {
        guard referralTaskID == taskID else { return }
        referralIsSubmitting = false
        referralTask = nil
    }

    private func cancelReferral(clearValues: Bool) {
        referralTaskID &+= 1
        referralTask?.cancel()
        referralTask = nil
        referralIsSubmitting = false
        referralModalIsPresented = false
        guard clearValues else { return }
        referralCode = ""
        referralWasRedeemed = false
    }
}
