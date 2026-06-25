import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

private final class AppAuthSessionCoordinatorCallbackTarget: @unchecked Sendable {
    weak var coordinator: AppAuthSessionCoordinator?

    func makeRefreshCallbacks() -> MavioNetwork.AuthSessionRefreshCallbacks {
        MavioNetwork.AuthSessionRefreshCallbacks(
            currentAccessToken: { [weak self] in
                await self?.coordinator?.currentAccessToken()
            },
            isAccessTokenNearlyExpired: { [weak self] in
                await self?.coordinator?.isAccessTokenNearlyExpired() ?? true
            },
            loadRefreshedSession: { [weak self] in
                guard let coordinator = self?.coordinator else {
                    throw CancellationError()
                }
                return try await coordinator.loadRefreshedSession()
            },
            commitRefreshedSession: { [weak self] result in
                guard let coordinator = self?.coordinator else {
                    throw CancellationError()
                }
                try await coordinator.commitRefreshedSession(result)
            },
            handleRefreshFailure: { [weak self] in
                await self?.coordinator?.handleRefreshFailure()
            }
        )
    }
}

actor AppAuthSessionCoordinator:
    MavioNetwork.AuthSessionRefreshing,
    MavioNetwork.AuthSessionAccessContextProviding,
    MavioNetwork.AuthSessionCurrentAccessTokenProviding {
    private static let maxStagedLoadedSessionCount = 8

    private let callbackTarget: AppAuthSessionCoordinatorCallbackTarget
    private let userCore: UserCore
    private let refreshTokenLoader: @Sendable () async throws -> JwtDetail
    private var coordinatedSession: MavioNetwork.CoordinatedAuthSession?
    private var stagedLoadedSessions: [UInt64: Token] = [:]
    private var nextRefreshID: UInt64 = 0

    init(
        userCore: UserCore = .shared,
        refreshTokenLoader: @escaping @Sendable () async throws -> JwtDetail
    ) {
        let callbackTarget = AppAuthSessionCoordinatorCallbackTarget()
        self.callbackTarget = callbackTarget
        self.userCore = userCore
        self.refreshTokenLoader = refreshTokenLoader
        self.coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: callbackTarget.makeRefreshCallbacks()
        )
        callbackTarget.coordinator = self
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

    fileprivate func currentAccessToken() async -> String? {
        await userCore.currentToken()?.token
    }

    fileprivate func isAccessTokenNearlyExpired() async -> Bool {
        await userCore.isTokenNearlyExpired()
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        try Task.checkCancellation()
        let jwt = try await refreshTokenLoader()
        let token = Token(token: jwt.token, expiresAt: jwt.expiresAtDate)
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
