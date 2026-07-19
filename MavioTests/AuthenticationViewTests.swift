import XCTest
@testable import Mavio

final class AuthenticationViewTests: XCTestCase {
    func testVerificationCodeViewKeepsSixBoxAutofillAndExplicitSubmitContract() throws {
        XCTAssertEqual(VerificationCodeView.Metrics.codeBoxCount, 6)

        let source = try appSource(named: "VerificationCodeView.swift")
        XCTAssertTrue(source.contains("TextField("))
        XCTAssertTrue(source.contains(".keyboardType(.numberPad)"))
        XCTAssertTrue(source.contains(".textContentType(.oneTimeCode)"))
        XCTAssertTrue(source.contains(".focused($isCodeFocused)"))
        let fieldStart = try XCTUnwrap(source.range(of: "TextField("))
        let boxesStart = try XCTUnwrap(source.range(
            of: "HStack(spacing: VerificationCodeView.Metrics.codeSpacing)",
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
        XCTAssertTrue(source.contains("action: flowModel.submitRegistration"))
    }

    func testSignUpRemovesAppleControlAndWiresRealRegistrationAction() throws {
        let source = try appSource(named: "SignUpView.swift")

        XCTAssertFalse(source.contains("private var appleButton"))
        XCTAssertFalse(source.contains("Image(MavioUI.Assets.logoApple)"))
        XCTAssertTrue(source.contains("action: flowModel.requestRegistrationCode"))
        XCTAssertTrue(source.contains(".disabled(flowModel.registrationIsRequestingCode)"))
    }

    func testForgotAndResetViewsUseSingleFlowModelAndReusableVerificationInput() throws {
        let forgot = try appSource(named: "ForgotPasswordView.swift")
        XCTAssertTrue(forgot.contains("@ObservedObject var flowModel: AuthenticationFlowModel"))
        XCTAssertTrue(forgot.contains("text: $flowModel.forgotPasswordEmail"))
        XCTAssertTrue(forgot.contains("action: flowModel.requestPasswordResetCode"))
        XCTAssertTrue(forgot.contains("ResetPasswordView(flowModel: flowModel)"))
        XCTAssertTrue(forgot.contains(
            ".disabled(flowModel.resetIsRequestingCode || flowModel.resetIsSubmitting)"
        ))

        let verification = try appSource(named: "VerificationCodeView.swift")
        XCTAssertTrue(verification.contains("struct VerificationCodeInput: View"))
        XCTAssertTrue(verification.contains("VerificationCodeInput(code: $flowModel.registrationCode)"))

        let reset = try appSource(named: "ResetPasswordView.swift")
        XCTAssertTrue(reset.contains("VerificationCodeInput(code: $flowModel.resetCode)"))
        XCTAssertTrue(reset.contains("$flowModel.resetNewPassword"))
        XCTAssertTrue(reset.contains("$flowModel.resetPasswordConfirmation"))
        XCTAssertTrue(reset.contains("action: flowModel.submitPasswordReset"))
        XCTAssertTrue(reset.contains(
            ".disabled(flowModel.resetIsSubmitting || flowModel.resetIsRequestingCode)"
        ))
        XCTAssertTrue(reset.contains(
            ".disabled(seconds > 0 || flowModel.resetIsRequestingCode || flowModel.resetIsSubmitting)"
        ))
        XCTAssertFalse(reset.contains("AuthenticationFlowModel("))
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
