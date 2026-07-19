import XCTest
import MavioNetwork
@testable import Mavio

final class AuthenticationFlowModelTests: XCTestCase {
    func testAuthenticationSupportValidatesOnlyRequiredAndEmailShape() {
        XCTAssertEqual(
            AuthenticationSupport.loginValidationMessage(email: "  ", password: "password"),
            "Email is required."
        )
        XCTAssertEqual(
            AuthenticationSupport.loginValidationMessage(email: "user@example.com", password: ""),
            "Password is required."
        )
        XCTAssertEqual(
            AuthenticationSupport.loginValidationMessage(email: "not-an-email", password: "any"),
            "Please enter a valid email."
        )
        XCTAssertNil(
            AuthenticationSupport.loginValidationMessage(
                email: " USER+tag@Example.COM ",
                password: "backend-decides-policy"
            )
        )
    }

    func testAuthenticationSupportProducesLowercaseSHA256HexFromUTF8() {
        let hash = AuthenticationSupport.sha256Hex("password")

        XCTAssertEqual(
            hash,
            "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8"
        )
        XCTAssertEqual(hash.count, 64)
        XCTAssertNotNil(hash.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression))
    }

    func testAuthenticationSupportMapsStableFailuresWithoutRawBackendText() {
        let secret = "server-controlled-secret"
        let unknownBackend = NetworkError.backend(
            BackendError(code: "Unrecognized", detail: .string(secret), msg: secret),
            statusCode: 400,
            data: Data(secret.utf8)
        )
        let limited = NetworkError.backend(
            BackendError(
                code: "TooManyRequests",
                detail: .object(["retry_after": .int(12), "raw": .string(secret)]),
                msg: secret
            ),
            statusCode: 429,
            data: Data(secret.utf8)
        )

        XCTAssertEqual(
            AuthenticationSupport.failureMessage(
                for: NetworkError.httpStatus(statusCode: 401, data: Data(secret.utf8))
            ),
            "Incorrect email or password."
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(
                for: NetworkError.requestFailed(URLError(.notConnectedToInternet))
            ),
            "You appear to be offline. Please try again."
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(for: limited),
            "Please try again in 12 seconds."
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(for: unknownBackend),
            "Something went wrong. Please try again."
        )
        for result in [
            AuthenticationSupport.failureMessage(for: limited),
            AuthenticationSupport.failureMessage(for: unknownBackend)
        ] {
            XCTAssertFalse(result.contains(secret))
        }
    }

    @MainActor
    func testLoginSubmitAdmitsThenSendsNormalizedHashedPayloadAndCommitsBeforeAuthentication() async {
        let jwt = JwtDetail(
            token: "remote-token",
            tokenType: "Bearer",
            expiresAtUnixSeconds: 4_102_444_800
        )
        let probe = AuthenticationProbe(jwt: jwt)
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { try await probe.begin() },
                signIn: { try await probe.signIn($0) },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await probe.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { await probe.isGenerationCurrent($0) },
                revokeUncommittedSession: { await probe.revoke($0) }
            ),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: { await probe.authenticate() }
        )
        model.loginEmail = "  User@Example.COM  "
        model.loginPassword = "password"

        let eventsBeforeSubmit = await probe.events
        XCTAssertEqual(eventsBeforeSubmit, [])
        model.submitLogin()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        let events = await probe.events
        XCTAssertEqual(events, ["begin", "signIn", "commit", "authenticated"])
        let payload = await probe.payload
        XCTAssertEqual(
            payload,
            .emailPassword(
                email: "user@example.com",
                passwordHash: "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8"
            )
        )
        let committedGeneration = await probe.committedGeneration
        XCTAssertEqual(committedGeneration, 41)
        XCTAssertEqual(model.loginEmail, "user@example.com")
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertFalse(model.loginIsSubmitting)
    }

    @MainActor
    func testReservedZeroAdmissionEndsSilentlyWithoutSending() async {
        let probe = AuthenticationProbe(jwt: jwt(), beginGeneration: 0)
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { XCTFail("Reserved admission must not authenticate") }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        let events = await probe.events
        XCTAssertEqual(events, ["begin"])
        XCTAssertEqual(toasts.map(\.0), [])
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertFalse(model.loginIsSubmitting)
    }

    @MainActor
    func testInvalidLoginUsesWarningToastWithoutAdmittingOrHashingARequest() async {
        let probe = AuthenticationProbe(jwt: jwt())
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { XCTFail("Invalid input must not authenticate") }
        )
        model.loginEmail = "invalid"
        model.loginPassword = "plaintext"

        model.submitLogin()
        await Task.yield()

        let events = await probe.events
        let payload = await probe.payload
        XCTAssertEqual(events, [])
        XCTAssertNil(payload)
        XCTAssertEqual(toasts.map(\.0), ["Please enter a valid email."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertEqual(model.loginPassword, "")
    }

    @MainActor
    func testAuthFlowResetClearsAllTransientPlaintextAndNavigation() {
        let model = AuthenticationFlowModel(
            network: adapter(AuthenticationProbe(jwt: jwt())),
            onToast: { _, _ in },
            onAuthenticated: {}
        )
        model.loginEmail = "login@example.com"
        model.loginPassword = "login-password"
        model.registrationUsername = "username"
        model.registrationEmail = "registration@example.com"
        model.registrationPassword = "registration-password"
        model.forgotPasswordEmail = "forgot@example.com"
        model.path = [.login, .forgotPassword]

        model.reset()

        XCTAssertEqual(model.loginEmail, "")
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertEqual(model.registrationUsername, "")
        XCTAssertEqual(model.registrationEmail, "")
        XCTAssertEqual(model.registrationPassword, "")
        XCTAssertEqual(model.forgotPasswordEmail, "")
        XCTAssertEqual(model.path, [])
    }

    @MainActor
    func testSecondLoginTapIsIgnoredWhileRequestIsPending() async {
        let gate = LoginRequestGate(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { await gate.begin() },
                signIn: { try await gate.signIn($0) },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await gate.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        model.submitLogin()
        await gate.waitUntilSignInStarts()

        let beginCount = await gate.beginCount
        let signInCount = await gate.signInCount
        XCTAssertEqual(beginCount, 1)
        XCTAssertEqual(signInCount, 1)
        XCTAssertTrue(model.loginIsSubmitting)

        await gate.releaseSignIn()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }
        XCTAssertFalse(model.loginIsSubmitting)
    }

    @MainActor
    func testPageExitCancelsLoginAndIgnoresLateCompletion() async {
        let gate = LoginRequestGate(jwt: jwt())
        var toasts: [String] = []
        var authenticated = false
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { await gate.begin() },
                signIn: { try await gate.signIn($0) },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await gate.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { await gate.revoke($0) }
            ),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { authenticated = true }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"
        model.submitLogin()
        await gate.waitUntilSignInStarts()

        model.loginPageDisappeared()
        await gate.releaseSignIn()
        for _ in 0..<100 { await Task.yield() }

        let commitCount = await gate.commitCount
        XCTAssertEqual(commitCount, 0)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(authenticated)
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertFalse(model.loginIsSubmitting)
    }

    @MainActor
    func testFailedDurableCommitRevokesCapturedJWTAndStaysInAuthentication() async {
        let probe = AuthenticationProbe(jwt: jwt(), commitResult: false)
        var toasts: [(String, MavioToastStyle)] = []
        var authenticated = false
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { authenticated = true }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        let events = await probe.events
        XCTAssertEqual(events, ["begin", "signIn", "commit", "generation", "revoke"])
        XCTAssertEqual(toasts.map(\.0), ["Something went wrong. Please try again."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertFalse(authenticated)
        XCTAssertEqual(model.loginPassword, "")
    }

    @MainActor
    func testStaleCommitFailureRevokesCapturedJWTWithoutToast() async {
        let probe = AuthenticationProbe(
            jwt: jwt(),
            commitResult: false,
            generationCurrent: false
        )
        var toasts: [String] = []
        var authenticated = false
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { authenticated = true }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        let events = await probe.events
        XCTAssertEqual(events, ["begin", "signIn", "commit", "generation", "revoke"])
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(authenticated)
        XCTAssertFalse(model.loginIsSubmitting)
    }

    @MainActor
    func testDurableCommitSuccessRoutesEvenWhenPageDisappearsDuringCommit() async {
        let gate = CommitResultGate(jwt: jwt())
        var authenticated = false
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 91 },
                signIn: { await gate.signIn($0) },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await gate.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in XCTFail("Committed JWT must not be revoked") }
            ),
            onToast: { _, _ in XCTFail("Committed success must not show a Toast") },
            onAuthenticated: { authenticated = true }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"
        model.submitLogin()
        await gate.waitUntilCommitStarts()

        model.loginPageDisappeared()
        await gate.releaseCommit(result: true)
        for _ in 0..<100 where !authenticated { await Task.yield() }

        XCTAssertTrue(authenticated)
        XCTAssertEqual(model.loginPassword, "")
    }

    @MainActor
    func testSubmitImmediatelyClearsPublishedPasswordWhileAdmissionUsesCapturedValue() async {
        let gate = LoginAdmissionGate(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { try await gate.begin() },
                signIn: { await gate.signIn($0) },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in true },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        XCTAssertEqual(model.loginPassword, "")
        await gate.waitUntilAdmissionStarts()
        await gate.releaseAdmission()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        let payload = await gate.payload
        XCTAssertEqual(
            payload,
            .emailPassword(
                email: "user@example.com",
                passwordHash: "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8"
            )
        )
    }

    @MainActor
    func testRequestFailureShowsOneMappedWarningToastAndClearsPassword() async {
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 51 },
                signIn: { _ in
                    throw NetworkError.unauthorized(
                        BackendError(
                            code: "InvalidCredentials",
                            detail: .string("raw detail"),
                            msg: "raw message"
                        ),
                        data: Data()
                    )
                },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in
                    XCTFail("Failure must not commit")
                    return false
                },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { XCTFail("Failure must not authenticate") }
        )
        model.loginEmail = "user@example.com"
        model.loginPassword = "password"

        model.submitLogin()
        for _ in 0..<100 where model.loginIsSubmitting { await Task.yield() }

        XCTAssertEqual(toasts.map(\.0), ["Incorrect email or password."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertEqual(model.loginPassword, "")
    }

    private func adapter(_ probe: AuthenticationProbe) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { try await probe.begin() },
            signIn: { try await probe.signIn($0) },
            requestCode: { _, _ in },
            resetPassword: { _, _, _ in },
            commitAuthSession: { await probe.commit($0, generation: $1) },
            isAuthSessionGenerationCurrent: { await probe.isGenerationCurrent($0) },
            revokeUncommittedSession: { await probe.revoke($0) }
        )
    }

    private func jwt() -> JwtDetail {
        JwtDetail(
            token: "remote-token",
            tokenType: "Bearer",
            expiresAtUnixSeconds: 4_102_444_800
        )
    }
}

