import Combine
import XCTest
import MavioNetwork
@testable import Mavio

final class AuthenticationFlowModelTests: XCTestCase {
    @MainActor
    func testEmptyRegistrationReferralCodeIsRejectedLocally() async {
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 0 },
                signIn: { _ in throw CancellationError() },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                redeemInvite: { _ in
                    XCTFail("Empty referral code must not reach the backend")
                    throw CancellationError()
                },
                commitAuthSession: { _, _ in false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.referralCode = " \n "

        model.submitReferralCode()
        await Task.yield()

        XCTAssertEqual(toasts.map(\.0), ["Please enter a referral code."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertFalse(model.referralIsSubmitting)
        XCTAssertEqual(model.referralCode, "")
    }

    @MainActor
    func testSuccessfulRegistrationReferralRedemptionPublishesAndCompletesPageState() async {
        let probe = ReferralRedemptionProbe(
            result: .success(referralUserView(inviteRedeemed: true))
        )
        var publishedUsers: [UserView] = []
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onReferralRedeemed: {
                publishedUsers.append($0)
                return true
            },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "  friend42 \n"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        let codes = await probe.codes
        XCTAssertEqual(codes, ["FRIEND42"])
        XCTAssertEqual(publishedUsers.map(\.id), ["redeemed-user"])
        XCTAssertEqual(model.referralCode, "FRIEND42")
        XCTAssertFalse(model.referralIsSubmitting)
        XCTAssertTrue(model.referralWasRedeemed)
        XCTAssertFalse(model.referralModalIsPresented)
        XCTAssertEqual(toasts.map(\.0), ["Referral code redeemed successfully."])
        XCTAssertEqual(toasts.map(\.1), [.success])
    }

    @MainActor
    func testRegistrationReferralFailurePrefersNonblankBackendMessage() async {
        let error = NetworkError.backend(
            BackendError(
                code: "InviteRejected",
                detail: nil,
                msg: "  This code has already been redeemed. \n"
            ),
            statusCode: 400,
            data: Data()
        )
        let probe = ReferralRedemptionProbe(result: .failure(error))
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(toasts.map(\.0), ["This code has already been redeemed."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testRegistrationReferralBusinessRejectionWithoutMessageUsesInvalidCodeFallback() async {
        let error = NetworkError.backend(
            BackendError(code: "InviteRejected", detail: nil, msg: " \n "),
            statusCode: 400,
            data: Data()
        )
        let probe = ReferralRedemptionProbe(result: .failure(error))
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertEqual(toasts, ["Invalid referral code."])
    }

    @MainActor
    func testRegistrationReferralBareClientRejectionUsesInvalidCodeFallback() async {
        let probe = ReferralRedemptionProbe(
            result: .failure(NetworkError.httpStatus(statusCode: 400, data: Data()))
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertEqual(toasts, ["Invalid referral code."])
    }

    @MainActor
    func testRegistrationReferralTransientHTTPFailuresUseUnknownFallback() async {
        for statusCode in [408, 429] {
            let probe = ReferralRedemptionProbe(
                result: .failure(
                    NetworkError.httpStatus(statusCode: statusCode, data: Data())
                )
            )
            var toasts: [String] = []
            let model = AuthenticationFlowModel(
                network: referralAdapter(probe),
                onToast: { text, _ in toasts.append(text) },
                onAuthenticated: {}
            )
            model.presentReferralModal()
            model.referralCode = "friend42"

            model.submitReferralCode()
            for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

            XCTAssertTrue(model.referralModalIsPresented)
            XCTAssertEqual(
                toasts,
                ["Something went wrong. Please try again."],
                "Unexpected fallback for HTTP \(statusCode)"
            )
        }
    }

    @MainActor
    func testUnauthorizedRegistrationReferralDoesNotProduceReferralToast() async {
        let probe = ReferralRedemptionProbe(
            result: .failure(NetworkError.unauthorized(nil, data: Data()))
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testUnauthorizedRegistrationReferralIgnoresBackendMessage() async {
        let probe = ReferralRedemptionProbe(
            result: .failure(
                NetworkError.unauthorized(
                    BackendError(
                        code: "Unauthorized",
                        detail: nil,
                        msg: "This 401 message must not become a referral toast."
                    ),
                    data: Data()
                )
            )
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testRegistrationReferralOfflineFailureUsesOfflineFallback() async {
        let probe = ReferralRedemptionProbe(
            result: .failure(NetworkError.requestFailed(URLError(.notConnectedToInternet)))
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertEqual(toasts, ["You appear to be offline. Please try again."])
    }

    @MainActor
    func testRegistrationReferralTransientFailureUsesUnknownFallback() async {
        let probe = ReferralRedemptionProbe(
            result: .failure(NetworkError.requestFailed(URLError(.timedOut)))
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertEqual(toasts, ["Something went wrong. Please try again."])
    }

    @MainActor
    func testRegistrationReferralStalePublicationSuppressesSuccessFeedback() async {
        let probe = ReferralRedemptionProbe(
            result: .success(referralUserView(inviteRedeemed: true))
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onReferralRedeemed: { _ in false },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        for _ in 0..<100 where model.referralIsSubmitting { await Task.yield() }

        XCTAssertTrue(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testClosingRegistrationReferralModalCancelsDuplicateRequestAndSuppressesLateSuccess() async {
        let gate = ReferralRedemptionGate()
        var publicationCount = 0
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 0 },
                signIn: { _ in throw CancellationError() },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                redeemInvite: { try await gate.redeem(code: $0) },
                commitAuthSession: { _, _ in false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { text, _ in toasts.append(text) },
            onReferralRedeemed: { _ in
                publicationCount += 1
                return true
            },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"

        model.submitReferralCode()
        model.submitReferralCode()
        await gate.waitUntilStarted()
        XCTAssertTrue(model.referralIsSubmitting)
        let requestCount = await gate.requestCount
        XCTAssertEqual(requestCount, 1)

        model.dismissReferralModal()
        XCTAssertFalse(model.referralIsSubmitting)
        XCTAssertFalse(model.referralModalIsPresented)
        await gate.release(with: referralUserView(inviteRedeemed: true))
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(publicationCount, 0)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.referralWasRedeemed)
    }

    @MainActor
    func testClosingModalDuringReferralPublicationCannotWriteUserOrShowFeedback() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let publication = ReferralPublicationGate()
        let initial = referralUserView(
            inviteRedeemed: false,
            username: "prefetch",
            balance: 0
        )
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { initial },
            prepareRegistrationReferralPublication: { await publication.prepare() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "registration-session"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        await state.waitForCurrentUserRefreshForTesting()
        let probe = ReferralRedemptionProbe(
            result: .success(
                referralUserView(
                    inviteRedeemed: true,
                    username: "redeemed",
                    balance: 25
                )
            )
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: referralAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onReferralRedeemed: { user in
                await state.publishRegistrationReferralRedemption(user)
            },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"
        model.submitReferralCode()
        await publication.waitUntilBlocked()

        model.dismissReferralModal()
        await publication.release()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertFalse(model.referralIsSubmitting)
        XCTAssertFalse(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(toasts, [])
        XCTAssertEqual(state.currentUser.username, "@prefetch")
        let authoritative = await userCore.currentSnapshot()
        XCTAssertEqual(authoritative?.username, "prefetch")
    }

    @MainActor
    func testLeavingRegistrationSuccessPageCancelsAndClearsReferralState() async {
        let gate = ReferralRedemptionGate()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 0 },
                signIn: { _ in throw CancellationError() },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                redeemInvite: { try await gate.redeem(code: $0) },
                commitAuthSession: { _, _ in false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.presentReferralModal()
        model.referralCode = "friend42"
        model.submitReferralCode()
        await gate.waitUntilStarted()

        model.registrationSuccessPageDisappeared()
        await gate.release(with: referralUserView(inviteRedeemed: true))
        for _ in 0..<100 { await Task.yield() }

        XCTAssertFalse(model.referralIsSubmitting)
        XCTAssertFalse(model.referralModalIsPresented)
        XCTAssertFalse(model.referralWasRedeemed)
        XCTAssertEqual(model.referralCode, "")
        XCTAssertEqual(toasts, [])
    }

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

    func testRegistrationSupportValidatesOnlyRequiredFieldsAndEmailShape() {
        XCTAssertEqual(
            AuthenticationSupport.registrationValidationMessage(
                email: "  ",
                password: "password",
                confirmation: "password"
            ),
            "Email is required."
        )
        XCTAssertEqual(
            AuthenticationSupport.registrationValidationMessage(
                email: "invalid",
                password: "password",
                confirmation: "password"
            ),
            "Please enter a valid email."
        )
        XCTAssertEqual(
            AuthenticationSupport.registrationValidationMessage(
                email: "user@example.com",
                password: "",
                confirmation: ""
            ),
            "Password is required."
        )
        XCTAssertNil(
            AuthenticationSupport.registrationValidationMessage(
                email: " USER+tag@Example.COM ",
                password: "backend-decides-policy",
                confirmation: "backend-decides-policy"
            )
        )
        XCTAssertEqual(
            AuthenticationSupport.registrationValidationMessage(
                email: "user@example.com",
                password: "password",
                confirmation: ""
            ),
            "Please confirm your password."
        )
        XCTAssertEqual(
            AuthenticationSupport.registrationValidationMessage(
                email: "user@example.com",
                password: "password",
                confirmation: "different"
            ),
            "Passwords do not match."
        )
    }

    @MainActor
    func testForgotPasswordRequestsResetCodeAndStartsDeadlineOnlyAfterSuccess() async {
        let now = ContinuousClock.now
        let probe = PasswordResetProbe()
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = " USER@Example.COM "

        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }

        let requests = await probe.codeRequests
        XCTAssertEqual(requests, [.init(email: "user@example.com", purpose: .resetPassword)])
        XCTAssertEqual(model.forgotPasswordEmail, "user@example.com")
        XCTAssertEqual(model.resetResendDeadline, now.advanced(by: .seconds(60)))
        XCTAssertEqual(model.resetDestination, .verification)
        XCTAssertTrue(model.resetDestinationIsPresented)
    }

    @MainActor
    func testPasswordResetRequiresExplicitSuccessfulCodeCheckBeforePasswordStep() async {
        let probe = PasswordResetProbe()
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = " USER@Example.COM "
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"

        XCTAssertEqual(model.resetDestination, .verification)
        let requestsBeforeVerify = await probe.checkRequests
        XCTAssertEqual(requestsBeforeVerify.count, 0)

        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }

        let checkRequests = await probe.checkRequests
        XCTAssertEqual(checkRequests, [.init(email: "user@example.com", code: "123456")])
        XCTAssertEqual(model.resetDestination, .password)
    }

    @MainActor
    func testPasswordResetCodeCheckValidatesLocallyAndPreservesStateOnBackendFailure() async {
        let probe = PasswordResetProbe()
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        let deadline = model.resetResendDeadline
        model.resetCode = "12345"

        model.verifyPasswordResetCode()
        await Task.yield()

        var checkRequests = await probe.checkRequests
        XCTAssertEqual(checkRequests, [])
        XCTAssertEqual(toasts.map(\.0), ["Please enter the six-digit verification code."])

        await probe.setCheckError(NetworkError.backend(
            BackendError(
                code: "InvalidVerificationCode",
                detail: .string("expired"),
                msg: "This code has expired."
            ),
            statusCode: 400,
            data: Data()
        ))
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }

        checkRequests = await probe.checkRequests
        XCTAssertEqual(checkRequests.count, 1)
        XCTAssertEqual(toasts.map(\.0), [
            "Please enter the six-digit verification code.",
            "This code has expired."
        ])
        XCTAssertEqual(model.resetCode, "123456")
        XCTAssertEqual(model.resetResendDeadline, deadline)
        XCTAssertEqual(model.resetDestination, .verification)
    }

    @MainActor
    func testPasswordResetCodeCheckBareHTTP400UsesInvalidCodeFallback() async {
        let probe = PasswordResetProbe()
        await probe.setCheckError(NetworkError.httpStatus(statusCode: 400, data: Data()))
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"

        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }

        XCTAssertEqual(toasts, ["The verification code is invalid."])
        XCTAssertEqual(model.resetDestination, .verification)
        XCTAssertEqual(model.resetCode, "123456")
    }

    @MainActor
    func testPasswordStepBackPreservesCodeAndDeadlineButRequiresFreshCheck() async {
        let now = ContinuousClock.now
        let probe = PasswordResetProbe()
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.returnToPasswordResetVerification()

        XCTAssertEqual(model.resetDestination, .verification)
        XCTAssertEqual(model.resetCode, "123456")
        XCTAssertEqual(model.resetResendDeadline, now.advanced(by: .seconds(60)))
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")

        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }

        let checks = await probe.checkRequests
        XCTAssertEqual(checks.count, 2)
        XCTAssertEqual(model.resetDestination, .password)
    }

    @MainActor
    func testFinalResetCodeRejectionReturnsToVerificationAndClearsSensitiveInputs() async {
        let now = ContinuousClock.now
        let probe = PasswordResetProbe()
        await probe.setResetError(NetworkError.backend(
            BackendError(
                code: "InvalidVerificationCode",
                detail: .string("expired"),
                msg: "The code expired while resetting."
            ),
            statusCode: 400,
            data: Data()
        ))
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { now },
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.submitPasswordReset()
        for _ in 0..<100 where model.resetIsSubmitting { await Task.yield() }

        XCTAssertEqual(model.resetDestination, .verification)
        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")
        XCTAssertEqual(model.resetResendDeadline, now.advanced(by: .seconds(60)))
        XCTAssertEqual(toasts.map(\.0), ["The code expired while resetting."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testFinalResetBackend400WithoutMessageUsesInvalidCodeFallback() async {
        let probe = PasswordResetProbe()
        await probe.setResetError(NetworkError.backend(
            BackendError(code: "", detail: nil, msg: "  "),
            statusCode: 400,
            data: Data()
        ))
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.submitPasswordReset()
        for _ in 0..<100 where model.resetIsSubmitting { await Task.yield() }

        XCTAssertEqual(toasts, ["The verification code is invalid."])
        XCTAssertEqual(model.resetDestination, .verification)
        XCTAssertEqual(model.resetCode, "")
    }

    @MainActor
    func testResetCodeCheckIgnoresDuplicateAndStaleCompletionAfterEmailChange() async {
        let gate = PasswordResetCheckGate()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 0 },
                signIn: { _ in throw CancellationError() },
                requestCode: { _, _ in },
                checkResetCode: { try await gate.check(email: $0, code: $1) },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "first@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"

        model.verifyPasswordResetCode()
        model.verifyPasswordResetCode()
        await gate.waitUntilCheckStarts()
        let requestCount = await gate.requestCount
        XCTAssertEqual(requestCount, 1)

        model.forgotPasswordEmail = "second@example.com"
        await gate.release()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(model.resetDestination, nil)
        XCTAssertFalse(model.resetIsCheckingCode)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testExplicitPasswordResetHashesThenReturnsToPrefilledLoginWithSuccessToast() async {
        let probe = PasswordResetProbe()
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { XCTFail("Password reset must not authenticate") }
        )
        model.path = [.login, .forgotPassword]
        model.forgotPasswordEmail = " USER@Example.COM "
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.submitPasswordReset()
        for _ in 0..<100 where model.resetIsSubmitting { await Task.yield() }

        let requests = await probe.resetRequests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.email, "user@example.com")
        XCTAssertEqual(requests.first?.code, "123456")
        XCTAssertEqual(
            requests.first?.passwordHash,
            "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8"
        )
        XCTAssertEqual(toasts.map(\.0), ["Password reset successfully."])
        XCTAssertEqual(toasts.map(\.1), [.success])
        XCTAssertEqual(model.path, [.login])
        XCTAssertEqual(model.loginEmail, "user@example.com")
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertFalse(model.resetDestinationIsPresented)
    }

    func testPasswordResetSupportValidatesPasswordAndConfirmation() {
        XCTAssertEqual(
            AuthenticationSupport.registrationCodeValidationMessage("12345"),
            "Please enter the six-digit verification code."
        )
        XCTAssertEqual(
            AuthenticationSupport.passwordResetValidationMessage(
                newPassword: "", confirmation: ""
            ),
            "New password is required."
        )
        XCTAssertEqual(
            AuthenticationSupport.passwordResetValidationMessage(
                newPassword: "password", confirmation: ""
            ),
            "Please confirm your new password."
        )
        XCTAssertEqual(
            AuthenticationSupport.passwordResetValidationMessage(
                newPassword: "password", confirmation: "different"
            ),
            "Passwords do not match."
        )
        XCTAssertNil(
            AuthenticationSupport.passwordResetValidationMessage(
                newPassword: "backend-policy", confirmation: "backend-policy"
            )
        )
    }

    @MainActor
    func testFailedResetResendPreservesDeadlineAndShowsMappedWarning() async {
        let clock = RegistrationTestClock()
        let probe = PasswordResetProbe()
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { clock.now },
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        let deadline = model.resetResendDeadline
        clock.advance(by: .seconds(61))
        await probe.setRequestError(NetworkError.requestFailed(URLError(.notConnectedToInternet)))

        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }

        XCTAssertEqual(model.resetResendDeadline, deadline)
        XCTAssertEqual(toasts.map(\.0), ["You appear to be offline. Please try again."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testSuccessfulResetResendClearsExistingCodeAndRefreshesDeadline() async {
        let clock = RegistrationTestClock()
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(PasswordResetProbe()),
            registrationNow: { clock.now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        let firstDeadline = model.resetResendDeadline
        model.resetCode = "123456"
        clock.advance(by: .seconds(61))

        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }

        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetResendDeadline, clock.now.advanced(by: .seconds(60)))
        XCTAssertNotEqual(model.resetResendDeadline, firstDeadline)
    }

    @MainActor
    func testFailedResetResendPreservesExistingCodeDeadlineAndBackendMessage() async {
        let clock = RegistrationTestClock()
        let probe = PasswordResetProbe()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { clock.now },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        let deadline = model.resetResendDeadline
        model.resetCode = "123456"
        clock.advance(by: .seconds(61))
        await probe.setRequestError(NetworkError.backend(
            BackendError(code: "RateLimited", detail: nil, msg: "Wait before trying again."),
            statusCode: 429,
            data: Data()
        ))

        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }

        XCTAssertEqual(model.resetCode, "123456")
        XCTAssertEqual(model.resetResendDeadline, deadline)
        XCTAssertEqual(toasts, ["Wait before trying again."])
    }

    @MainActor
    func testChangingForgotEmailClearsResetCodeDeadlineAndRoute() async {
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(PasswordResetProbe()),
            onToast: { _, _ in },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "first@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "1a٢234567"

        model.forgotPasswordEmail = "second@example.com"

        XCTAssertEqual(model.resetCode, "")
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertFalse(model.resetDestinationIsPresented)
    }

    @MainActor
    func testResetBackPreservesActiveDeadlineAndReopensWithoutSecondRequest() async {
        let now = ContinuousClock.now
        let probe = PasswordResetProbe()
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            registrationNow: { now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = " USER@Example.COM "
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        let deadline = model.resetResendDeadline
        model.resetCode = "123456"
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.passwordResetNavigationDismissed()

        XCTAssertEqual(model.forgotPasswordEmail, "user@example.com")
        XCTAssertEqual(model.resetResendDeadline, deadline)
        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")
        XCTAssertFalse(model.resetDestinationIsPresented)

        model.requestPasswordResetCode()
        await Task.yield()

        let requests = await probe.codeRequests
        XCTAssertEqual(requests.count, 1)
        XCTAssertTrue(model.resetDestinationIsPresented)
        XCTAssertEqual(model.resetResendDeadline, deadline)
    }

    @MainActor
    func testResetCodeRequestsIgnoreDuplicateAndStaleEmailOrPageCompletions() async {
        let gate = PasswordResetCodeGate()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 0 },
                signIn: { _ in throw CancellationError() },
                requestCode: { try await gate.request(email: $0, purpose: $1) },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "first@example.com"
        model.requestPasswordResetCode()
        model.requestPasswordResetCode()
        await gate.waitUntilRequestStarts(1)
        let requestCount = await gate.requestCount
        XCTAssertEqual(requestCount, 1)

        model.forgotPasswordEmail = "second@example.com"
        await gate.release()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(toasts, [])
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertFalse(model.resetDestinationIsPresented)
        XCTAssertFalse(model.resetIsRequestingCode)

        model.forgotPasswordEmail = "third@example.com"
        model.requestPasswordResetCode()
        await gate.waitUntilRequestStarts(2)
        model.forgotPasswordNavigationDismissed()
        await gate.release()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(toasts, [])
        XCTAssertEqual(model.forgotPasswordEmail, "")
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertFalse(model.resetDestinationIsPresented)
    }

    @MainActor
    func testFailedPasswordResetPreservesInputsAndShowsStableWarning() async {
        let probe = PasswordResetProbe()
        await probe.setResetError(NetworkError.requestFailed(URLError(.notConnectedToInternet)))
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.path = [.login, .forgotPassword]
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.submitPasswordReset()
        for _ in 0..<100 where model.resetIsSubmitting { await Task.yield() }

        XCTAssertEqual(toasts.map(\.0), ["You appear to be offline. Please try again."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertEqual(model.path, [.login, .forgotPassword])
        XCTAssertEqual(model.resetCode, "123456")
        XCTAssertEqual(model.resetNewPassword, "password")
        XCTAssertEqual(model.resetPasswordConfirmation, "password")
        XCTAssertTrue(model.resetDestinationIsPresented)
    }

    @MainActor
    func testResetSubmitIgnoresDuplicateTapAndCanceledLateCompletion() async {
        let gate = PasswordResetGate()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { XCTFail("Reset must not admit"); return 0 },
                signIn: { _ in XCTFail("Reset must not sign in"); throw CancellationError() },
                requestCode: { _, purpose in XCTAssertEqual(purpose, .resetPassword) },
                checkResetCode: { _, _ in },
                resetPassword: { try await gate.reset(email: $0, code: $1, hash: $2) },
                commitAuthSession: { _, _ in XCTFail("Reset must not commit"); return false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"

        model.submitPasswordReset()
        model.submitPasswordReset()
        await gate.waitUntilResetStarts()
        let requestCount = await gate.requestCount
        XCTAssertEqual(requestCount, 1)

        model.passwordResetNavigationDismissed()
        await gate.release()
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(toasts, [])
        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")
        XCTAssertFalse(model.resetIsSubmitting)
    }

    @MainActor
    func testPendingResetCodeRequestBlocksVerificationCheck() async {
        let clock = RegistrationTestClock()
        let gate = PasswordResetCrossingGate()
        let model = AuthenticationFlowModel(
            network: passwordResetCrossingAdapter(gate),
            registrationNow: { clock.now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        let initialRequestStarted = await gate.waitForCodeRequest(count: 1)
        XCTAssertTrue(initialRequestStarted)
        let initialDeadline = ContinuousClock.now.advanced(by: .seconds(1))
        while model.resetIsRequestingCode, ContinuousClock.now < initialDeadline {
            await Task.yield()
        }
        XCTAssertFalse(model.resetIsRequestingCode)
        clock.advance(by: .seconds(61))
        model.requestPasswordResetCode()
        let resendStarted = await gate.waitForCodeRequest(count: 2)
        XCTAssertTrue(resendStarted)
        model.resetCode = "123456"

        model.verifyPasswordResetCode()
        await gate.releaseCode()
        for _ in 0..<100 where model.resetIsRequestingCode || model.resetIsCheckingCode {
            await Task.yield()
        }

        let checkCount = await gate.resetCheckRequestCount
        XCTAssertEqual(checkCount, 0)
        XCTAssertEqual(model.resetDestination, .verification)
    }

    @MainActor
    func testPendingResetSubmitBlocksResendAndLateCodeCannotReviveSuccess() async {
        let clock = RegistrationTestClock()
        let gate = PasswordResetCrossingGate()
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: passwordResetCrossingAdapter(gate),
            registrationNow: { clock.now },
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.path = [.login, .forgotPassword]
        model.forgotPasswordEmail = "user@example.com"
        model.requestPasswordResetCode()
        let initialRequestStarted = await gate.waitForCodeRequest(count: 1)
        XCTAssertTrue(initialRequestStarted)
        let initialDeadline = ContinuousClock.now.advanced(by: .seconds(1))
        while model.resetIsRequestingCode, ContinuousClock.now < initialDeadline {
            await Task.yield()
        }
        XCTAssertFalse(model.resetIsRequestingCode)
        model.resetCode = "123456"
        model.verifyPasswordResetCode()
        for _ in 0..<100 where model.resetIsCheckingCode { await Task.yield() }
        clock.advance(by: .seconds(61))
        model.resetNewPassword = "password"
        model.resetPasswordConfirmation = "password"
        model.submitPasswordReset()
        let resetStarted = await gate.waitForResetRequest()
        XCTAssertTrue(resetStarted)

        model.requestPasswordResetCode()
        let crossed = await gate.waitForCodeRequest(count: 2)
        await gate.releaseReset()
        for _ in 0..<100 where model.resetIsSubmitting { await Task.yield() }
        if crossed {
            await gate.releaseCode()
            for _ in 0..<100 where model.resetIsRequestingCode { await Task.yield() }
        }

        let codeCount = await gate.codeRequestCount
        XCTAssertFalse(crossed)
        XCTAssertEqual(codeCount, 1)
        XCTAssertFalse(model.resetDestinationIsPresented)
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertEqual(toasts.map(\.0), ["Password reset successfully."])
        XCTAssertEqual(toasts.map(\.1), [.success])
    }

    @MainActor
    func testCreateAccountRequestsRegisterCodeAndStartsAbsoluteDeadlineOnSuccess() async {
        let now = ContinuousClock.now
        let probe = RegistrationProbe(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            registrationNow: { now },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.registrationEmail = " USER@Example.COM "
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"

        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }

        let requests = await probe.codeRequests
        XCTAssertEqual(requests, [.init(email: "user@example.com", purpose: .register)])
        XCTAssertEqual(model.registrationEmail, "user@example.com")
        XCTAssertEqual(model.registrationResendDeadline, now.advanced(by: .seconds(60)))
        XCTAssertEqual(model.registrationDestination, .verification)
    }

    @MainActor
    func testCreateAccountRejectsMismatchedPasswordConfirmationBeforeNetwork() async {
        let probe = RegistrationProbe(jwt: jwt())
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "different"

        model.requestRegistrationCode()
        await Task.yield()

        let requests = await probe.codeRequests
        XCTAssertEqual(requests, [])
        XCTAssertEqual(toasts, ["Passwords do not match."])
        XCTAssertNil(model.registrationDestination)
    }

    @MainActor
    func testFailedRegistrationResendKeepsPriorDeadlineAndSurfacesBackendMessage() async {
        let clock = RegistrationTestClock()
        let probe = RegistrationProbe(jwt: jwt())
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            registrationNow: { clock.now },
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        let firstDeadline = model.registrationResendDeadline

        clock.advance(by: .seconds(61))
        await probe.setRequestError(
            NetworkError.backend(
                BackendError(
                    code: "TooManyRequests",
                    detail: .object([
                        "retry_after": .int(12),
                        "raw": .string("must-not-leak")
                    ]),
                    msg: "Please wait before requesting another code."
                ),
                statusCode: 429,
                data: Data()
            )
        )
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }

        XCTAssertEqual(model.registrationResendDeadline, firstDeadline)
        XCTAssertEqual(toasts.map(\.0), ["Please wait before requesting another code."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testActiveRegistrationDeadlineReopensVerificationWithoutSendingAgain() async {
        let probe = RegistrationProbe(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationNavigationDismissed()

        model.requestRegistrationCode()
        await Task.yield()

        let requests = await probe.codeRequests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(model.registrationDestination, .verification)
    }

    @MainActor
    func testActiveRegistrationDeadlineStillValidatesBeforeReopeningVerification() async {
        let probe = RegistrationProbe(jwt: jwt())
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationNavigationDismissed()
        model.registrationPassword = ""

        model.requestRegistrationCode()
        await Task.yield()

        let requests = await probe.codeRequests
        XCTAssertEqual(requests.count, 1)
        XCTAssertNil(model.registrationDestination)
        XCTAssertEqual(toasts.map(\.0), ["Password is required."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testRegistrationEmailChangeFencesPendingCodeRequestCompletion() async {
        let gate = RegistrationCodeRequestGate()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: codeRequestGateAdapter(gate),
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.registrationEmail = "first@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        await gate.waitUntilRequestStarts(1)

        model.registrationEmail = "second@example.com"
        await gate.release(.success(()))
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(model.registrationCode, "")
        XCTAssertNil(model.registrationResendDeadline)
        XCTAssertNil(model.registrationDestination)
        XCTAssertFalse(model.registrationIsRequestingCode)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testVerificationDismissFencesPendingResendSuccessAndPreservesPriorDeadline() async {
        let clock = RegistrationTestClock()
        let gate = RegistrationCodeRequestGate(immediateRequestCount: 1)
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: codeRequestGateAdapter(gate),
            registrationNow: { clock.now },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        let priorDeadline = model.registrationResendDeadline
        clock.advance(by: .seconds(61))

        model.requestRegistrationCode()
        await gate.waitUntilRequestStarts(2)
        model.registrationNavigationDismissed()
        await gate.release(.success(()))
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(model.registrationEmail, "user@example.com")
        XCTAssertEqual(model.registrationPassword, "password")
        XCTAssertEqual(model.registrationResendDeadline, priorDeadline)
        XCTAssertNil(model.registrationDestination)
        XCTAssertFalse(model.registrationIsRequestingCode)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testVerificationDismissFencesPendingResendFailureToast() async {
        let clock = RegistrationTestClock()
        let gate = RegistrationCodeRequestGate(immediateRequestCount: 1)
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: codeRequestGateAdapter(gate),
            registrationNow: { clock.now },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        let priorDeadline = model.registrationResendDeadline
        clock.advance(by: .seconds(61))

        model.requestRegistrationCode()
        await gate.waitUntilRequestStarts(2)
        model.registrationNavigationDismissed()
        await gate.release(.failure(NetworkError.requestFailed(URLError(.timedOut))))
        for _ in 0..<100 { await Task.yield() }

        XCTAssertEqual(model.registrationResendDeadline, priorDeadline)
        XCTAssertNil(model.registrationDestination)
        XCTAssertFalse(model.registrationIsRequestingCode)
        XCTAssertEqual(toasts, [])
    }

    @MainActor
    func testChangingRegistrationEmailClearsCodeAndDeadline() async {
        let now = ContinuousClock.now
        let model = AuthenticationFlowModel(
            network: registrationAdapter(RegistrationProbe(jwt: jwt())),
            registrationNow: { now },
            onToast: { _, _ in },
            onAuthenticated: {}
        )
        model.registrationEmail = "first@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationCode = "123456"

        model.registrationEmail = "second@example.com"

        XCTAssertEqual(model.registrationCode, "")
        XCTAssertNil(model.registrationResendDeadline)
    }

    @MainActor
    func testRegistrationCodeKeepsOnlySixASCIIDigitsWithoutSubmitting() async {
        let probe = RegistrationProbe(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { _, _ in },
            onAuthenticated: {}
        )

        model.registrationCode = "1a٢234567"
        await Task.yield()

        XCTAssertEqual(model.registrationCode, "123456")
        let payloads = await probe.authPayloads
        XCTAssertEqual(payloads, [])
    }

    @MainActor
    func testExplicitRegistrationSubmitAdmitsHashesCommitsThenHoldsSuccess() async {
        let probe = RegistrationProbe(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onRegistrationCommitted: {
                await probe.registrationCommitted()
                return true
            },
            onAuthenticated: { XCTFail("Registration must hold the success page") }
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationCode = "123456"
        let eventsBeforeSubmit = await probe.events
        XCTAssertEqual(eventsBeforeSubmit, ["requestCode"])

        model.submitRegistration()
        for _ in 0..<100 where model.registrationIsSubmitting { await Task.yield() }
        for _ in 0..<100 {
            if await probe.events.count == 5 { break }
            await Task.yield()
        }

        let events = await probe.events
        XCTAssertEqual(events, ["requestCode", "begin", "signIn", "commit", "registrationCommitted"])
        let payloads = await probe.authPayloads
        XCTAssertEqual(
            payloads,
            [.emailRegister(
                email: "user@example.com",
                passwordHash: "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8",
                code: "123456"
            )]
        )
        XCTAssertEqual(model.registrationDestination, .success)
        XCTAssertEqual(model.registrationPassword, "")
        XCTAssertEqual(model.registrationPasswordConfirmation, "")
    }

    @MainActor
    func testFailedRegistrationCommitRevokesOnceAndStaysOnVerification() async {
        let probe = RegistrationProbe(jwt: jwt(), commitResult: false)
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: registrationAdapter(probe),
            onToast: { toasts.append(($0, $1)) },
            onRegistrationCommitted: {
                XCTFail("Failed commit must not prefetch")
                return false
            },
            onAuthenticated: { XCTFail("Failed commit must not authenticate") }
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationCode = "123456"

        model.submitRegistration()
        for _ in 0..<100 where model.registrationIsSubmitting { await Task.yield() }

        let events = await probe.events
        XCTAssertEqual(events, ["requestCode", "begin", "signIn", "commit", "generation", "revoke"])
        XCTAssertEqual(model.registrationDestination, .verification)
        XCTAssertEqual(model.registrationPassword, "password")
        XCTAssertEqual(toasts.map(\.0), [AuthenticationSupport.unknownFailureMessage])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testRegistrationDuplicateSubmitIsIgnoredAndPageExitRevokesLateJWT() async {
        let gate = RegistrationSubmitGate(jwt: jwt())
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { await gate.begin() },
                signIn: { try await gate.signIn($0) },
                requestCode: { _, purpose in XCTAssertEqual(purpose, .register) },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await gate.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { await gate.revoke($0) }
            ),
            onToast: { text, _ in toasts.append(text) },
            onRegistrationCommitted: {
                XCTFail("Cancelled registration must not prefetch")
                return false
            },
            onAuthenticated: { XCTFail("Cancelled registration must not authenticate") }
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationCode = "123456"

        model.submitRegistration()
        model.submitRegistration()
        await gate.waitUntilSignInStarts()
        model.registrationNavigationDismissed()
        await gate.releaseSignIn()
        for _ in 0..<100 { await Task.yield() }

        let beginCount = await gate.beginCount
        let signInCount = await gate.signInCount
        let commitCount = await gate.commitCount
        let revokeCount = await gate.revokeCount
        XCTAssertEqual(beginCount, 1)
        XCTAssertEqual(signInCount, 1)
        XCTAssertEqual(commitCount, 0)
        XCTAssertEqual(revokeCount, 1)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.registrationIsSubmitting)
    }

    @MainActor
    func testRegistrationDurableCommitSuccessDoesNotRouteWhenPageDisappearsDuringCommit() async {
        let gate = RegistrationCommitResultGate(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 92 },
                signIn: { try await gate.signIn($0) },
                requestCode: { _, purpose in XCTAssertEqual(purpose, .register) },
                resetPassword: { _, _, _ in },
                commitAuthSession: { await gate.commit($0, generation: $1) },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in XCTFail("Committed JWT must not be revoked") }
            ),
            onToast: { _, _ in XCTFail("Committed success must not show a Toast") },
            onRegistrationCommitted: {
                XCTFail("Late committed success must not mutate registration UI")
                return false
            },
            onAuthenticated: {}
        )
        model.registrationEmail = "user@example.com"
        model.registrationPassword = "password"
        model.registrationPasswordConfirmation = "password"
        model.requestRegistrationCode()
        for _ in 0..<100 where model.registrationIsRequestingCode { await Task.yield() }
        model.registrationCode = "123456"
        model.submitRegistration()
        await gate.waitUntilCommitStarts()

        model.registrationNavigationDismissed()
        await gate.releaseCommit(result: true)
        for _ in 0..<100 { await Task.yield() }

        XCTAssertNil(model.registrationDestination)
        XCTAssertEqual(model.registrationPassword, "password")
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

    func testAuthenticationSupportPrefersBackendMessageWithLocalFallback() {
        let serverMessage = "server-controlled-message"
        let unknownBackend = NetworkError.backend(
            BackendError(code: "Unrecognized", detail: .string("detail"), msg: serverMessage),
            statusCode: 400,
            data: Data()
        )
        let limited = NetworkError.backend(
            BackendError(
                code: "TooManyRequests",
                detail: .object(["retry_after": .int(12)]),
                msg: serverMessage
            ),
            statusCode: 429,
            data: Data()
        )

        // Non-backend errors keep their local strings.
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(
                for: NetworkError.httpStatus(statusCode: 401, data: Data())
            ),
            "Incorrect email or password."
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(
                for: NetworkError.requestFailed(URLError(.notConnectedToInternet))
            ),
            "You appear to be offline. Please try again."
        )

        // Any BackendError surfaces the server-provided message verbatim.
        XCTAssertEqual(AuthenticationSupport.failureMessage(for: limited), serverMessage)
        XCTAssertEqual(AuthenticationSupport.failureMessage(for: unknownBackend), serverMessage)

        // A blank msg falls back to the local mapping.
        let limitedBlank = NetworkError.backend(
            BackendError(
                code: "TooManyRequests",
                detail: .object(["retry_after": .int(12)]),
                msg: "   "
            ),
            statusCode: 429,
            data: Data()
        )
        let unknownBlank = NetworkError.backend(
            BackendError(code: "Unrecognized", detail: nil, msg: ""),
            statusCode: 400,
            data: Data()
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(for: limitedBlank),
            "Please try again in 12 seconds."
        )
        XCTAssertEqual(
            AuthenticationSupport.failureMessage(for: unknownBlank),
            "Something went wrong. Please try again."
        )
    }

    @MainActor
    func testAppleExistingUserCommitsDurablyBeforeAuthentication() async {
        let probe = AuthenticationProbe(jwt: jwt())
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            appleAuthorizer: { "apple-identity-token" },
            onToast: { _, _ in XCTFail("Unexpected Toast") },
            onAuthenticated: { await probe.authenticate() }
        )

        model.submitApple()
        await waitForAppleToFinish(model)

        let events = await probe.events
        let payload = await probe.payload
        XCTAssertEqual(events, ["begin", "signIn", "commit", "authenticated"])
        XCTAssertEqual(payload, .apple(identityToken: "apple-identity-token"))
        XCTAssertFalse(model.appleIsSubmitting)
        XCTAssertEqual(model.path, [])
    }

    @MainActor
    func testAppleSignupRequiredBackendVariantsSurfaceBackendMessageAndRemainInitial() async {
        let expected = "secret"
        let failures: [NetworkError] = [
            .backend(
                BackendError(code: "UsernameRequired", detail: .string("Username"), msg: "secret"),
                statusCode: 400,
                data: Data()
            ),
            .backend(
                BackendError(
                    code: "MissingRequiredSignUpItem",
                    detail: .object(["items": .array([.string("Username")])]),
                    msg: "secret"
                ),
                statusCode: 400,
                data: Data()
            ),
            .backend(
                BackendError(
                    code: "MissingRequiredSignUpItem",
                    detail: .object(["items": .array([.string("FirstName"), .string("Email")])]),
                    msg: "secret"
                ),
                statusCode: 400,
                data: Data()
            ),
            .backend(
                BackendError(code: "MissingRequiredSignUpItem", detail: nil, msg: "secret"),
                statusCode: 400,
                data: Data()
            ),
            .backend(
                BackendError(
                    code: "MissingRequiredSignUpItem",
                    detail: .string(String(repeating: "unavailable", count: 100)),
                    msg: "secret"
                ),
                statusCode: 400,
                data: Data()
            )
        ]

        for failure in failures {
            var toasts: [(String, MavioToastStyle)] = []
            var authenticated = false
            let model = AuthenticationFlowModel(
                network: AuthenticationNetworkAdapter(
                    beginAuthSessionCommit: { 72 },
                    signIn: { _ in throw failure },
                    requestCode: { _, _ in },
                    resetPassword: { _, _, _ in },
                    commitAuthSession: { _, _ in XCTFail("New user must not commit"); return false },
                    isAuthSessionGenerationCurrent: { _ in true },
                    revokeUncommittedSession: { _ in XCTFail("No JWT exists to revoke") }
                ),
                appleAuthorizer: { "apple-identity-token" },
                onToast: { toasts.append(($0, $1)) },
                onAuthenticated: { authenticated = true }
            )

            model.submitApple()
            await waitForAppleToFinish(model)

            XCTAssertEqual(toasts.map(\.0), [expected])
            XCTAssertEqual(toasts.map(\.1), [.warning])
            XCTAssertFalse(authenticated)
            XCTAssertEqual(model.path, [])
        }
    }

    @MainActor
    func testAppleCancellationIsSilentAndInvalidTokenShowsMappedWarning() async {
        for cancellation in [AppleAuthorizationFailure.cancelled, CancellationError()] as [any Error] {
            var toasts: [String] = []
            let model = AuthenticationFlowModel(
                network: adapter(AuthenticationProbe(jwt: jwt())),
                appleAuthorizer: { throw cancellation },
                onToast: { text, _ in toasts.append(text) },
                onAuthenticated: { XCTFail("Cancellation must not authenticate") }
            )

            model.submitApple()
            await waitForAppleToFinish(model)

            XCTAssertEqual(toasts, [])
            XCTAssertFalse(model.appleIsSubmitting)
        }

        let invalidAuthorizations: [@MainActor @Sendable () async throws -> String] = [
            { () async throws -> String in throw AppleAuthorizationFailure.invalidIdentityToken },
            { () async throws -> String in "" }
        ]
        for invalidAuthorization in invalidAuthorizations {
            var toasts: [(String, MavioToastStyle)] = []
            let probe = AuthenticationProbe(jwt: jwt())
            let model = AuthenticationFlowModel(
                network: adapter(probe),
                appleAuthorizer: invalidAuthorization,
                onToast: { toasts.append(($0, $1)) },
                onAuthenticated: { XCTFail("Invalid token must not authenticate") }
            )

            model.submitApple()
            await waitForAppleToFinish(model)

            let events = await probe.events
            XCTAssertEqual(events, [])
            XCTAssertEqual(toasts.map(\.0), [AuthenticationSupport.unknownFailureMessage])
            XCTAssertEqual(toasts.map(\.1), [.warning])
        }
    }

    @MainActor
    func testAppleBackendFailureSurfacesBackendMessage() async {
        let secret = "apple-backend-secret"
        var toasts: [(String, MavioToastStyle)] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { 17 },
                signIn: { _ in
                    throw NetworkError.backend(
                        BackendError(code: "AppleRejected", detail: .string(secret), msg: secret),
                        statusCode: 400,
                        data: Data(secret.utf8)
                    )
                },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in XCTFail("Failure must not commit"); return false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            appleAuthorizer: { "apple-identity-token" },
            onToast: { toasts.append(($0, $1)) },
            onAuthenticated: { XCTFail("Failure must not authenticate") }
        )

        model.submitApple()
        await waitForAppleToFinish(model)

        XCTAssertEqual(toasts.map(\.0), [secret])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertEqual(
            AuthenticationSupport.appleFailureMessage(
                for: NetworkError.unauthorized(
                    BackendError(
                        code: "InvalidAppleIdentityToken",
                        detail: .string(secret),
                        msg: secret
                    ),
                    data: Data(secret.utf8)
                )
            ),
            secret
        )
    }

    @MainActor
    func testAppleDuplicateTapAndInitialPageExitCancelAuthorizationSilently() async {
        let gate = AppleAuthorizationGate()
        let admission = AppleAdmissionProbe()
        let unexpectedJWT = jwt()
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: AuthenticationNetworkAdapter(
                beginAuthSessionCommit: { await admission.begin() },
                signIn: { _ in XCTFail("Stale authorization must not sign in"); return unexpectedJWT },
                requestCode: { _, _ in },
                resetPassword: { _, _, _ in },
                commitAuthSession: { _, _ in XCTFail("Stale authorization must not commit"); return false },
                isAuthSessionGenerationCurrent: { _ in true },
                revokeUncommittedSession: { _ in }
            ),
            appleAuthorizer: { try await gate.authorize() },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { XCTFail("Abandoned page must not authenticate") }
        )

        model.submitApple()
        model.submitApple()
        let authorizationStarted = await gate.waitUntilStarted()
        XCTAssertTrue(authorizationStarted)
        let requestCount = await gate.requestCount
        XCTAssertEqual(requestCount, 1)
        XCTAssertTrue(model.appleIsSubmitting)

        model.initialChoicePageDisappeared()
        await gate.release(token: "late-identity-token")
        await Task.yield()

        let beginCount = await admission.beginCount
        XCTAssertEqual(beginCount, 0)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.appleIsSubmitting)
    }

    @MainActor
    func testApplePageExitRevokesJWTThatArrivesAfterBackendCancellation() async {
        let gate = AppleRequestGate(jwt: jwt())
        var toasts: [String] = []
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
            appleAuthorizer: { "apple-identity-token" },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { XCTFail("Abandoned page must not authenticate") }
        )

        model.submitApple()
        let signInStarted = await gate.waitUntilSignInStarts()
        XCTAssertTrue(signInStarted)
        model.initialChoicePageDisappeared()
        await gate.releaseSignIn()
        let revoked = await gate.waitUntilRevoked()
        XCTAssertTrue(revoked)

        let commitCount = await gate.commitCount
        let revokeCount = await gate.revokeCount
        XCTAssertEqual(commitCount, 0)
        XCTAssertEqual(revokeCount, 1)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.appleIsSubmitting)
    }

    @MainActor
    func testAppleFailedDurableCommitRevokesAndStaysInAuthentication() async {
        let probe = AuthenticationProbe(
            jwt: jwt(),
            commitResult: false,
            suspendRevokeCompletion: true
        )
        var toasts: [(String, MavioToastStyle)] = []
        var authenticated = false
        let settled = expectation(description: "Failed Apple authentication settles")
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            appleAuthorizer: { "apple-identity-token" },
            onToast: {
                toasts.append(($0, $1))
                settled.fulfill()
            },
            onAuthenticated: { authenticated = true }
        )

        model.submitApple()
        await probe.waitUntilRevokeStarts()

        let eventsBeforeRevokeCompletes = await probe.events
        XCTAssertEqual(
            eventsBeforeRevokeCompletes,
            ["begin", "signIn", "commit", "revoke"]
        )
        let revokeCountBeforeCompletion = await probe.revokeCount
        XCTAssertEqual(revokeCountBeforeCompletion, 1)
        XCTAssertTrue(model.appleIsSubmitting)
        XCTAssertFalse(authenticated)
        XCTAssertEqual(model.path, [])

        await probe.completeRevoke()
        await fulfillment(of: [settled], timeout: 1)

        let events = await probe.events
        let revokeCount = await probe.revokeCount
        XCTAssertEqual(events, ["begin", "signIn", "commit", "revoke", "generation"])
        XCTAssertEqual(revokeCount, 1)
        XCTAssertEqual(toasts.map(\.0), [AuthenticationSupport.unknownFailureMessage])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertFalse(model.appleIsSubmitting)
        XCTAssertFalse(authenticated)
        XCTAssertEqual(model.path, [])
    }

    @MainActor
    func testApplePageExitDuringFailedCommitDoesNotCancelRevokeOrShowStaleToast() async {
        let probe = AuthenticationProbe(
            jwt: jwt(),
            commitResult: false,
            suspendRevokeCompletion: true
        )
        var toasts: [String] = []
        let retired = expectation(description: "Abandoned Apple action retires")
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            appleAuthorizer: { "apple-identity-token" },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { XCTFail("Abandoned authentication must not authenticate") },
            onAppleActionRetired: { retired.fulfill() }
        )

        model.submitApple()
        await probe.waitUntilRevokeStarts()
        model.initialChoicePageDisappeared()

        XCTAssertFalse(model.appleIsSubmitting)
        XCTAssertEqual(toasts, [])

        await probe.completeRevoke()
        await probe.waitUntilRevokeCompletes()
        await fulfillment(of: [retired], timeout: 1)

        let revokeCount = await probe.revokeCount
        let revokeObservedCancellation = await probe.revokeObservedCancellation
        XCTAssertEqual(revokeCount, 1)
        XCTAssertFalse(revokeObservedCancellation)
        XCTAssertEqual(toasts, [])
        XCTAssertEqual(model.path, [])
    }

    @MainActor
    func testAppleGenerationBecomingStaleDuringRevokeSuppressesToast() async {
        let probe = AuthenticationProbe(
            jwt: jwt(),
            commitResult: false,
            suspendRevokeCompletion: true
        )
        var toasts: [String] = []
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            appleAuthorizer: { "apple-identity-token" },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { XCTFail("Failed durable commit must not authenticate") }
        )

        model.submitApple()
        await probe.waitUntilRevokeStarts()

        let settled = expectation(description: "Stale Apple authentication settles")
        let settlementObservation = model.$appleIsSubmitting
            .filter { !$0 }
            .prefix(1)
            .sink { _ in settled.fulfill() }
        let eventsDuringRevoke = await probe.events
        XCTAssertEqual(eventsDuringRevoke, ["begin", "signIn", "commit", "revoke"])

        await probe.setGenerationCurrent(false)
        await probe.completeRevoke()
        await fulfillment(of: [settled], timeout: 1)
        withExtendedLifetime(settlementObservation) {}

        let events = await probe.events
        let revokeCount = await probe.revokeCount
        XCTAssertEqual(events, ["begin", "signIn", "commit", "revoke", "generation"])
        XCTAssertEqual(revokeCount, 1)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.appleIsSubmitting)
        XCTAssertEqual(model.path, [])
    }

    @MainActor
    func testApplePageExitDuringGenerationCheckSuppressesStaleToast() async {
        let probe = AuthenticationProbe(
            jwt: jwt(),
            commitResult: false,
            suspendGenerationCheckCompletion: true
        )
        var toasts: [String] = []
        let retired = expectation(description: "Abandoned Apple action retires")
        let model = AuthenticationFlowModel(
            network: adapter(probe),
            appleAuthorizer: { "apple-identity-token" },
            onToast: { text, _ in toasts.append(text) },
            onAuthenticated: { XCTFail("Abandoned authentication must not authenticate") },
            onAppleActionRetired: { retired.fulfill() }
        )

        model.submitApple()
        await probe.waitUntilGenerationCheckStarts()

        let eventsDuringGenerationCheck = await probe.events
        XCTAssertEqual(
            eventsDuringGenerationCheck,
            ["begin", "signIn", "commit", "revoke", "generation"]
        )
        XCTAssertTrue(model.appleIsSubmitting)

        model.initialChoicePageDisappeared()
        await probe.completeGenerationCheck()
        await probe.waitUntilGenerationCheckCompletes()
        await fulfillment(of: [retired], timeout: 1)

        let revokeCount = await probe.revokeCount
        XCTAssertEqual(revokeCount, 1)
        XCTAssertEqual(toasts, [])
        XCTAssertFalse(model.appleIsSubmitting)
        XCTAssertEqual(model.path, [])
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
        model.registrationEmail = "registration@example.com"
        model.registrationPassword = "registration-password"
        model.registrationPasswordConfirmation = "registration-password"
        model.forgotPasswordEmail = "forgot@example.com"
        model.resetCode = "123456"
        model.resetNewPassword = "reset-password"
        model.resetPasswordConfirmation = "reset-password"
        model.path = [.login, .forgotPassword]

        model.reset()

        XCTAssertEqual(model.loginEmail, "")
        XCTAssertEqual(model.loginPassword, "")
        XCTAssertEqual(model.registrationEmail, "")
        XCTAssertEqual(model.registrationPassword, "")
        XCTAssertEqual(model.registrationPasswordConfirmation, "")
        XCTAssertEqual(model.forgotPasswordEmail, "")
        XCTAssertEqual(model.resetCode, "")
        XCTAssertEqual(model.resetNewPassword, "")
        XCTAssertEqual(model.resetPasswordConfirmation, "")
        XCTAssertNil(model.resetResendDeadline)
        XCTAssertFalse(model.resetDestinationIsPresented)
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
    func testRequestFailureShowsBackendMessageToastAndClearsPassword() async {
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

        XCTAssertEqual(toasts.map(\.0), ["raw message"])
        XCTAssertEqual(toasts.map(\.1), [.warning])
        XCTAssertEqual(model.loginPassword, "")
    }

    @MainActor
    private func waitForAppleToFinish(_ model: AuthenticationFlowModel) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while model.appleIsSubmitting, ContinuousClock.now < deadline {
            await Task.yield()
        }
        XCTAssertFalse(model.appleIsSubmitting)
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

    private func registrationAdapter(_ probe: RegistrationProbe) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { try await probe.begin() },
            signIn: { try await probe.signIn($0) },
            requestCode: { try await probe.requestCode(email: $0, purpose: $1) },
            resetPassword: { _, _, _ in },
            commitAuthSession: { await probe.commit($0, generation: $1) },
            isAuthSessionGenerationCurrent: { await probe.isGenerationCurrent($0) },
            revokeUncommittedSession: { await probe.revoke($0) }
        )
    }

    private func passwordResetAdapter(
        _ probe: PasswordResetProbe
    ) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { XCTFail("Reset must not admit an auth session"); return 0 },
            signIn: { _ in XCTFail("Reset must not sign in"); throw CancellationError() },
            requestCode: { try await probe.requestCode(email: $0, purpose: $1) },
            checkResetCode: { try await probe.checkCode(email: $0, code: $1) },
            resetPassword: { try await probe.reset(email: $0, code: $1, passwordHash: $2) },
            commitAuthSession: { _, _ in XCTFail("Reset must not commit"); return false },
            isAuthSessionGenerationCurrent: { _ in true },
            revokeUncommittedSession: { _ in XCTFail("Reset must not revoke") }
        )
    }

    private func passwordResetCrossingAdapter(
        _ gate: PasswordResetCrossingGate
    ) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { XCTFail("Reset must not admit"); return 0 },
            signIn: { _ in XCTFail("Reset must not sign in"); throw CancellationError() },
            requestCode: { try await gate.requestCode(email: $0, purpose: $1) },
            checkResetCode: { try await gate.checkResetCode(email: $0, code: $1) },
            resetPassword: { try await gate.reset(email: $0, code: $1, hash: $2) },
            commitAuthSession: { _, _ in XCTFail("Reset must not commit"); return false },
            isAuthSessionGenerationCurrent: { _ in true },
            revokeUncommittedSession: { _ in }
        )
    }

    private func codeRequestGateAdapter(
        _ gate: RegistrationCodeRequestGate
    ) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { 401 },
            signIn: { _ in throw CancellationError() },
            requestCode: { try await gate.request(email: $0, purpose: $1) },
            resetPassword: { _, _, _ in },
            commitAuthSession: { _, _ in true },
            isAuthSessionGenerationCurrent: { _ in true },
            revokeUncommittedSession: { _ in }
        )
    }

    private func jwt() -> JwtDetail {
        JwtDetail(
            token: "remote-token",
            tokenType: "Bearer",
            expiresAtUnixSeconds: 4_102_444_800
        )
    }

    private func referralAdapter(
        _ probe: ReferralRedemptionProbe
    ) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: { 0 },
            signIn: { _ in throw CancellationError() },
            requestCode: { _, _ in },
            resetPassword: { _, _, _ in },
            redeemInvite: { try await probe.redeem(code: $0) },
            commitAuthSession: { _, _ in false },
            isAuthSessionGenerationCurrent: { _ in true },
            revokeUncommittedSession: { _ in }
        )
    }

    private func referralUserView(
        inviteRedeemed: Bool,
        username: String = "player",
        balance: Int64 = 10
    ) -> UserView {
        UserView(
            id: "redeemed-user",
            username: username,
            email: "user@example.com",
            appleLinked: false,
            hasPassword: true,
            creditBalance: balance,
            inviteCode: "OWNCODE",
            inviteRedeemed: inviteRedeemed,
            createdAt: "2026-07-27T00:00:00Z",
            updatedAt: "2026-07-27T00:00:00Z"
        )
    }
}

private actor ReferralRedemptionProbe {
    private let result: Result<UserView, Error>
    private(set) var codes: [String] = []

    init(result: Result<UserView, Error>) {
        self.result = result
    }

    func redeem(code: String) throws -> UserView {
        codes.append(code)
        return try result.get()
    }
}

private actor ReferralRedemptionGate {
    private(set) var requestCount = 0
    private var continuation: CheckedContinuation<UserView, Error>?

    func redeem(code: String) async throws -> UserView {
        requestCount += 1
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // Explicit release proves the abandoned modal ignores a late transport response.
        }
    }

    func waitUntilStarted() async {
        while requestCount == 0 { await Task.yield() }
    }

    func release(with user: UserView) {
        continuation?.resume(returning: user)
        continuation = nil
    }
}

private actor ReferralPublicationGate {
    private var isBlocked = false
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<Void, Never>?

    func prepare() async {
        isBlocked = true
        blockedWaiters.forEach { $0.resume() }
        blockedWaiters.removeAll()
        await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilBlocked() async {
        while !isBlocked || continuation == nil {
            await withCheckedContinuation { blockedWaiters.append($0) }
        }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor PasswordResetProbe {
    struct CodeRequest: Equatable {
        let email: String
        let purpose: CodePurpose
    }

    struct CheckRequest: Equatable {
        let email: String
        let code: String
    }

    private(set) var codeRequests: [CodeRequest] = []
    private(set) var checkRequests: [CheckRequest] = []
    private(set) var resetRequests: [(email: String, code: String, passwordHash: String)] = []
    private var requestError: (any Error)?
    private var checkError: (any Error)?
    private var resetError: (any Error)?

    func setRequestError(_ error: any Error) {
        requestError = error
    }

    func setResetError(_ error: any Error) {
        resetError = error
    }

    func setCheckError(_ error: any Error) {
        checkError = error
    }

    func requestCode(email: String, purpose: CodePurpose) throws {
        codeRequests.append(.init(email: email, purpose: purpose))
        if let requestError { throw requestError }
    }

    func checkCode(email: String, code: String) throws {
        checkRequests.append(.init(email: email, code: code))
        if let checkError { throw checkError }
    }

    func reset(email: String, code: String, passwordHash: String) throws {
        resetRequests.append((email, code, passwordHash))
        if let resetError { throw resetError }
    }
}

private actor PasswordResetGate {
    private(set) var requestCount = 0
    private var continuation: CheckedContinuation<Void, Error>?

    func reset(email: String, code: String, hash: String) async throws {
        requestCount += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // Explicit release proves a late transport completion cannot mutate the abandoned flow.
        }
    }

    func waitUntilResetStarts() async {
        while requestCount == 0 { await Task.yield() }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor PasswordResetCheckGate {
    private(set) var requestCount = 0
    private var continuation: CheckedContinuation<Void, Error>?

    func check(email: String, code: String) async throws {
        requestCount += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // The test releases explicitly to prove stale completion fencing.
        }
    }

    func waitUntilCheckStarts() async {
        while requestCount == 0 { await Task.yield() }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor PasswordResetCodeGate {
    private(set) var requestCount = 0
    private var continuation: CheckedContinuation<Void, Error>?

    func request(email: String, purpose: CodePurpose) async throws {
        XCTAssertEqual(purpose, .resetPassword)
        requestCount += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // Explicit release proves a late response remains stale after an email change.
        }
    }

    func waitUntilRequestStarts(_ count: Int) async {
        while requestCount < count { await Task.yield() }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor PasswordResetCrossingGate {
    private(set) var codeRequestCount = 0
    private(set) var resetCheckRequestCount = 0
    private(set) var resetRequestCount = 0
    private var codeContinuation: CheckedContinuation<Void, Error>?
    private var resetContinuation: CheckedContinuation<Void, Error>?

    func requestCode(email: String, purpose: CodePurpose) async throws {
        XCTAssertEqual(purpose, .resetPassword)
        codeRequestCount += 1
        guard codeRequestCount > 1 else { return }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { codeContinuation = $0 }
        } onCancel: {
            // Tests release explicitly to exercise late completion fencing.
        }
    }

    func reset(email: String, code: String, hash: String) async throws {
        resetRequestCount += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { resetContinuation = $0 }
        } onCancel: {
            // Tests release explicitly to exercise late completion fencing.
        }
    }

    func checkResetCode(email: String, code: String) {
        resetCheckRequestCount += 1
    }

    func waitForCodeRequest(count: Int) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while ContinuousClock.now < deadline {
            if codeRequestCount >= count { return true }
            await Task.yield()
        }
        return false
    }

    func waitForResetRequest() async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while ContinuousClock.now < deadline {
            if resetRequestCount > 0 { return true }
            await Task.yield()
        }
        return false
    }

    func releaseCode() {
        codeContinuation?.resume()
        codeContinuation = nil
    }

    func releaseReset() {
        resetContinuation?.resume()
        resetContinuation = nil
    }
}

private actor RegistrationProbe {
    struct CodeRequest: Equatable {
        let email: String
        let purpose: CodePurpose
    }

    let jwt: JwtDetail
    let commitResult: Bool
    private(set) var codeRequests: [CodeRequest] = []
    private(set) var authPayloads: [AuthPayload] = []
    private var requestError: (any Error)?

    private(set) var events: [String] = []

    init(jwt: JwtDetail, commitResult: Bool = true) {
        self.jwt = jwt
        self.commitResult = commitResult
    }

    func setRequestError(_ error: any Error) {
        requestError = error
    }

    func requestCode(email: String, purpose: CodePurpose) throws {
        events.append("requestCode")
        codeRequests.append(.init(email: email, purpose: purpose))
        if let requestError { throw requestError }
    }

    func begin() -> UInt64 {
        events.append("begin")
        return 201
    }
    func signIn(_ payload: AuthPayload) -> JwtDetail {
        events.append("signIn")
        authPayloads.append(payload)
        return jwt
    }
    func commit(_ jwt: JwtDetail, generation: UInt64) -> Bool {
        events.append("commit")
        return commitResult
    }
    func isGenerationCurrent(_ generation: UInt64) -> Bool {
        events.append("generation")
        return true
    }
    func revoke(_ jwt: JwtDetail) {
        events.append("revoke")
    }
    func registrationCommitted() {
        events.append("registrationCommitted")
    }
}

@MainActor
private final class RegistrationTestClock {
    private(set) var now = ContinuousClock.now

    func advance(by duration: Duration) {
        now = now.advanced(by: duration)
    }
}

private actor AuthenticationProbe {
    let jwt: JwtDetail
    let beginGeneration: UInt64
    let commitResult: Bool
    private var generationCurrent: Bool
    let suspendRevokeCompletion: Bool
    let suspendGenerationCheckCompletion: Bool
    private(set) var events: [String] = []
    private(set) var payload: AuthPayload?
    private(set) var committedGeneration: UInt64?
    private(set) var revokeCount = 0
    private(set) var revokeObservedCancellation = false
    private var revokeCompletionCount = 0
    private var revokeCompletion: CheckedContinuation<Void, Never>?
    private var revokeStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var revokeCompletionWaiters: [CheckedContinuation<Void, Never>] = []
    private var generationCheckCompletion: CheckedContinuation<Void, Never>?
    private var generationCheckStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var generationCheckCompletionCount = 0
    private var generationCheckCompletionWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        jwt: JwtDetail,
        beginGeneration: UInt64 = 41,
        commitResult: Bool = true,
        generationCurrent: Bool = true,
        suspendRevokeCompletion: Bool = false,
        suspendGenerationCheckCompletion: Bool = false
    ) {
        self.jwt = jwt
        self.beginGeneration = beginGeneration
        self.commitResult = commitResult
        self.generationCurrent = generationCurrent
        self.suspendRevokeCompletion = suspendRevokeCompletion
        self.suspendGenerationCheckCompletion = suspendGenerationCheckCompletion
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

    func isGenerationCurrent(_ generation: UInt64) async -> Bool {
        events.append("generation")
        let startWaiters = generationCheckStartWaiters
        generationCheckStartWaiters.removeAll()
        startWaiters.forEach { $0.resume() }
        if suspendGenerationCheckCompletion {
            await withCheckedContinuation { generationCheckCompletion = $0 }
        }
        generationCheckCompletionCount += 1
        let completionWaiters = generationCheckCompletionWaiters
        generationCheckCompletionWaiters.removeAll()
        completionWaiters.forEach { $0.resume() }
        return generationCurrent
    }

    func setGenerationCurrent(_ isCurrent: Bool) {
        generationCurrent = isCurrent
    }

    func waitUntilGenerationCheckStarts() async {
        guard !events.contains("generation") else { return }
        await withCheckedContinuation { generationCheckStartWaiters.append($0) }
    }

    func completeGenerationCheck() {
        generationCheckCompletion?.resume()
        generationCheckCompletion = nil
    }

    func waitUntilGenerationCheckCompletes() async {
        guard generationCheckCompletionCount == 0 else { return }
        await withCheckedContinuation { generationCheckCompletionWaiters.append($0) }
    }

    func revoke(_ jwt: JwtDetail) async {
        XCTAssertEqual(jwt, self.jwt)
        events.append("revoke")
        revokeCount += 1
        let waiters = revokeStartWaiters
        revokeStartWaiters.removeAll()
        waiters.forEach { $0.resume() }
        if suspendRevokeCompletion {
            await withCheckedContinuation { revokeCompletion = $0 }
        }
        revokeObservedCancellation = Task.isCancelled
        revokeCompletionCount += 1
        let completionWaiters = revokeCompletionWaiters
        revokeCompletionWaiters.removeAll()
        completionWaiters.forEach { $0.resume() }
    }

    func waitUntilRevokeStarts() async {
        guard revokeCount == 0 else { return }
        await withCheckedContinuation { revokeStartWaiters.append($0) }
    }

    func completeRevoke() {
        revokeCompletion?.resume()
        revokeCompletion = nil
    }

    func waitUntilRevokeCompletes() async {
        guard revokeCompletionCount == 0 else { return }
        await withCheckedContinuation { revokeCompletionWaiters.append($0) }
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

private actor RegistrationCommitResultGate {
    let jwt: JwtDetail
    private var commitContinuation: CheckedContinuation<Bool, Never>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func signIn(_ payload: AuthPayload) throws -> JwtDetail {
        guard case .emailRegister = payload else {
            XCTFail("Expected email registration payload")
            throw CancellationError()
        }
        return jwt
    }

    func commit(_ jwt: JwtDetail, generation: UInt64) async -> Bool {
        XCTAssertEqual(jwt, self.jwt)
        XCTAssertEqual(generation, 92)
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

private actor AppleAuthorizationGate {
    private(set) var requestCount = 0
    private var continuation: CheckedContinuation<String, Error>?

    func authorize() async throws -> String {
        requestCount += 1
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // The test releases explicitly to prove late authorization stays stale.
        }
    }

    func waitUntilStarted() async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while requestCount == 0, ContinuousClock.now < deadline {
            await Task.yield()
        }
        return requestCount > 0
    }

    func release(token: String) {
        continuation?.resume(returning: token)
        continuation = nil
    }
}

private actor AppleAdmissionProbe {
    private(set) var beginCount = 0

    func begin() -> UInt64 {
        beginCount += 1
        return 1
    }
}

private actor AppleRequestGate {
    let jwt: JwtDetail
    private(set) var signInCount = 0
    private(set) var commitCount = 0
    private(set) var revokeCount = 0
    private var signInContinuation: CheckedContinuation<Void, Never>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func begin() -> UInt64 { 74 }

    func signIn(_ payload: AuthPayload) async throws -> JwtDetail {
        guard case .apple(identityToken: "apple-identity-token") = payload else {
            XCTFail("Expected immediate Apple payload")
            throw CancellationError()
        }
        signInCount += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { signInContinuation = $0 }
        } onCancel: {
            // The test releases transport completion to verify stale JWT revocation.
        }
        return jwt
    }

    func waitUntilSignInStarts() async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while signInCount == 0, ContinuousClock.now < deadline {
            await Task.yield()
        }
        return signInCount > 0
    }

    func releaseSignIn() {
        signInContinuation?.resume()
        signInContinuation = nil
    }

    func commit(_ jwt: JwtDetail, generation: UInt64) -> Bool {
        commitCount += 1
        return true
    }

    func revoke(_ jwt: JwtDetail) {
        XCTAssertEqual(jwt, self.jwt)
        revokeCount += 1
    }

    func waitUntilRevoked() async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while revokeCount == 0, ContinuousClock.now < deadline {
            await Task.yield()
        }
        return revokeCount > 0
    }
}

private actor RegistrationSubmitGate {
    let jwt: JwtDetail
    private(set) var beginCount = 0
    private(set) var signInCount = 0
    private(set) var commitCount = 0
    private(set) var revokeCount = 0
    private var signInContinuation: CheckedContinuation<Void, Never>?

    init(jwt: JwtDetail) {
        self.jwt = jwt
    }

    func begin() -> UInt64 {
        beginCount += 1
        return 303
    }

    func signIn(_ payload: AuthPayload) async throws -> JwtDetail {
        guard case .emailRegister = payload else {
            XCTFail("Expected email registration payload")
            throw CancellationError()
        }
        signInCount += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { signInContinuation = $0 }
        } onCancel: {
            // The test releases transport completion to verify stale JWT revocation.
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
        commitCount += 1
        return true
    }

    func revoke(_ jwt: JwtDetail) {
        revokeCount += 1
    }
}

private actor RegistrationCodeRequestGate {
    private let immediateRequestCount: Int
    private var requestCount = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<Void, Error>?

    init(immediateRequestCount: Int = 0) {
        self.immediateRequestCount = immediateRequestCount
    }

    func request(email: String, purpose: CodePurpose) async throws {
        XCTAssertEqual(purpose, .register)
        requestCount += 1
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        guard requestCount > immediateRequestCount else { return }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation = $0 }
        } onCancel: {
            // The test releases transport completion to verify stale fencing.
        }
    }

    func waitUntilRequestStarts(_ count: Int) async {
        while requestCount < count {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    func release(_ result: Result<Void, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}
