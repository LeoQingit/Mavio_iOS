import Foundation
import MavioNetwork

@MainActor
final class AuthenticationFlowModel: ObservableObject {
    enum Route: Hashable {
        case login
        case signUp
        case forgotPassword
    }

    @Published var path: [Route] = []
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published private(set) var loginIsSubmitting = false

    // Kept at the enclosing auth-flow lifetime for the registration/reset slices.
    @Published var registrationUsername = ""
    @Published var registrationEmail = ""
    @Published var registrationPassword = ""
    @Published var forgotPasswordEmail = ""

    private let network: AuthenticationNetworkAdapter
    private let onToast: @MainActor @Sendable (String, MavioToastStyle) -> Void
    private let onAuthenticated: @MainActor @Sendable () async -> Void
    private var loginTask: Task<Void, Never>?
    private var loginTaskID: UInt64 = 0

    init(
        network: AuthenticationNetworkAdapter = .live,
        onToast: @escaping @MainActor @Sendable (String, MavioToastStyle) -> Void,
        onAuthenticated: @escaping @MainActor @Sendable () async -> Void
    ) {
        self.network = network
        self.onToast = onToast
        self.onAuthenticated = onAuthenticated
    }

    deinit {
        loginTask?.cancel()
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
        path.removeAll()
        registrationUsername = ""
        registrationEmail = ""
        registrationPassword = ""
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
}