private actor AuthenticationProbe {
    let jwt: JwtDetail
    let beginGeneration: UInt64
    let commitResult: Bool
    let generationCurrent: Bool
    private(set) var events: [String] = []
    private(set) var payload: AuthPayload?
    private(set) var committedGeneration: UInt64?

    init(
        jwt: JwtDetail,
        beginGeneration: UInt64 = 41,
        commitResult: Bool = true,
        generationCurrent: Bool = true
    ) {
        self.jwt = jwt
        self.beginGeneration = beginGeneration
        self.commitResult = commitResult
        self.generationCurrent = generationCurrent
    }

    func begin() throws -> UInt64 {
        events.append("begin")
        return beginGeneration
    }

    func signIn(_ payload: AuthPayload) throws -> JwtDetail {
        events.append("signIn")
        self.payload = payload
        return jwt
    }

    func commit(_ jwt: JwtDetail, generation: UInt64) -> Bool {
        XCTAssertEqual(jwt, self.jwt)
        events.append("commit")
        committedGeneration = generation
        return commitResult
    }

    func isGenerationCurrent(_ generation: UInt64) -> Bool {
        events.append("generation")
        return generationCurrent
    }

    func revoke(_ jwt: JwtDetail) {
        XCTAssertEqual(jwt, self.jwt)
        events.append("revoke")
    }

    func authenticate() {
        events.append("authenticated")
    }
}

