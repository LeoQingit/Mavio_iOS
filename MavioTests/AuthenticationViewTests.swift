import XCTest
import UIKit
@testable import Mavio

final class AuthenticationViewTests: XCTestCase {
    @MainActor
    func testAppleAdapterRejectsMissingOrDetachedPresentationAnchor() async {
        let adapter = AppleAuthorizationAdapter()

        for anchor in [nil, UIWindow(frame: .zero)] {
            adapter.bindPresentationAnchor(anchor)
            do {
                _ = try await adapter.authorize()
                XCTFail("Authorization must not start without an attached foreground anchor")
            } catch let error as AppleAuthorizationFailure {
                XCTAssertEqual(error, .missingPresentationAnchor)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }

    @MainActor
    func testAppleAdapterHonorsCancellationBeforeAnchorValidation() async {
        let adapter = AppleAuthorizationAdapter()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await adapter.authorize()
        }

        do {
            _ = try await task.value
            XCTFail("A pre-cancelled authorization must not validate an anchor or present UI")
        } catch is CancellationError {
            // Expected.
        } catch {
            XCTFail("Expected CancellationError, got: \(error)")
        }
    }

    func testInitialChoiceOwnsOrderedCustomAppleControlAndAuthFormsDoNot() throws {
        let initial = try appSource(named: "LoginRegistrationView.swift")
        let signUp = try XCTUnwrap(initial.range(of: "title: \"Sign up\""))
        let login = try XCTUnwrap(initial.range(of: "title: \"Log in\""))
        let separator = try XCTUnwrap(initial.range(of: "Text(Copy.or)"))
        let apple = try XCTUnwrap(initial.range(of: "Text(Copy.continueWithApple)"))

        XCTAssertLessThan(signUp.lowerBound, login.lowerBound)
        XCTAssertLessThan(login.lowerBound, separator.lowerBound)
        XCTAssertLessThan(separator.lowerBound, apple.lowerBound)
        XCTAssertTrue(initial.contains("Image(MavioUI.Assets.logoApple)"))
        XCTAssertTrue(initial.contains("Button(action: onApple)"))
        XCTAssertFalse(initial.contains("ASAuthorizationAppleIDButton"))
        XCTAssertTrue(initial.contains(".frame(minHeight: Metrics.orHeight)"))
        XCTAssertFalse(initial.contains(".frame(height: Metrics.orHeight)"))

        for name in ["LoginView.swift", "SignUpView.swift"] {
            let source = try appSource(named: name)
            XCTAssertFalse(source.contains("logoApple"), "\(name) must not own Apple UI")
            XCTAssertFalse(source.contains("Continue with Apple"), "\(name) must not own Apple UI")
        }
    }

    func testAppleAdapterOwnsNativeAuthorizationLifecycleWithoutRetainingCredential() throws {
        let source = try appSource(named: "AppleAuthorizationAdapter.swift")

        XCTAssertTrue(source.contains("ASAuthorizationControllerDelegate"))
        XCTAssertTrue(source.contains("ASAuthorizationControllerPresentationContextProviding"))
        XCTAssertTrue(source.contains("withCheckedThrowingContinuation"))
        XCTAssertFalse(source.contains("requestedScopes"))
        XCTAssertFalse(source.contains(".fullName"))
        XCTAssertFalse(source.contains(".email"))
        XCTAssertTrue(source.contains("credential.identityToken"))
        XCTAssertTrue(source.contains("String(data: identityToken, encoding: .utf8)"))
        XCTAssertTrue(source.contains("ASAuthorizationError.Code.canceled"))
        XCTAssertFalse(source.contains("ASAuthorizationAppleIDButton"))
        XCTAssertFalse(source.contains("private var credential"))
        XCTAssertFalse(source.contains("private var identityToken"))
        XCTAssertTrue(source.contains("weak var sourceAnchor"))
        XCTAssertTrue(source.contains("private var presentationContext"))
        XCTAssertTrue(source.contains("try Task.checkCancellation()"))
        XCTAssertTrue(source.contains("guard !Task.isCancelled else"))
        XCTAssertTrue(source.contains("controller?.cancel()"))
        XCTAssertTrue(source.contains("controller = nil"))
        XCTAssertTrue(source.contains("presentationContext = nil"))
        XCTAssertTrue(source.contains("guard let continuation else { return }"))
        let cancel = try XCTUnwrap(source.range(of: "controller?.cancel()"))
        let release = try XCTUnwrap(source.range(
            of: "controller = nil",
            range: cancel.upperBound..<source.endIndex
        ))
        XCTAssertLessThan(cancel.lowerBound, release.lowerBound)
        XCTAssertFalse(source.contains("UIApplication.shared"))
        XCTAssertFalse(source.contains("ASPresentationAnchor()"))

        let content = try appSource(named: "ContentView.swift")
        XCTAssertTrue(content.contains(
            "@StateObject private var appleAuthorizationAdapter: AppleAuthorizationAdapter"
        ))
        XCTAssertTrue(source.contains("AppleAuthorizationAdapter: NSObject, ObservableObject"))
        XCTAssertTrue(content.contains("ApplePresentationAnchorReader"))
        XCTAssertTrue(content.contains("appleAuthorizationAdapter.bindPresentationAnchor(anchor)"))
        XCTAssertTrue(content.contains("try await appleAuthorizationAdapter.authorize()"))
    }

    func testAppleAdapterRejectsCallbacksFromSupersededControllers() throws {
        let source = try appSource(named: "AppleAuthorizationAdapter.swift")
        let callbacks = source.components(separatedBy: "func authorizationController(").dropFirst()

        XCTAssertEqual(callbacks.count, 2)
        for callback in callbacks {
            let currentControllerGuard = try XCTUnwrap(
                callback.range(of: "guard controller === self.controller else { return }")
            )
            let callbackWork = try XCTUnwrap(
                [
                    callback.range(of: "authorization.credential"),
                    callback.range(of: "error as? ASAuthorizationError")
                ]
                .compactMap { $0 }
                .min { $0.lowerBound < $1.lowerBound }
            )
            XCTAssertLessThan(currentControllerGuard.lowerBound, callbackWork.lowerBound)
        }
    }

    func testAppleTokenIsOnlyAFlowLocalUsedToBuildImmediatePayload() throws {
        let source = try appSource(named: "AuthenticationFlowModel.swift")

        XCTAssertTrue(source.contains("var identityToken = try await authorizer()"))
        XCTAssertTrue(source.contains("defer { identityToken.removeAll(keepingCapacity: false) }"))
        XCTAssertTrue(source.contains(
            "let payload = AuthPayload.apple(identityToken: identityToken)"
        ))
        let payload = try XCTUnwrap(source.range(of: "let payload = AuthPayload.apple"))
        let clear = try XCTUnwrap(source.range(
            of: "identityToken.removeAll(keepingCapacity: false)",
            range: payload.upperBound..<source.endIndex
        ))
        let begin = try XCTUnwrap(source.range(of: "network.beginAuthSessionCommit()"))
        XCTAssertLessThan(clear.lowerBound, begin.lowerBound)
        XCTAssertFalse(source.contains("@Published var identityToken"))
        XCTAssertFalse(source.contains("private var identityToken"))
    }

    func testVerificationCodeViewKeepsSixBoxAutofillAndExplicitSubmitContract() throws {
        XCTAssertEqual(VerificationCodeView.Metrics.codeBoxCount, 6)

        let source = try appSource(named: "VerificationCodeView.swift")
        XCTAssertTrue(source.contains("TextField("))
        XCTAssertTrue(source.contains(".keyboardType(.numberPad)"))
        XCTAssertTrue(source.contains(".textContentType(.oneTimeCode)"))
        XCTAssertTrue(source.contains(".focused($isCodeFocused)"))
        let fieldStart = try XCTUnwrap(source.range(of: "TextField("))
        let boxesStart = try XCTUnwrap(source.range(
            of: "HStack(spacing: 0)",
            range: fieldStart.upperBound..<source.endIndex
        ))
        let fieldSource = String(source[fieldStart.lowerBound..<boxesStart.lowerBound])
        XCTAssertFalse(fieldSource.contains(".accessibilityHidden(true)"))
        XCTAssertTrue(fieldSource.contains(".frame(maxWidth: .infinity)"))
        XCTAssertTrue(fieldSource.contains(
            ".frame(height: VerificationCodeView.Metrics.codeBoxHeight)"
        ))
        XCTAssertTrue(fieldSource.contains(".contentShape(Rectangle())"))
        XCTAssertTrue(fieldSource.contains(".accessibilityLabel(\"Verification code\")"))
        XCTAssertTrue(fieldSource.contains(".accessibilityValue(code)"))
        XCTAssertTrue(fieldSource.contains(".accessibilityHint(\"Six digits\")"))

        let boxesEnd = try XCTUnwrap(
            source.range(of: "private var codeBoxBackground", range: boxesStart.lowerBound..<source.endIndex)
        )
        let boxesSource = String(source[boxesStart.lowerBound..<boxesEnd.lowerBound])
        XCTAssertTrue(boxesSource.contains(".accessibilityHidden(true)"))
        XCTAssertTrue(source.contains("MavioPrimaryButton("))
        XCTAssertTrue(source.contains("flowModel.submitRegistration()"))
        XCTAssertTrue(source.contains("flowModel.verifyPasswordResetCode()"))
    }

    func testSignUpRemovesAppleControlAndWiresRealRegistrationAction() throws {
        let source = try appSource(named: "SignUpView.swift")

        XCTAssertFalse(source.contains("private var appleButton"))
        XCTAssertFalse(source.contains("Image(MavioUI.Assets.logoApple)"))
        XCTAssertFalse(source.contains("$flowModel.registrationUsername"))
        XCTAssertFalse(source.contains("mavio.auth.signup.username"))
        XCTAssertTrue(source.contains("action: flowModel.requestRegistrationCode"))
        XCTAssertTrue(source.contains(".disabled(flowModel.registrationIsRequestingCode)"))

        let email = try XCTUnwrap(source.range(of: "text: $flowModel.registrationEmail"))
        let password = try XCTUnwrap(source.range(
            of: "SignUpPasswordField(",
            range: email.upperBound..<source.endIndex
        ))
        let emailField = source[email.lowerBound..<password.lowerBound]
        XCTAssertFalse(emailField.contains(".padding(.top, Metrics.fieldSpacing)"))
    }

    func testForgotPasswordUsesVerificationStepBeforePasswordOnlyResetStep() throws {
        let forgot = try appSource(named: "ForgotPasswordView.swift")
        XCTAssertTrue(forgot.contains("@ObservedObject var flowModel: AuthenticationFlowModel"))
        XCTAssertTrue(forgot.contains("text: $flowModel.forgotPasswordEmail"))
        XCTAssertTrue(forgot.contains("action: flowModel.requestPasswordResetCode"))
        XCTAssertTrue(forgot.contains("context: .passwordReset"))
        XCTAssertTrue(forgot.contains("flowModel.resetIsRequestingCode"))
        XCTAssertTrue(forgot.contains("flowModel.resetIsCheckingCode"))

        let verification = try appSource(named: "VerificationCodeView.swift")
        XCTAssertTrue(verification.contains("struct VerificationCodeInput: View"))
        XCTAssertTrue(verification.contains("code: $flowModel.registrationCode"))
        XCTAssertTrue(verification.contains("code: $flowModel.resetCode"))
        XCTAssertTrue(verification.contains(
            "accessibilityIdentifier: \"mavio.auth.verification.code\""
        ))
        XCTAssertTrue(verification.contains("flowModel.verifyPasswordResetCode()"))
        XCTAssertTrue(verification.contains("flowModel.resetIsCheckingCode"))
        XCTAssertTrue(verification.contains("ResetPasswordView(flowModel: flowModel)"))
        XCTAssertTrue(verification.contains("title: submitTitle"))
        XCTAssertTrue(verification.contains(
            "resetCheckIsLoading ? \"\" : Copy.submit"
        ))
        XCTAssertTrue(verification.contains(".accessibilityLabel(Copy.submit)"))
        XCTAssertTrue(verification.contains(
            ".accessibilityValue(resetCheckIsLoading ? \"Loading\" : \"\")"
        ))
        XCTAssertFalse(verification.contains("title: Copy.submit"))

        let reset = try appSource(named: "ResetPasswordView.swift")
        XCTAssertFalse(reset.contains("VerificationCodeInput("))
        XCTAssertFalse(reset.contains("resendControl"))
        XCTAssertTrue(reset.contains("Enter and confirm your new password below."))
        XCTAssertTrue(reset.contains("$flowModel.resetNewPassword"))
        XCTAssertTrue(reset.contains("$flowModel.resetPasswordConfirmation"))
        XCTAssertTrue(reset.contains(
            ".padding(.top, VerificationCodeView.Metrics.codeTopPadding)"
        ))
        XCTAssertTrue(reset.contains("action: flowModel.submitPasswordReset"))
        XCTAssertTrue(reset.contains(".disabled(flowModel.resetIsSubmitting)"))
        XCTAssertFalse(reset.contains("AuthenticationFlowModel("))
    }

    func testSignUpSuccessReferralPresentationTracksModalSubmissionAndRedemption() {
        XCTAssertEqual(
            SignUpSuccessView.referralPresentation(
                isModalPresented: false,
                isSubmitting: false,
                wasRedeemed: false
            ),
            .init(showsEntryPoint: true, showsModal: false, verifyIsLoading: false)
        )
        XCTAssertEqual(
            SignUpSuccessView.referralPresentation(
                isModalPresented: true,
                isSubmitting: true,
                wasRedeemed: false
            ),
            .init(showsEntryPoint: true, showsModal: true, verifyIsLoading: true)
        )
        XCTAssertEqual(
            SignUpSuccessView.referralPresentation(
                isModalPresented: false,
                isSubmitting: false,
                wasRedeemed: true
            ),
            .init(showsEntryPoint: false, showsModal: false, verifyIsLoading: false)
        )
    }

    private func appSource(named name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("Mavio/App/\(name)"),
            encoding: .utf8
        )
    }
}
