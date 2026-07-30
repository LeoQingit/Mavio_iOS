import CryptoKit
import Foundation
import MavioNetwork

enum AppleAuthorizationFailure: Error, Equatable, Sendable {
    case cancelled
    case invalidIdentityToken
    case missingPresentationAnchor
}

struct AuthenticationNetworkAdapter: Sendable {
    let beginAuthSessionCommit: @Sendable () async throws -> UInt64
    let signIn: @Sendable (AuthPayload) async throws -> JwtDetail
    let requestCode: @Sendable (String, CodePurpose) async throws -> Void
    let checkResetCode: @Sendable (String, String) async throws -> Void
    let resetPassword: @Sendable (String, String, String) async throws -> Void
    let redeemInvite: @Sendable (String) async throws -> UserView
    let commitAuthSession: @Sendable (JwtDetail, UInt64) async -> Bool
    let isAuthSessionGenerationCurrent: @Sendable (UInt64) async -> Bool
    let revokeUncommittedSession: @Sendable (JwtDetail) async -> Void

    init(
        beginAuthSessionCommit: @escaping @Sendable () async throws -> UInt64,
        signIn: @escaping @Sendable (AuthPayload) async throws -> JwtDetail,
        requestCode: @escaping @Sendable (String, CodePurpose) async throws -> Void,
        checkResetCode: @escaping @Sendable (String, String) async throws -> Void = { _, _ in
            throw CancellationError()
        },
        resetPassword: @escaping @Sendable (String, String, String) async throws -> Void,
        redeemInvite: @escaping @Sendable (String) async throws -> UserView = { _ in
            throw CancellationError()
        },
        commitAuthSession: @escaping @Sendable (JwtDetail, UInt64) async -> Bool,
        isAuthSessionGenerationCurrent: @escaping @Sendable (UInt64) async -> Bool,
        revokeUncommittedSession: @escaping @Sendable (JwtDetail) async -> Void
    ) {
        self.beginAuthSessionCommit = beginAuthSessionCommit
        self.signIn = signIn
        self.requestCode = requestCode
        self.checkResetCode = checkResetCode
        self.resetPassword = resetPassword
        self.redeemInvite = redeemInvite
        self.commitAuthSession = commitAuthSession
        self.isAuthSessionGenerationCurrent = isAuthSessionGenerationCurrent
        self.revokeUncommittedSession = revokeUncommittedSession
    }

    static let live = AuthenticationNetworkAdapter(
        beginAuthSessionCommit: {
            try await MavioAPIClient.beginAuthSessionCommitAdmission()
        },
        signIn: { payload in
            try await MavioAPIClient.send(MavioAuthAPI.signIn(payload))
        },
        requestCode: { email, purpose in
            _ = try await MavioAPIClient.send(
                MavioVerificationAPI.requestCode(email: email, purpose: purpose)
            )
        },
        checkResetCode: { email, code in
            _ = try await MavioAPIClient.send(
                MavioUserAPI.checkResetCode(email: email, code: code)
            )
        },
        resetPassword: { email, code, passwordHash in
            _ = try await MavioAPIClient.send(
                MavioUserAPI.resetPassword(
                    email: email,
                    code: code,
                    newPasswordHash: passwordHash
                )
            )
        },
        redeemInvite: { code in
            try await MavioAPIClient.send(MavioUserAPI.redeemInvite(code: code))
        },
        commitAuthSession: { jwt, generation in
            await MavioAPIClient.commitAuthSession(
                jwt,
                expectedSessionGeneration: generation
            )
        },
        isAuthSessionGenerationCurrent: { generation in
            await UserCore.shared.sessionGeneration() == generation
        },
        revokeUncommittedSession: { jwt in
            try? await MavioAPIClient.sendUncommittedSessionRevoke(jwt: jwt)
        }
    )
}

enum AuthenticationSupport {
    static let unknownFailureMessage = "Something went wrong. Please try again."
    static let invalidVerificationCodeMessage = "The verification code is invalid."
    static let appleSignupRequiredMessage =
        "This Apple account isn’t registered. Please sign up with email."

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func loginValidationMessage(email: String, password: String) -> String? {
        if let message = emailValidationMessage(email) { return message }
        guard !password.isEmpty else { return "Password is required." }
        return nil
    }

    static func emailValidationMessage(_ email: String) -> String? {
        let email = normalizedEmail(email)
        guard !email.isEmpty else { return "Email is required." }
        guard email.range(
            of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#,
            options: .regularExpression
        ) != nil else {
            return "Please enter a valid email."
        }
        return nil
    }

    static func registrationValidationMessage(
        email: String,
        password: String,
        confirmation: String
    ) -> String? {
        if let message = loginValidationMessage(email: email, password: password) {
            return message
        }
        guard !confirmation.isEmpty else { return "Please confirm your password." }
        guard password == confirmation else { return "Passwords do not match." }
        return nil
    }

