import Foundation
import MavioNetwork

public enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

public actor AppAuthSessionCoordinator: MavioNetwork.AuthSessionCoordinating {
    private let userCore: UserCore
    private let refreshTokenLoader: @Sendable () async throws -> Token
    private var mostRecentLoadedSession: (refreshID: UInt64, token: Token)?
    private var nextRefreshID: UInt64 = 0

    init(
        userCore: UserCore = .shared,
        refreshTokenLoader: @escaping @Sendable () async throws -> Token
    ) {
        self.userCore = userCore
        self.refreshTokenLoader = refreshTokenLoader
    }

    public func currentAccessToken() async -> String? {
        await userCore.currentToken()?.token
    }

    public func isAccessTokenNearlyExpired() async -> Bool {
        await userCore.isTokenNearlyExpired()
    }

    public func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        let token = try await refreshTokenLoader()
        nextRefreshID &+= 1
        let refreshID = nextRefreshID
        mostRecentLoadedSession = (refreshID, token)
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    public func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()

        guard let session = mostRecentLoadedSession,
              session.refreshID == result.refreshID else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }

        await userCore.update(token: session.token)
    }

    public func handleRefreshFailure() async {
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
