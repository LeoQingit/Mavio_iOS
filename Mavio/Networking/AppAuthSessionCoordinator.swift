import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

actor AppAuthSessionCoordinator:
    MavioNetwork.AuthSessionRefreshing,
    MavioNetwork.AuthSessionAccessContextProviding,
    MavioNetwork.AuthSessionCurrentAccessTokenProviding {
    private static let maxStagedLoadedSessionCount = 8

    private let userCore: UserCore
    private let refreshTokenLoader: @Sendable () async throws -> Token
    private var coordinatedSession: MavioNetwork.CoordinatedAuthSession?
    private var stagedLoadedSessions: [UInt64: Token] = [:]
    private var nextRefreshID: UInt64 = 0

    init(
        userCore: UserCore = .shared,
        refreshTokenLoader: @escaping @Sendable () async throws -> Token
    ) {
        self.userCore = userCore
        self.refreshTokenLoader = refreshTokenLoader
        self.coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: MavioNetwork.AuthSessionRefreshCallbacks(
                currentAccessToken: { [weak self] in
                    await self?.currentAccessToken()
                },
                isAccessTokenNearlyExpired: { [weak self] in
                    await self?.isAccessTokenNearlyExpired() ?? true
                },
                loadRefreshedSession: { [weak self] in
                    guard let self else {
                        throw CancellationError()
                    }
                    return try await self.loadRefreshedSession()
                },
                commitRefreshedSession: { [weak self] result in
                    guard let self else {
                        throw CancellationError()
                    }
                    try await self.commitRefreshedSession(result)
                },
                handleRefreshFailure: { [weak self] in
                    await self?.handleRefreshFailure()
                }
            )
        )
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        guard let coordinatedSession else {
            throw CancellationError()
        }
        return try await coordinatedSession.accessToken(policy: policy)
    }

    func accessTokenContext(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext {
        guard let coordinatedSession else {
            throw CancellationError()
        }
        return try await coordinatedSession.accessTokenContext(policy: policy)
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let coordinatedSession else {
            throw CancellationError()
        }
        return try await coordinatedSession.currentAccessTokenContext()
    }

    private func currentAccessToken() async -> String? {
        await userCore.currentToken()?.token
    }

    private func isAccessTokenNearlyExpired() async -> Bool {
        await userCore.isTokenNearlyExpired()
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        try Task.checkCancellation()
        let token = try await refreshTokenLoader()
        try Task.checkCancellation()
        let refreshID = stageLoadedSession(token)
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    private func stageLoadedSession(_ token: Token) -> UInt64 {
        nextRefreshID &+= 1
        let refreshID = nextRefreshID
        stagedLoadedSessions[refreshID] = token
        purgeStagedLoadedSessionsIfNeeded()
        return refreshID
    }

    private func purgeStagedLoadedSessionsIfNeeded() {
        let overflowCount = stagedLoadedSessions.count - Self.maxStagedLoadedSessionCount
        guard overflowCount > 0 else {
            return
        }

        for refreshID in stagedLoadedSessions.keys.sorted().prefix(overflowCount) {
            stagedLoadedSessions.removeValue(forKey: refreshID)
        }
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()

        guard let refreshID = result.refreshID,
              let token = stagedLoadedSessions.removeValue(forKey: refreshID) else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }

        await userCore.update(token: token)
    }

    func handleRefreshFailure() async {
        await userCore.clearSession()
        await userCore.setLoginVC()
    }
}

enum TokenRefreshEndpoint {
    static var endpoint: Endpoint<Token> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.refreshToken.mavioPath, auth: .none),
            method: .post,
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }
}