    static func sha256Hex(_ plaintext: String) -> String {
        SHA256.hash(data: Data(plaintext.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func verificationCodeDigits(_ text: String) -> String {
        String(
            text.unicodeScalars
                .filter { (48...57).contains($0.value) }
                .prefix(6)
                .map(Character.init)
        )
    }

    static func registrationCodeValidationMessage(_ code: String) -> String? {
        verificationCodeDigits(code).count == 6
            ? nil
            : "Please enter the six-digit verification code."
    }

    static func passwordResetValidationMessage(
        newPassword: String,
        confirmation: String
    ) -> String? {
        guard !newPassword.isEmpty else { return "New password is required." }
        guard !confirmation.isEmpty else { return "Please confirm your new password." }
        guard newPassword == confirmation else { return "Passwords do not match." }
        return nil
    }

    static func isResetCodeRejection(_ error: any Error) -> Bool {
        switch error as? NetworkError {
        case .backend(_, let statusCode, _), .httpStatus(let statusCode, _):
            return statusCode == 400
        default:
            return false
        }
    }

    static func passwordResetFailureMessage(for error: any Error) -> String {
        guard isResetCodeRejection(error) else {
            return failureMessage(for: error)
        }
        if case .backend(let backend, _, _) = error as? NetworkError,
           let message = backendProvidedMessage(backend) {
            return message
        }
        return invalidVerificationCodeMessage
    }

    static func failureMessage(for error: any Error) -> String {
        if isOffline(error) {
            return "You appear to be offline. Please try again."
        }
        guard let networkError = error as? NetworkError else {
            return unknownFailureMessage
        }
        switch networkError {
        case .unauthorized(let backend, _):
            return backendMessage(backend, fallback: "Incorrect email or password.")
        case .backend(let backend, let statusCode, _):
            return backendMessage(
                backend,
                fallback: localBackendMessage(backend, statusCode: statusCode)
            )
        case .httpStatus(let statusCode, _):
            if statusCode == 401 {
                return "Incorrect email or password."
            }
            if statusCode == 429 {
                return rateLimitMessage(detail: nil)
            }
            return unknownFailureMessage
        default:
            return unknownFailureMessage
        }
    }

    static func appleFailureMessage(for error: any Error) -> String? {
        if error is CancellationError { return nil }
        if case AppleAuthorizationFailure.cancelled = error { return nil }
        let backend: BackendError?
        switch error as? NetworkError {
        case .backend(let error, _, _):
            backend = error
        case .unauthorized(let error, _):
            backend = error
        default:
            backend = nil
        }
        if let message = backendProvidedMessage(backend) {
            return message
        }
        if backend?.code == "UsernameRequired"
            || backend?.code == "MissingRequiredSignUpItem" {
            return appleSignupRequiredMessage
        }
        if case .unauthorized = error as? NetworkError {
            return unknownFailureMessage
        }
        return failureMessage(for: error)
    }

    static func referralFailureMessage(for error: any Error) -> String? {
        if isOffline(error) {
            return "You appear to be offline. Please try again."
        }
        guard let networkError = error as? NetworkError else {
            return unknownFailureMessage
        }
        switch networkError {
        case .unauthorized:
            return nil
        case .backend(let backend, let statusCode, _):
            return backendProvidedMessage(backend)
                ?? (statusCode == 400 || statusCode == 409
                    ? "Invalid referral code."
                    : unknownFailureMessage)
        case .httpStatus(let statusCode, _):
            if statusCode == 401 { return nil }
            return statusCode == 400 || statusCode == 409
                ? "Invalid referral code."
                : unknownFailureMessage
        default:
            return unknownFailureMessage
        }
    }

    /// Prefer the server-provided message when present; the backend owns whether
    /// its `msg` is safe to display. Returns nil when there is no usable message.
    private static func backendProvidedMessage(_ backend: BackendError?) -> String? {
        guard let trimmed = backend?.msg.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func backendMessage(
        _ backend: BackendError?,
        fallback: @autoclosure () -> String
    ) -> String {
        backendProvidedMessage(backend) ?? fallback()
    }

    private static func localBackendMessage(_ backend: BackendError, statusCode: Int) -> String {
        if statusCode == 429 {
            return rateLimitMessage(detail: backend.detail)
        }
        switch backend.code {
        case "InvalidCredentials", "Unauthorized":
            return "Incorrect email or password."
        case "EmailTaken":
            return "An account with this email already exists."
        case "UsernameTaken":
            return "This username is already taken."
        case "InvalidVerificationCode":
            return invalidVerificationCodeMessage
        default:
            return unknownFailureMessage
        }
    }

    private static func rateLimitMessage(detail: JSONValue?) -> String {
        guard let seconds = retryWaitSeconds(in: detail) else {
            return "Too many attempts. Please try again later."
        }
        return "Please try again in \(seconds) seconds."
    }

    private static func retryWaitSeconds(in detail: JSONValue?) -> UInt64? {
        guard case .object(let values) = detail else { return nil }
        for key in ["retry_after", "retry_after_seconds", "wait_seconds", "seconds"] {
            switch values[key] {
            case .int(let value) where value > 0:
                return UInt64(value)
            case .uint(let value) where value > 0:
                return value
            default:
                continue
            }
        }
        return nil
    }

    private static func isOffline(_ error: any Error) -> Bool {
        if let urlError = error as? URLError {
            return urlError.code == .notConnectedToInternet
                || urlError.code == .networkConnectionLost
                || urlError.code == .internationalRoamingOff
                || urlError.code == .dataNotAllowed
        }
        if case .requestFailed(let underlying) = error as? NetworkError {
            return isOffline(underlying)
        }
        return false
    }
}
