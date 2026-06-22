import Foundation
@_spi(AuthSessionRefreshLoading)
import MavioNetwork

public enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

actor AppAuthSessionCoordinator: MavioNetwork.AuthSessionRefreshing, MavioNetwork.AuthSessionRefreshLoading {
    private let userCore: UserCore
    private let refreshTokenLoader: @Sendable () async throws -> Token
    private let refreshCoordinator = MavioNetwork.TokenRefreshCoordinator()
    private let refreshScope = MavioNetwork.TokenRefreshScope()
    private var mostRecentLoadedSession: (refreshID: UInt64, token: Token)?
    private var nextRefreshID: UInt64 = 0

    init(
        userCore: UserCore = .shared,
        refreshTokenLoader: @escaping @Sendable () async throws -> Token
    ) {
        self.userCore = userCore
        self.refreshTokenLoader = refreshTokenLoader
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        switch policy {
        case .reuseIfValid:
            if !(await userCore.isTokenNearlyExpired()),
               let token = await userCore.currentToken()?.token,
               !token.isEmpty {
                return .current(token)
            }
        case .forceRefresh:
            break
        }

        let refreshFlight = try await refreshCoordinator.refreshFlight(using: self, scope: refreshScope)
        return .refreshed(refreshFlight.result)
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        let token = try await refreshTokenLoader()
        nextRefreshID &+= 1
        let refreshID = nextRefreshID
        mostRecentLoadedSession = (refreshID, token)
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()

        guard let session = mostRecentLoadedSession,
              session.refreshID == result.refreshID else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }

        await userCore.update(token: session.token)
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
