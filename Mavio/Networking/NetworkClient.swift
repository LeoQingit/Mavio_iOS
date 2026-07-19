import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork
@_spi(SessionEpochFencing) import MavioNetwork

public enum MavioAPIClient {
    private final class RefreshClientBox: @unchecked Sendable {
        private let lock = NSLock()
        private var client: MavioNetwork.NetworkClient?

        func set(_ client: MavioNetwork.NetworkClient) {
            lock.withLock {
                self.client = client
            }
        }

        func get() -> MavioNetwork.NetworkClient? {
            lock.withLock {
                client
            }
        }

        func closeAndClear() {
            let clientToClose = lock.withLock {
                let current = client
                client = nil
                return current
            }
            clientToClose?.close()
        }
    }

    private final class CurrentTokenAuthSession: MavioNetwork.AuthSessionRefreshing,
        MavioNetwork.AuthSessionCurrentAccessTokenProviding,
        MavioNetwork.AuthSessionClosing,
        @unchecked Sendable {
        private weak var coordinator: AppAuthSessionCoordinator?

        init(coordinator: AppAuthSessionCoordinator) {
            self.coordinator = coordinator
        }

        func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
            try await currentAccessTokenContext().token
        }

        func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
            guard let coordinator else {
                throw CancellationError()
            }

