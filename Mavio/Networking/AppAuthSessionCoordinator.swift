import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

private struct StagedLoadedSession {
    let token: Token
    let refreshGeneration: UInt64
    let storeSessionGeneration: UInt64
}

private final class PendingRefreshFailureClear: @unchecked Sendable {
    let invalidatedRefreshGeneration: UInt64
    private let lock = NSLock()
    private var isCompleted = false
    private var continuations: [CheckedContinuation<Void, Never>] = []

    init(invalidatedRefreshGeneration: UInt64) {
        self.invalidatedRefreshGeneration = invalidatedRefreshGeneration
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isCompleted {
                lock.unlock()
                continuation.resume()
                return
            }
            continuations.append(continuation)
            lock.unlock()
        }
    }

    func complete() {
        lock.lock()
        guard !isCompleted else {
            lock.unlock()
            return
        }
        isCompleted = true
        let pendingContinuations = continuations
        continuations.removeAll()
        lock.unlock()

        for continuation in pendingContinuations {
            continuation.resume()
        }
    }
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
            discardLoadedSession: { [weak self] result in
                await self?.coordinator?.discardLoadedSession(result)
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
    private let callbackTarget: AppAuthSessionCoordinatorCallbackTarget
    private let userCore: UserCore
    private let beforeUserCoreUpdateForTesting: @Sendable () async -> Void
    private let beforeSetLoginVCForTesting: @Sendable () async -> Void
    private let refreshTokenLoader: @Sendable () async throws -> JwtDetail
    private var coordinatedSession: MavioNetwork.CoordinatedAuthSession?
    private var stagedLoadedSessions: [UInt64: StagedLoadedSession] = [:]
    private var refreshGeneration: UInt64 = 0
    private var nextRefreshID: UInt64 = 0
    private var pendingRefreshFailureClear: PendingRefreshFailureClear?
    private var activeRefreshFailureClearCount = 0

    init(
        userCore: UserCore = .shared,
        beforeUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        beforeSetLoginVCForTesting: @escaping @Sendable () async -> Void = {},
        refreshTokenLoader: @escaping @Sendable () async throws -> JwtDetail
    ) {
        let callbackTarget = AppAuthSessionCoordinatorCallbackTarget()
        self.callbackTarget = callbackTarget
        self.userCore = userCore
        self.beforeUserCoreUpdateForTesting = beforeUserCoreUpdateForTesting
        self.beforeSetLoginVCForTesting = beforeSetLoginVCForTesting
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
        var invalidatedRefreshGeneration = await awaitRefreshFailureClearIfNeeded()
        try Task.checkCancellation()
        let storeSessionGeneration = await userCore.sessionGeneration()
        let jwt = try await refreshTokenLoader()
        invalidatedRefreshGeneration = await awaitRefreshFailureClearIfNeeded() ?? invalidatedRefreshGeneration
        let token = Token(token: jwt.token, expiresAt: jwt.expiresAtDate)
        try Task.checkCancellation()
        let refreshID = try await stageLoadedSession(
            token,
            storeSessionGeneration: storeSessionGeneration,
            invalidatedRefreshGeneration: invalidatedRefreshGeneration
        )
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    private func awaitRefreshFailureClearIfNeeded() async -> UInt64? {
        var invalidatedRefreshGeneration: UInt64?
        while let pendingClear = pendingRefreshFailureClear {
            invalidatedRefreshGeneration = pendingClear.invalidatedRefreshGeneration
            await pendingClear.wait()
        }
        return invalidatedRefreshGeneration
    }

    private func stageLoadedSession(
        _ token: Token,
        storeSessionGeneration: UInt64,
        invalidatedRefreshGeneration: UInt64?
    ) async throws -> UInt64 {
        var generationInvalidatedByClear = invalidatedRefreshGeneration
        while true {
            try Task.checkCancellation()
            if let pendingClear = pendingRefreshFailureClear {
                generationInvalidatedByClear = pendingClear.invalidatedRefreshGeneration
                await pendingClear.wait()
                continue
            }

            nextRefreshID &+= 1
            let refreshID = nextRefreshID
            stagedLoadedSessions[refreshID] = StagedLoadedSession(
                token: token,
                refreshGeneration: generationInvalidatedByClear ?? refreshGeneration,
                storeSessionGeneration: storeSessionGeneration
            )
            return refreshID
        }
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()

        guard let refreshID = result.refreshID,
              let staged = stagedLoadedSessions.removeValue(forKey: refreshID) else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }

        await beforeUserCoreUpdateForTesting()
        guard staged.refreshGeneration == refreshGeneration else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        let didCommit = await userCore.updateTokenIfSessionGeneration(
            token: staged.token,
            expectedGeneration: staged.storeSessionGeneration
        )
        guard didCommit else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
    }

    func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
        guard let refreshID = result.refreshID else {
            return
        }
        stagedLoadedSessions.removeValue(forKey: refreshID)
    }

    func handleRefreshFailure() async {
        let pendingClear: PendingRefreshFailureClear
        if let currentPendingClear = pendingRefreshFailureClear {
            pendingClear = currentPendingClear
        } else {
            pendingClear = PendingRefreshFailureClear(invalidatedRefreshGeneration: refreshGeneration)
            pendingRefreshFailureClear = pendingClear
        }
        activeRefreshFailureClearCount += 1
        refreshGeneration &+= 1
        stagedLoadedSessions.removeAll()
        await userCore.clearSession()
        await beforeSetLoginVCForTesting()
        await userCore.setLoginVC()
        activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
        if activeRefreshFailureClearCount == 0, pendingRefreshFailureClear === pendingClear {
            pendingRefreshFailureClear = nil
            pendingClear.complete()
        }
    }
}
