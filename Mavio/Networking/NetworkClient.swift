import Foundation
import MavioNetwork

public enum MavioAPIClient {
    struct Dependencies {
        let environmentProvider: any NetworkEnvironmentProviding
        let environment: MavioNetwork.NetworkEnvironment
        let deviceInfoProvider: any MavioNetwork.DeviceInfoProviding
        let authSession: any MavioNetwork.AuthSessionCoordinating
        let logger: any MavioNetwork.NetworkLogging
        let managedSession: ManagedURLSession

        init(
            environmentProvider: any NetworkEnvironmentProviding = AppNetworkEnvironmentProvider.shared,
            deviceInfoProvider: any MavioNetwork.DeviceInfoProviding = AppDeviceInfoProvider(),
            authSession: (any MavioNetwork.AuthSessionCoordinating)? = nil,
            logger: any MavioNetwork.NetworkLogging = AppNetworkLogger(),
            sessionConfiguration: SessionConfiguration = .default,
            managedSession: ManagedURLSession? = nil
        ) {
            let environment = environmentProvider.environment
            let resolvedManagedSession = managedSession ?? MavioNetwork.URLSessionNetworkSession.makeCustomSession(
                configuration: sessionConfiguration
            )
            let resolvedAuthSession = authSession ?? Self.makeAppAuthSessionCoordinator(
                environment: environment,
                deviceInfoProvider: deviceInfoProvider,
                logger: logger,
                managedSession: resolvedManagedSession
            )

            self.environmentProvider = environmentProvider
            self.environment = environment
            self.deviceInfoProvider = deviceInfoProvider
            self.authSession = resolvedAuthSession
            self.logger = logger
            self.managedSession = resolvedManagedSession
        }

        private static func makeAppAuthSessionCoordinator(
            environment: MavioNetwork.NetworkEnvironment,
            deviceInfoProvider: any MavioNetwork.DeviceInfoProviding,
            logger: any MavioNetwork.NetworkLogging,
            managedSession: ManagedURLSession
        ) -> AppAuthSessionCoordinator {
            let refreshClient = MavioNetwork.NetworkClient(
                environment: environment,
                authSession: nil,
                deviceInfo: deviceInfoProvider,
                logger: logger,
                managedSession: managedSession
            )

            return AppAuthSessionCoordinator {
                try await refreshClient.send(TokenRefreshEndpoint.endpoint)
            }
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
            managedSession: dependencies.managedSession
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

    @discardableResult
    public static func refreshTokenIfNeeded() async throws -> String {
        try await shared.refreshTokenIfNeeded()
    }
}
