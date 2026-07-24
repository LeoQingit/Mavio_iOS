import XCTest
import MavioNetwork
@testable import MavioBackendSmoke

final class DisposableAccountTests: XCTestCase {
    func testSmokeConfigurationExtendedModeRequiresExplicitOptIn() throws {
        let core = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "111111"
        ])
        let extended = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "111111",
            "MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS": "1"
        ])

        XCTAssertFalse(core.runExtended)
        XCTAssertTrue(extended.runExtended)
    }

    func testDisposableAccountUsernamesUseShortUuidSuffixToAvoidSameSecondCollisions() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )
        let sameSecondAccount = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "abcdef12-0000-4000-8000-000000000000")!
        )

        XCTAssertEqual(account.email, "mavio-e2e-1782778573636ff1dc@example.com")
        XCTAssertEqual(account.username, "mav1782778573636")
        XCTAssertEqual(account.updatedUsername, "mvu1782778573636")
        XCTAssertNotEqual(account.username, sameSecondAccount.username)
        XCTAssertNotEqual(account.updatedUsername, sameSecondAccount.updatedUsername)
        XCTAssertLessThanOrEqual(account.username.count, 16)
        XCTAssertLessThanOrEqual(account.updatedUsername.count, 16)
    }

    func testSmokeFailureDescriptionIncludesCleanupDiagnostics() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )

        let failure = SmokeFailure(
            lastStep: "change password",
            account: account,
            underlying: SmokeError.currentSessionMissing,
            cleanupDiagnostics: ["current token cleanup failed", "fallback cleanup failed"]
        )

        XCTAssertTrue(failure.description.contains("cleanupDiagnostics=\"current token cleanup failed | fallback cleanup failed\""))
    }

    func testFailureCleanupAttemptsCurrentTokenBeforeProfileVerificationFlag() async {
        var currentTokenCleanupTokens: [String] = []
        var fallbackPasswordHashes: [String] = []
        var diagnostics: [(SmokeCleanupAttempt, String)] = []
        let cleaner = SmokeFailureCleaner(
            cleanupToken: "cleanup-token",
            verifiedDisposableAccount: false,
            updatedPasswordHash: "updated-password-hash",
            originalPasswordHash: "original-password-hash",
            cleanupWithCurrentToken: { token in
                currentTokenCleanupTokens.append(token)
            },
            cleanupWithPasswordHash: { passwordHash in
                fallbackPasswordHashes.append(passwordHash)
            },
            recordDiagnostic: { attempt, diagnostic in
                diagnostics.append((attempt, diagnostic))
            }
        )

        await cleaner.cleanupAfterFailure()

        XCTAssertEqual(currentTokenCleanupTokens, ["cleanup-token"])
        XCTAssertEqual(fallbackPasswordHashes, [])
        XCTAssertEqual(diagnostics.map(\.0), [])
    }

    func testFailureCleanupFallsBackThroughPasswordHashesWhenCurrentTokenCleanupFails() async {
        var currentTokenCleanupTokens: [String] = []
        var fallbackPasswordHashes: [String] = []
        var diagnostics: [(SmokeCleanupAttempt, String)] = []
        let cleaner = SmokeFailureCleaner(
            cleanupToken: "cleanup-token",
            verifiedDisposableAccount: true,
            updatedPasswordHash: "updated-password-hash",
            originalPasswordHash: "original-password-hash",
            cleanupWithCurrentToken: { token in
                currentTokenCleanupTokens.append(token)
                throw SmokeError.currentSessionMissing
            },
            cleanupWithPasswordHash: { passwordHash in
                fallbackPasswordHashes.append(passwordHash)
                if passwordHash == "updated-password-hash" {
                    throw SmokeError.currentSessionMissing
                }
            },
            recordDiagnostic: { attempt, diagnostic in
                diagnostics.append((attempt, diagnostic))
            }
        )

        await cleaner.cleanupAfterFailure()

        XCTAssertEqual(currentTokenCleanupTokens, ["cleanup-token"])
        XCTAssertEqual(fallbackPasswordHashes, ["updated-password-hash", "original-password-hash"])
        XCTAssertEqual(diagnostics.map(\.0), [.currentToken, .fallbackPassword])
        XCTAssertTrue(diagnostics.allSatisfy { !$0.1.isEmpty })
    }

    func testSmokeFailureDescriptionDoesNotExposeDisposableEmail() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )
        let failure = SmokeFailure(
            lastStep: "register disposable account",
            account: account,
            underlying: SmokeError.currentSessionMissing,
            cleanupDiagnostics: []
        )

        XCTAssertTrue(failure.description.contains("account=\(account.username)"))
        XCTAssertFalse(failure.description.contains(account.email))
        XCTAssertFalse(failure.description.contains("email="))
    }

    func testSmokeFailureDescriptionDoesNotExposeRawBackendCode() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )
        let rawCode = "caller-controlled\ncode-" + String(repeating: "x", count: 128)
        let backend = BackendError(code: rawCode, detail: nil, msg: "caller controlled")
        let failure = SmokeFailure(
            lastStep: "register disposable account",
            account: account,
            underlying: NetworkError.backend(backend, statusCode: 429, data: Data()),
            cleanupDiagnostics: []
        )

        XCTAssertTrue(failure.description.contains("backendCodePresent=true"))
        XCTAssertFalse(failure.description.contains(rawCode))
    }

    func testSmokeFailureDescriptionReportsBackendCodePresenceFromNonEmptyCode() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )
        let backend = BackendError(code: "", detail: nil, msg: "caller controlled")
        let failure = SmokeFailure(
            lastStep: "register disposable account",
            account: account,
            underlying: NetworkError.backend(backend, statusCode: 429, data: Data()),
            cleanupDiagnostics: []
        )

        XCTAssertTrue(failure.description.contains("backendCodePresent=false"))
        XCTAssertFalse(failure.description.contains("backendCodePresent=true"))
    }

    func testSmokeFailureDescriptionDoesNotExposeNestedEmailMismatchValues() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )
        let actualEmail = "actual-\(account.email)"
        let failure = SmokeFailure(
            lastStep: "fetch user",
            account: account,
            underlying: SmokeError.profileEmailMismatch(expected: account.email, actual: actualEmail),
            cleanupDiagnostics: []
        )

        XCTAssertFalse(failure.description.contains(account.email))
        XCTAssertFalse(failure.description.contains(actualEmail))
        XCTAssertFalse(failure.description.contains("expected="))
        XCTAssertFalse(failure.description.contains("actual="))
    }

    func testSmokeConfigurationPrefersTestVerificationCode() throws {
        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "https://api.example.test",
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_TEST_VERIFICATION_CODE": "111111",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "222222"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://api.example.test")
        XCTAssertEqual(configuration.verificationCode, "111111")
    }

    func testSmokeConfigurationPrefersTestVerificationCodeFileOverRawCode() throws {
        let codeFile = try makeVerificationCodeFile(contents: "333333")

        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
            "MAVIO_TEST_VERIFICATION_CODE": "111111",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "222222"
        ])

        XCTAssertEqual(configuration.verificationCode, "333333")
    }

    func testSmokeConfigurationFallsBackToRealBackendVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: "444444")

        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE": codeFile.path,
            "MAVIO_TEST_VERIFICATION_CODE": "",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "222222"
        ])

        XCTAssertEqual(configuration.verificationCode, "444444")
    }

    func testSmokeConfigurationRejectsEmptyVerificationCodeFileInsteadOfFallingBackToRawCode() throws {
        let codeFile = try makeVerificationCodeFile(contents: "\n")

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            XCTAssertEqual(String(describing: error), SmokeError.missingVerificationCode.description)
        }
    }

    func testSmokeConfigurationRejectsMultilineVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: "111111\n222222\n")

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Invalid verification code file"))
            XCTAssertTrue(description.contains("reason=multiLine"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(codeFile.path))
            XCTAssertFalse(description.contains("111111"))
            XCTAssertFalse(description.contains("222222"))
        }
    }

    func testSmokeConfigurationRejectsEmbeddedNewlineVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: "111111\n222222")

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Invalid verification code file"))
            XCTAssertTrue(description.contains("reason=multiLine"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(codeFile.path))
            XCTAssertFalse(description.contains("111111"))
            XCTAssertFalse(description.contains("222222"))
        }
    }

    func testSmokeConfigurationRejectsLeadingNewlineVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: "\n111111")

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Invalid verification code file"))
            XCTAssertTrue(description.contains("reason=multiLine"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(codeFile.path))
            XCTAssertFalse(description.contains("111111"))
        }
    }

    func testSmokeConfigurationRejectsCarriageReturnVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: "111111\r\n")

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Invalid verification code file"))
            XCTAssertTrue(description.contains("reason=multiLine"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(codeFile.path))
            XCTAssertFalse(description.contains("111111"))
        }
    }

    func testSmokeConfigurationRejectsOversizedVerificationCodeFile() throws {
        let codeFile = try makeVerificationCodeFile(contents: String(repeating: "1", count: 65))

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": codeFile.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("reason=tooLarge"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(codeFile.path))
        }
    }

    func testSmokeConfigurationRejectsDirectoryVerificationCodeFile() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-backend-smoke-dir-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directoryURL)
        }

        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": directoryURL.path,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("reason=notRegular"))
            XCTAssertTrue(description.contains("pathPresent=true"))
            XCTAssertFalse(description.contains(directoryURL.path))
        }
    }

    func testSmokeConfigurationFallsBackToRealBackendVerificationCode() throws {
        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "222222"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://real.example.test")
        XCTAssertEqual(configuration.verificationCode, "222222")
    }

    func testSmokeConfigurationReleaseGateRequiresExplicitBaseURL() throws {
        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            XCTAssertEqual(String(describing: error), SmokeError.missingReleaseGateBaseURL.description)
        }
    }

    func testSmokeConfigurationReleaseGateRejectsDefaultVerificationCodeFallback() throws {
        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_BASE_URL": "https://release-gate.example.test",
                "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
            ])
        ) { error in
            XCTAssertEqual(String(describing: error), SmokeError.missingReleaseGateVerificationCode.description)
        }
    }

    func testSmokeConfigurationNonReleaseGateDefaultsToHTTPSBaseURL() throws {
        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "111111"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://testing.api.volosophy.ai")
    }

    func testSmokeConfigurationRejectsCleartextBaseURLWithoutOptIn() throws {
        let cleartextURL = "HTTP://testing.api.mavio.ai:9000"
        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_BASE_URL": cleartextURL,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1."))
            XCTAssertTrue(description.contains("baseURLPresent=true"))
            XCTAssertFalse(description.contains(cleartextURL))
        }
    }

    func testSmokeConfigurationAllowsCleartextBaseURLWithExplicitOptIn() throws {
        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "HTTP://testing.api.mavio.ai:9000",
            "MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND": "1",
            "MAVIO_TEST_VERIFICATION_CODE": "111111"
        ])

        XCTAssertEqual(configuration.baseURL.scheme?.lowercased(), "http")
    }

    func testSmokeConfigurationRequiresExplicitDefaultVerificationCodeOptIn() throws {
        XCTAssertThrowsError(try SmokeConfiguration.load(environment: [:])) { error in
            XCTAssertEqual(String(describing: error), SmokeError.missingVerificationCode.description)
        }

        let configuration = try SmokeConfiguration.load(environment: [
            "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
        ])
        XCTAssertEqual(configuration.verificationCode, "037941")
    }

    func testSmokeConfigurationRejectsInvalidBaseURL() {
        let invalidURL = "https://exa mple.test/private?token=secret"
        XCTAssertThrowsError(
            try SmokeConfiguration.load(environment: [
                "MAVIO_TEST_BASE_URL": invalidURL,
                "MAVIO_TEST_VERIFICATION_CODE": "111111"
            ])
        ) { error in
            let description = String(describing: error)
            XCTAssertTrue(description.contains("Invalid MAVIO_TEST_BASE_URL"))
            XCTAssertTrue(description.contains("baseURLPresent=true"))
            XCTAssertFalse(description.contains(invalidURL))
            XCTAssertFalse(description.contains("token=secret"))
        }
    }

    private func makeVerificationCodeFile(contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-backend-smoke-\(UUID().uuidString)")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

}
