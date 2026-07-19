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

    @Published var path: [Route] = []
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published private(set) var loginIsSubmitting = false

    // Kept at the enclosing auth-flow lifetime for the registration/reset slices.
    @Published var registrationUsername = ""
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
    @Published var forgotPasswordEmail = ""

    private let network: AuthenticationNetworkAdapter
    private let registrationNow: @MainActor () -> ContinuousClock.Instant
    private let onToast: @MainActor @Sendable (String, MavioToastStyle) -> Void
    private let onRegistrationCommitted: @MainActor @Sendable () async -> Bool
    private let onAuthenticated: @MainActor @Sendable () async -> Void
    private var loginTask: Task<Void, Never>?
    private var loginTaskID: UInt64 = 0
    private var registrationCodeTask: Task<Void, Never>?
    private var registrationCodeTaskID: UInt64 = 0
    private var registrationSubmitTask: Task<Void, Never>?
    private var registrationSubmitTaskID: UInt64 = 0

    init(
        network: AuthenticationNetworkAdapter = .live,
        registrationNow: @escaping @MainActor () -> ContinuousClock.Instant = {
            ContinuousClock.now
        },
        onToast: @escaping @MainActor @Sendable (String, MavioToastStyle) -> Void,
        onRegistrationCommitted: @escaping @MainActor @Sendable () async -> Bool = { true },
        onAuthenticated: @escaping @MainActor @Sendable () async -> Void
    ) {
        self.network = network
        self.registrationNow = registrationNow
        self.onToast = onToast
        self.onRegistrationCommitted = onRegistrationCommitted
        self.onAuthenticated = onAuthenticated
    }

    deinit {
        loginTask?.cancel()
        registrationCodeTask?.cancel()
        registrationSubmitTask?.cancel()
    }

    func showLogin() {
        path.append(.login)
    }

    func showSignUp() {
        path.append(.signUp)
    }

    func showForgotPassword() {
        forgotPasswordEmail = AuthenticationSupport.normalizedEmail(loginEmail)
        path.append(.forgotPassword)
    }

    func requestRegistrationCode() {
        guard !registrationIsRequestingCode else { return }
        let username = registrationUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = AuthenticationSupport.normalizedEmail(registrationEmail)
        if let message = AuthenticationSupport.registrationValidationMessage(
            username: username,
            email: email,
            password: registrationPassword
        ) {
            onToast(message, .warning)
            return
        }

        registrationUsername = username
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
        let username = registrationUsername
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
                    code: code,
                    username: username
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

                registrationPassword = ""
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
        cancelLogin(clearEmail: true)
        cancelRegistration(clearValues: true)
        path.removeAll()
        forgotPasswordEmail = ""
    }

    private func isCurrentLoginTask(_ taskID: UInt64) -> Bool {
        loginTaskID == taskID && loginIsSubmitting && !Task.isCancelled
    }

    private func finishLogin(taskID: UInt64) {
        guard loginTaskID == taskID else { return }
        loginPassword = ""
        loginIsSubmitting = false
        loginTask = nil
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
        guard clearValues else { return }
        registrationUsername = ""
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
}