private actor CommitResultGate {
    let jwt: JwtDetail
    private var commitContinuation: CheckedContinuation<Bool, Never>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func signIn(_ payload: AuthPayload) -> JwtDetail {
        guard case .emailPassword = payload else {
            XCTFail("Expected email login payload")
            return jwt
        }
        return jwt
    }

    func commit(_ jwt: JwtDetail, generation: UInt64) async -> Bool {
        XCTAssertEqual(jwt, self.jwt)
        XCTAssertEqual(generation, 91)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { commitContinuation = $0 }
        } onCancel: {
            // Explicit release proves durable success wins the page-exit race.
        }
    }

    func waitUntilCommitStarts() async {
        while commitContinuation == nil { await Task.yield() }
    }

    func releaseCommit(result: Bool) {
        commitContinuation?.resume(returning: result)
        commitContinuation = nil
    }
}

private actor LoginAdmissionGate {
    let jwt: JwtDetail
    private(set) var payload: AuthPayload?
    private var admissionStarted = false
    private var admissionContinuation: CheckedContinuation<Void, Error>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func begin() async throws -> UInt64 {
        admissionStarted = true
        try await withCheckedThrowingContinuation { admissionContinuation = $0 }
        return 101
    }

    func waitUntilAdmissionStarts() async {
        while !admissionStarted { await Task.yield() }
    }

    func releaseAdmission() {
        admissionContinuation?.resume()
        admissionContinuation = nil
    }

    func signIn(_ payload: AuthPayload) -> JwtDetail {
        self.payload = payload
        return jwt
    }
}

private actor LoginRequestGate {
    let jwt: JwtDetail
    private(set) var beginCount = 0
    private(set) var signInCount = 0
    private(set) var commitCount = 0
    private var signInContinuation: CheckedContinuation<Void, Never>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func begin() -> UInt64 {
        beginCount += 1
        return 73
    }

    func signIn(_ payload: AuthPayload) async throws -> JwtDetail {
        guard case .emailPassword = payload else {
            XCTFail("Expected email login payload")
            throw CancellationError()
        }
        signInCount += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { signInContinuation = $0 }
        } onCancel: {
            // The test releases the transport explicitly to prove stale completion fencing.
        }
        return jwt
    }

    func waitUntilSignInStarts() async {
        while signInCount == 0 { await Task.yield() }
    }

    func releaseSignIn() {
        signInContinuation?.resume()
        signInContinuation = nil
    }

    func commit(_ jwt: JwtDetail, generation: UInt64) -> Bool {
        XCTAssertEqual(jwt, self.jwt)
        XCTAssertEqual(generation, 73)
        commitCount += 1
        return true
    }

    func revoke(_ jwt: JwtDetail) {
        XCTAssertEqual(jwt, self.jwt)
    }
}