            return try await coordinator.currentAccessTokenContext()
        }

        func handleRefreshFailure() async {
            await coordinator?.handleRefreshFailure(failureReportGate: TokenRefreshFailureReportGate.current)
        }

        func close() {
            coordinator?.close()
        }
    }

    struct Dependencies {
        let environmentProvider: any NetworkEnvironmentProviding
        let environment: MavioNetwork.NetworkEnvironment
        let deviceInfoProvider: any MavioNetwork.DeviceInfoProviding
        let authSession: any MavioNetwork.AuthSessionRefreshing
        let logger: any MavioNetwork.NetworkLogging
        let managedSession: ManagedURLSession
        let managedSessionOwnership: NetworkClientSessionOwnership

        init(
            environmentProvider: any NetworkEnvironmentProviding = AppNetworkEnvironmentProvider.shared,
            deviceInfoProvider: any MavioNetwork.DeviceInfoProviding = AppDeviceInfoProvider(),
            authSession: (any MavioNetwork.AuthSessionRefreshing)? = nil,
            userCore: UserCore = .shared,
            logger: any MavioNetwork.NetworkLogging = NoopNetworkLogger(),
            sessionConfiguration: SessionConfiguration = .default,
            managedSessionFactory: (SessionConfiguration) -> ManagedURLSession = {
                MavioNetwork.URLSessionNetworkSession.makeCustomSession(configuration: $0)
            },
            managedSession: ManagedURLSession? = nil
        ) {
            let environment = environmentProvider.environment
            let ownsCreatedSession = managedSession == nil
            let resolvedManagedSession = managedSession ?? managedSessionFactory(sessionConfiguration)
            let resolvedManagedSessionOwnership: NetworkClientSessionOwnership = ownsCreatedSession ? .owned : .borrowed
            let resolvedAuthSession = authSession ?? Self.makeAppAuthSessionCoordinator(
                userCore: userCore,
                environment: environment,
                deviceInfoProvider: deviceInfoProvider,
                logger: logger,
                managedSession: resolvedManagedSession,
                managedSessionOwnership: resolvedManagedSessionOwnership
            )

            self.environmentProvider = environmentProvider
            self.environment = environment
            self.deviceInfoProvider = deviceInfoProvider
            self.authSession = resolvedAuthSession
            self.logger = logger
            self.managedSession = resolvedManagedSession
            self.managedSessionOwnership = resolvedManagedSessionOwnership
        }

        private static func makeAppAuthSessionCoordinator(
            userCore: UserCore,
            environment: MavioNetwork.NetworkEnvironment,
            deviceInfoProvider: any MavioNetwork.DeviceInfoProviding,
            logger: any MavioNetwork.NetworkLogging,
            managedSession: ManagedURLSession,
            managedSessionOwnership: NetworkClientSessionOwnership
        ) -> AppAuthSessionCoordinator {
            let refreshClientBox = RefreshClientBox()
            let coordinator = AppAuthSessionCoordinator(
                userCore: userCore,
                closeOwnedResources: {
                    refreshClientBox.closeAndClear()
                }
            ) {
                guard let refreshClient = refreshClientBox.get() else {
                    throw NetworkError.invalidRequest(reason: "Refresh client is not configured.")
                }
                return try await refreshClient.send(MavioAuthAPI.refreshSession())
            }
            let currentTokenAuthSession = CurrentTokenAuthSession(coordinator: coordinator)
            refreshClientBox.set(MavioNetwork.NetworkClient(
                environment: environment,
                authSession: currentTokenAuthSession,
                deviceInfo: deviceInfoProvider,
                logger: logger,
                managedSession: managedSession,
                sessionOwnership: .borrowed
            ))

            return coordinator
        }
    }

    private static let sharedDependencies = Dependencies()

    static let shared = makeClient(dependencies: sharedDependencies)

    static func makeClient(dependencies: Dependencies) -> MavioNetwork.NetworkClient {
        MavioNetwork.NetworkClient(
            environment: dependencies.environment,
            authSession: dependencies.authSession,
            deviceInfo: dependencies.deviceInfoProvider,
            logger: dependencies.logger,
            managedSession: dependencies.managedSession,
            sessionOwnership: dependencies.managedSessionOwnership
        )
    }

    public static func createCustomSession(configuration: SessionConfiguration = .default) -> ManagedURLSession {
        MavioNetwork.URLSessionNetworkSession.makeCustomSession(configuration: configuration)
    }

    @available(*, unavailable, message: "Background upload sessions require full delegate and app lifecycle handling before use.")
    public static func createBackgroundUploadSession(identifier: String) -> URLSession {
        fatalError("Background upload sessions are unavailable until the full lifecycle is implemented.")
    }

    public static func send<Response: Sendable>(
        _ endpoint: Endpoint<Response>,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> Response {
        try await shared.send(endpoint, progress: progressHandler)
    }

    public static func signOut() async throws {
        try await signOut(
            using: shared,
            coordinator: sharedDependencies.authSession as? AppAuthSessionCoordinator
        )
    }

    static func signOut(
        using client: MavioNetwork.NetworkClient,
        coordinator: AppAuthSessionCoordinator? = nil,
        userCore: UserCore = .shared
    ) async throws {
        guard let retirement = try await retireSessionForSignOut(
            using: coordinator,
            userCore: userCore
        ) else { return }
        try await sendRetiredSessionSignOut(retirement.authorization, using: client)
    }

    static func retireSessionForSignOut(
        using coordinator: AppAuthSessionCoordinator? = sharedDependencies.authSession
            as? AppAuthSessionCoordinator,
        userCore: UserCore = .shared
    ) async throws -> LogoutRetirementResult? {
        if let coordinator {
            return try await coordinator.retireSessionForSignOut()
        }
        let retiredSession = try await userCore.retireSession()
        return LogoutRetirementResult(
            authorization: RetiredSessionAuthorization(token: retiredSession.token?.token),
            accountLifecycleGeneration: retiredSession.accountLifecycleGeneration
        )
    }

    static func sendRetiredSessionSignOut(
        _ authorization: RetiredSessionAuthorization,
        using client: MavioNetwork.NetworkClient = shared
    ) async throws {
        try await client.sendRetiredSessionSignOut(authorization)
    }

    static func sendUncommittedSessionRevoke(
        jwt: JwtDetail,
        using client: MavioNetwork.NetworkClient = shared
    ) async throws {
        try await client.sendRetiredSessionSignOut(
            RetiredSessionAuthorization(token: jwt.token)
        )
    }

    static func beginAuthSessionCommitAdmission() async throws -> UInt64 {
        try await beginAuthSessionCommitAdmission(
            using: sharedDependencies.authSession as! AppAuthSessionCoordinator
        )
    }

    static func beginAuthSessionCommitAdmission(
        using coordinator: AppAuthSessionCoordinator
    ) async throws -> UInt64 {
        try await coordinator.beginAuthSessionCommit()
    }

    /// Returns `0` when cancellation or closure prevents retirement; committing that generation is a no-op.
    public static func beginAuthSessionCommit() async -> UInt64 {
        (try? await (sharedDependencies.authSession as! AppAuthSessionCoordinator)
            .beginAuthSessionCommit()) ?? 0
    }

    static func beginAuthSessionCommit(using coordinator: AppAuthSessionCoordinator) async -> UInt64 {
        (try? await coordinator.beginAuthSessionCommit()) ?? 0
    }

    @discardableResult
    public static func commitAuthSession(_ jwt: JwtDetail, expectedSessionGeneration: UInt64) async -> Bool {
        await commitAuthSession(
            jwt,
            expectedSessionGeneration: expectedSessionGeneration,
            using: sharedDependencies.authSession as! AppAuthSessionCoordinator
        )
    }

    static func commitAuthSession(
        _ jwt: JwtDetail,
        expectedSessionGeneration: UInt64,
        using coordinator: AppAuthSessionCoordinator
    ) async -> Bool {
        await coordinator.commitAuthSession(
            jwt,
            expectedSessionGeneration: expectedSessionGeneration
        )
    }

    @available(*, unavailable, message: "Capture beginAuthSessionCommit() before starting auth and call commitAuthSession(_:expectedSessionGeneration:) so stale auth responses cannot overwrite newer session state.")
    public static func commitAuthSession(_ jwt: JwtDetail) async {
        _ = jwt
    }

    @discardableResult
    public static func refreshTokenIfNeeded() async throws -> String {
        try await shared.refreshTokenIfNeeded()
    }
}
