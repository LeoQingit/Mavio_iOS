#if DEBUG
import MavioNetwork
import SwiftUI

enum AutomationAuthenticationFixture {
    enum Failure: Error {
        case unsupportedOperation
    }

    static let email = "automation.user@example.invalid"
    static let referralCode = "FRIEND42"
    static let jwt = JwtDetail(
        token: "automation-local-session",
        tokenType: "Bearer",
        expiresAtUnixSeconds: 4_102_444_800
    )

    private static let passwordHash =
        "e6a7156730f7af5b1b92995695010c877e9abe0c5eee9668fb82fa1f18866da8"
    private static let credentialService = "com.mavio.account-session.automation"
    private static let restoreSuppressionService =
        "com.mavio.account-credential-retirement-fence.automation"

    static func credentialStore() -> KeychainAccountCredentialStore {
        KeychainAccountCredentialStore(service: credentialService)
    }

    static func restoreSuppression() -> KeychainAccountCredentialRestoreSuppression {
        KeychainAccountCredentialRestoreSuppression(service: restoreSuppressionService)
    }

    static func analysisSessionRootURL(fileManager: FileManager = .default) -> URL {
        analysisSessionRootURL(
            applicationSupportURL: fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
        )
    }

    static func analysisSessionRootURL(applicationSupportURL: URL) -> URL {
        applicationSupportURL
            .appendingPathComponent("Mavio", isDirectory: true)
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("AnalysisSessions", isDirectory: true)
    }

    static func resetAnalysisSessions(fileManager: FileManager = .default) throws {
        try resetAnalysisSessions(
            rootURL: analysisSessionRootURL(fileManager: fileManager),
            fileManager: fileManager
        )
    }

    static func resetAnalysisSessions(
        rootURL: URL,
        fileManager: FileManager
    ) throws {
        guard fileManager.fileExists(atPath: rootURL.path) else { return }
        try fileManager.removeItem(at: rootURL)
    }

    static func analysisSessionStore(fileManager: FileManager = .default) -> AnalysisSessionStore {
        AnalysisSessionStore(
            rootURL: analysisSessionRootURL(fileManager: fileManager),
            fileManager: fileManager
        )
    }

    static func networkAdapter(
        userCore: UserCore,
        coordinator: AppAuthSessionCoordinator,
        registrationAccountState: AutomationRegistrationAccountState? = nil
    ) -> AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: {
                try await coordinator.beginAuthSessionCommit()
            },
            signIn: { payload in
                if let registrationAccountState {
                    return try await registrationAccountState.signIn(payload)
                }
                guard payload == .emailPassword(email: email, passwordHash: passwordHash) else {
                    throw NetworkError.httpStatus(statusCode: 401, data: Data())
                }
                return jwt
            },
            requestCode: { email, purpose in
                guard let registrationAccountState else {
                    throw Failure.unsupportedOperation
                }
                try await registrationAccountState.requestCode(
                    email: email,
                    purpose: purpose
                )
            },
            checkResetCode: { email, code in
                guard let registrationAccountState else {
                    throw Failure.unsupportedOperation
                }
                try await registrationAccountState.checkResetCode(email: email, code: code)
            },
            resetPassword: { email, code, passwordHash in
                guard let registrationAccountState else {
                    throw Failure.unsupportedOperation
                }
                try await registrationAccountState.resetPassword(
                    email: email,
                    code: code,
                    passwordHash: passwordHash
                )
            },
            redeemInvite: { code in
                guard let registrationAccountState else {
                    throw Failure.unsupportedOperation
                }
                return try await registrationAccountState.redeemInvite(code: code)
            },
            commitAuthSession: { jwt, generation in
                await coordinator.commitAuthSession(
                    jwt,
                    expectedSessionGeneration: generation
                )
            },
            isAuthSessionGenerationCurrent: { generation in
                await userCore.sessionGeneration() == generation
            },
            revokeUncommittedSession: { _ in }
        )
    }

    static let user = UserView(
        id: "automation-user",
        username: "Automation User",
        email: email,
        appleLinked: false,
        hasPassword: true,
        creditBalance: 100,
        inviteCode: "AUTOMATION",
        createdAt: "2026-07-23T00:00:00Z",
        updatedAt: "2026-07-23T00:00:00Z"
    )
}

actor AutomationRegistrationAccountState {
    private var pendingRegistrationEmail: String?
    private var pendingResetEmail: String?
    private var passwordHash: String?
    private var user: UserView?

    func requestCode(email: String, purpose: CodePurpose) throws {
        switch purpose {
        case .register:
            pendingRegistrationEmail = email
        case .resetPassword:
            guard user?.email == email else {
                throw AutomationAuthenticationFixture.Failure.unsupportedOperation
            }
            pendingResetEmail = email
        default:
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
    }

    func signIn(_ payload: AuthPayload) throws -> JwtDetail {
        switch payload {
        case let .emailRegister(email, passwordHash, code):
            guard email == pendingRegistrationEmail, code == "037941" else {
                throw AutomationAuthenticationFixture.Failure.unsupportedOperation
            }
            user = UserView(
                id: "automation-registration-user",
                username: "Automation Registrant",
                email: email,
                appleLinked: false,
                hasPassword: true,
                creditBalance: 100,
                inviteCode: "AUTOMATION",
                createdAt: "2026-07-23T00:00:00Z",
                updatedAt: "2026-07-23T00:00:00Z"
            )
            self.passwordHash = passwordHash
            pendingRegistrationEmail = nil
            return AutomationAuthenticationFixture.jwt
        case let .emailPassword(email, passwordHash):
            guard user?.email == email, self.passwordHash == passwordHash else {
                throw NetworkError.httpStatus(statusCode: 401, data: Data())
            }
            return AutomationAuthenticationFixture.jwt
        case .apple:
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
    }

    func resetPassword(email: String, code: String, passwordHash: String) throws {
        guard email == pendingResetEmail,
              user?.email == email else {
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
        guard code == "037941" else {
            throw NetworkError.backend(
                BackendError(
                    code: "InvalidVerificationCode",
                    detail: nil,
                    msg: ""
                ),
                statusCode: 400,
                data: Data()
            )
        }
        self.passwordHash = passwordHash
        pendingResetEmail = nil
    }

    func checkResetCode(email: String, code: String) throws {
        guard email == pendingResetEmail,
              user?.email == email else {
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
        guard code == "037941" else {
            throw NetworkError.backend(
                BackendError(
                    code: "InvalidVerificationCode",
                    detail: nil,
                    msg: "Invalid verification code."
                ),
                statusCode: 400,
                data: Data()
            )
        }
    }

    func redeemInvite(code: String) throws -> UserView {
        guard let currentUser = user,
              !currentUser.inviteRedeemed,
              code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                == AutomationAuthenticationFixture.referralCode else {
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
        let redeemedUser = UserView(
            id: currentUser.id,
            username: currentUser.username,
            email: currentUser.email,
            appleLinked: currentUser.appleLinked,
            hasPassword: currentUser.hasPassword,
            creditBalance: currentUser.creditBalance + 10,
            inviteCode: currentUser.inviteCode,
            inviteRedeemed: true,
            birthday: currentUser.birthday,
            gender: currentUser.gender,
            dominantHand: currentUser.dominantHand,
            height: currentUser.height,
            weight: currentUser.weight,
            ntrp: currentUser.ntrp,
            createdAt: currentUser.createdAt,
            updatedAt: currentUser.updatedAt,
            avatar: currentUser.avatar
        )
        user = redeemedUser
        return redeemedUser
    }

    func loadCurrentUser() throws -> UserView {
        guard let user else {
            throw AutomationAuthenticationFixture.Failure.unsupportedOperation
        }
        return user
    }
}

@MainActor
final class AutomationAuthenticationComposition: ObservableObject {
    let sessionState: AppSessionViewState
    let userCore: UserCore
    let analysisSessionStore: AnalysisSessionStore
    let network: AuthenticationNetworkAdapter

    init(
        registrationAccountState: AutomationRegistrationAccountState?,
        credentialStore: any AccountCredentialStore =
            AutomationAuthenticationFixture.credentialStore(),
        restoreSuppression: any AccountCredentialRestoreSuppressing =
            AutomationAuthenticationFixture.restoreSuppression()
    ) {
        let userCore = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: restoreSuppression
        )
        let analysisSessionStore = AutomationAuthenticationFixture.analysisSessionStore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let creditsNoticeCoordinator = CreditsNoticeCoordinator(
            fetchNotice: { nil },
            markRead: { _ in },
            refreshCurrentUser: {}
        )
        let sessionState = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: {
                if let registrationAccountState {
                    return try await registrationAccountState.loadCurrentUser()
                }
                return AutomationAuthenticationFixture.user
            },
            creditsNoticeCoordinator: creditsNoticeCoordinator,
            retireSessionForLogout: {
                try await coordinator.retireSessionForSignOut()
            },
            sendRetiredSessionSignOut: { _ in },
            deleteAccountRequest: {}
        )

        self.userCore = userCore
        self.analysisSessionStore = analysisSessionStore
        self.network = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator,
            registrationAccountState: registrationAccountState
        )
        self.sessionState = sessionState
    }
}

struct AutomationAuthenticationFixtureView: View {
    @StateObject private var composition: AutomationAuthenticationComposition

    init(registrationAccountState: AutomationRegistrationAccountState? = nil) {
        _composition = StateObject(
            wrappedValue: AutomationAuthenticationComposition(
                registrationAccountState: registrationAccountState
            )
        )
    }

    var body: some View {
        ContentView(
            sessionState: composition.sessionState,
            userCore: composition.userCore,
            analysisSessionStore: composition.analysisSessionStore,
            authenticationNetwork: composition.network
        )
    }
}
#endif
