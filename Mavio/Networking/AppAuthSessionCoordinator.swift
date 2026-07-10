import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork
@_spi(SessionEpochFencing) import MavioNetwork

enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

private struct StagedLoadedSession {
    let token: Token
    let scopeEpoch: NetworkSessionEpoch
    let refreshGeneration: UInt64
    let storeSessionGeneration: UInt64
    let failureReportGate: TokenRefreshFailureReportGate?
}

private final class PendingRefreshFailureClear: @unchecked Sendable {
    let sourceEpoch: NetworkSessionEpoch
    let transition: SessionEpochTransition
    let invalidatedRefreshGeneration: UInt64
    private let lock = NSLock()
    private var isCompleted = false
    private var didClearSession = false
    private var clearSessionGenerations: Set<UInt64> = []
    private var continuations: [UUID: CheckedContinuation<Bool, Error>] = [:]
    private var generationContinuations: [CheckedContinuation<Set<UInt64>, Never>] = []

    init(
        sourceEpoch: NetworkSessionEpoch,
        transition: SessionEpochTransition,
        invalidatedRefreshGeneration: UInt64
    ) {
        self.sourceEpoch = sourceEpoch
        self.transition = transition
        self.invalidatedRefreshGeneration = invalidatedRefreshGeneration
    }

    func wait() async throws -> Bool {
        let continuationID = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if isCompleted {
                    let didClearSession = didClearSession
                    lock.unlock()
                    continuation.resume(returning: didClearSession)
                    return
                }
                if Task.isCancelled {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                continuations[continuationID] = continuation
                lock.unlock()
            }
        } onCancel: {
            cancelWait(continuationID)
        }
    }

    private func cancelWait(_ continuationID: UUID) {
        lock.lock()
        let continuation = continuations.removeValue(forKey: continuationID)
        lock.unlock()
        continuation?.resume(throwing: CancellationError())
    }

    func complete(didClearSession: Bool) {
        lock.lock()
        guard !isCompleted else {
            lock.unlock()
            return
        }
        isCompleted = true
        self.didClearSession = didClearSession
        let pendingContinuations = Array(continuations.values)
        continuations.removeAll()
        lock.unlock()

        for continuation in pendingContinuations {
            continuation.resume(returning: didClearSession)
        }
    }

    func addClearSessionGeneration(_ generation: UInt64) {
        lock.lock()
        clearSessionGenerations.insert(generation)
        let pendingContinuations: [CheckedContinuation<Set<UInt64>, Never>]
        if clearSessionGenerations.isEmpty {
            pendingContinuations = []
        } else {
            pendingContinuations = generationContinuations
            generationContinuations.removeAll()
        }
        let generations = clearSessionGenerations
        lock.unlock()

        for continuation in pendingContinuations {
            continuation.resume(returning: generations)
        }
    }

    func waitForClearSessionGenerations() async -> Set<UInt64> {
        await withCheckedContinuation { continuation in
            lock.lock()
            if !clearSessionGenerations.isEmpty {
                let generations = clearSessionGenerations
                lock.unlock()
                continuation.resume(returning: generations)
                return
            }
            generationContinuations.append(continuation)
            lock.unlock()
        }
    }
}

private final class AppAuthSessionCoordinatorCallbackTarget: @unchecked Sendable {
    weak var coordinator: AppAuthSessionCoordinator?

    func makeRefreshCallbacks(scopeEpoch: NetworkSessionEpoch) -> MavioNetwork.AuthSessionRefreshCallbacks {
        MavioNetwork.AuthSessionRefreshCallbacks(
            currentAccessToken: { [weak self] in
                await self?.coordinator?.currentAccessToken(scopeEpoch: scopeEpoch)
            },
            isAccessTokenNearlyExpired: { [weak self] in
                await self?.coordinator?.isAccessTokenNearlyExpired(scopeEpoch: scopeEpoch) ?? true
            },
            loadRefreshedSession: { [weak self] in
                guard let coordinator = self?.coordinator else {
                    throw CancellationError()
                }
                return try await coordinator.loadRefreshedSession(scopeEpoch: scopeEpoch)
            },
            discardLoadedSession: { [weak self] result in
                await self?.coordinator?.discardLoadedSession(result, scopeEpoch: scopeEpoch)
            },
            commitRefreshedSession: { [weak self] result in
                guard let coordinator = self?.coordinator else {
                    throw CancellationError()
                }
                try await coordinator.commitRefreshedSession(result, scopeEpoch: scopeEpoch)
            },
            beginAuthorizedRefreshCommit: { [weak self] authorization in
                await self?.coordinator?.beginAuthorizedRefreshCommit(
                    authorization,
                    scopeEpoch: scopeEpoch
                ) ?? false
            },
            endAuthorizedRefreshCommit: { [weak self] authorization in
                await self?.coordinator?.endAuthorizedRefreshCommit(
                    authorization,
                    scopeEpoch: scopeEpoch
                )
            },
            handleRefreshFailure: { [weak self] in
                await self?.coordinator?.handleRefreshFailure(scopeEpoch: scopeEpoch)
            }
        )
    }
}

private final class AppAuthSessionCoordinatorLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private var closed = false

    var isClosed: Bool {
        lock.withLock {
            closed
        }
    }

    func close() -> Bool {
        lock.withLock {
            guard !closed else {
                return false
            }
            closed = true
            return true
        }
    }
}

actor AppAuthSessionCoordinator:
    MavioNetwork.AuthSessionRefreshing,
    MavioNetwork.AuthSessionAccessContextProviding,
    MavioNetwork.AuthSessionCurrentAccessTokenProviding,
    MavioNetwork.NetworkRequestEpochLeaseProviding,
    MavioNetwork.OwnedAuthSessionClosing {
    private let callbackTarget: AppAuthSessionCoordinatorCallbackTarget
    private let lifecycle = AppAuthSessionCoordinatorLifecycle()
    private let userCore: UserCore
    private let sessionEpochController: SessionEpochController
    private let refreshCoordinator: MavioNetwork.TokenRefreshCoordinator
    private let sessionInvalidationHandler: @Sendable () async -> Void
    private let closeOwnedResources: @Sendable () -> Void
    private let beforeRefreshFailureClearForTesting: @Sendable () async -> Void
    private let beforeExistingPendingRefreshFailureGenerationCaptureForTesting: @Sendable () async -> Void
    private let beforeNewRefreshFailureGenerationCaptureForTesting: @Sendable () async -> Void
    private let beforeRefreshFailureTransitionRetryForTesting: @Sendable () async -> Void
    private let beforeMissingCurrentTokenFailureReportForTesting: @Sendable () async -> Void
    private let beforeCurrentTokenContextSnapshotForTesting: @Sendable () async -> Void
    private let beforePendingRefreshFailureWaitForTesting: @Sendable () async -> Void
    private let beforeUserCoreUpdateForTesting: @Sendable () async -> Void
    private let afterSessionRetirementForTesting: @Sendable () async -> Void
    private let afterAuthSessionCommitUserCoreUpdateForTesting: @Sendable () async -> Void
    private let beforeSetLoginVCForTesting: @Sendable () async -> Void
    private let beforeSessionInvalidationHandlerForTesting: @Sendable () async -> Void
    private let refreshTokenLoader: @Sendable () async throws -> JwtDetail
    private var coordinatedSession: MavioNetwork.CoordinatedAuthSession?
    private var stagedLoadedSessions: [UInt64: StagedLoadedSession] = [:]
    private var refreshGeneration: UInt64 = 0
    private var nextRefreshID: UInt64 = 0
    private var pendingRefreshFailureClear: PendingRefreshFailureClear?
    private var activeRefreshFailureClearCount = 0
    private var activeRefreshFailureClearDidClearSession = false
    private var activeRefreshFailureClearSessionInvalidationGeneration: UInt64?
    private var activeRefreshFailureClearDidAttemptSessionInvalidation = false
    private var activeRefreshFailureClearShouldNotifySessionInvalidation = false
    private var activeCommitCount = 0
    private var authorizedCommitRefreshIDs: Set<UInt64> = []
    private var completedAuthorizedCommitRefreshIDs: Set<UInt64> = []
    private var ownedResourcesClosed = false
    private var scopeEpoch = NetworkSessionEpoch(rawValue: 0)
    private var pendingAuthSessionCommit: (generation: UInt64, epoch: NetworkSessionEpoch)?
    private var sessionTransitionInProgress = false
    private var sessionTransitionWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        userCore: UserCore = .shared,
        sessionInvalidationHandler: @escaping @Sendable () async -> Void = {},
        closeOwnedResources: @escaping @Sendable () -> Void = {},
        beforeRefreshFailureClearForTesting: @escaping @Sendable () async -> Void = {},
        beforeExistingPendingRefreshFailureGenerationCaptureForTesting: @escaping @Sendable () async -> Void = {},
        beforeNewRefreshFailureGenerationCaptureForTesting: @escaping @Sendable () async -> Void = {},
        beforeRefreshFailureTransitionRetryForTesting: @escaping @Sendable () async -> Void = {},
        beforeMissingCurrentTokenFailureReportForTesting: @escaping @Sendable () async -> Void = {},
        beforeCurrentTokenContextSnapshotForTesting: @escaping @Sendable () async -> Void = {},
        beforePendingRefreshFailureWaitForTesting: @escaping @Sendable () async -> Void = {},
        beforeUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        afterSessionRetirementForTesting: @escaping @Sendable () async -> Void = {},
        afterAuthSessionCommitUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        beforeSetLoginVCForTesting: @escaping @Sendable () async -> Void = {},
        beforeSessionInvalidationHandlerForTesting: @escaping @Sendable () async -> Void = {},
        refreshCoordinator: MavioNetwork.TokenRefreshCoordinator = MavioNetwork.TokenRefreshCoordinator(),
        refreshTokenLoader: @escaping @Sendable () async throws -> JwtDetail
    ) {
        let callbackTarget = AppAuthSessionCoordinatorCallbackTarget()
        self.callbackTarget = callbackTarget
        self.userCore = userCore
        self.sessionEpochController = SessionEpochController()
        self.refreshCoordinator = refreshCoordinator
        self.sessionInvalidationHandler = sessionInvalidationHandler
        self.closeOwnedResources = closeOwnedResources
        self.beforeRefreshFailureClearForTesting = beforeRefreshFailureClearForTesting
        self.beforeExistingPendingRefreshFailureGenerationCaptureForTesting =
            beforeExistingPendingRefreshFailureGenerationCaptureForTesting
        self.beforeNewRefreshFailureGenerationCaptureForTesting =
            beforeNewRefreshFailureGenerationCaptureForTesting
        self.beforeRefreshFailureTransitionRetryForTesting = beforeRefreshFailureTransitionRetryForTesting
        self.beforeMissingCurrentTokenFailureReportForTesting = beforeMissingCurrentTokenFailureReportForTesting
        self.beforeCurrentTokenContextSnapshotForTesting = beforeCurrentTokenContextSnapshotForTesting
        self.beforePendingRefreshFailureWaitForTesting = beforePendingRefreshFailureWaitForTesting
        self.beforeUserCoreUpdateForTesting = beforeUserCoreUpdateForTesting
        self.afterSessionRetirementForTesting = afterSessionRetirementForTesting
        self.afterAuthSessionCommitUserCoreUpdateForTesting = afterAuthSessionCommitUserCoreUpdateForTesting
        self.beforeSetLoginVCForTesting = beforeSetLoginVCForTesting
        self.beforeSessionInvalidationHandlerForTesting = beforeSessionInvalidationHandlerForTesting
        self.refreshTokenLoader = refreshTokenLoader
        self.coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: callbackTarget.makeRefreshCallbacks(scopeEpoch: NetworkSessionEpoch(rawValue: 0)),
            refreshCoordinator: refreshCoordinator
        )
        callbackTarget.coordinator = self
    }

    nonisolated func acquireNetworkRequestEpochLease() throws -> any NetworkRequestEpochLease {
        try sessionEpochController.acquireNetworkRequestEpochLease()
    }

    nonisolated func close() {
        guard lifecycle.close() else {
            return
        }
        sessionEpochController.close()
        Task {
            await closeAfterCloseRequest()
        }
    }

    private func closeAfterCloseRequest() {
        coordinatedSession?.close()
        if activeCommitCount == 0, authorizedCommitRefreshIDs.isEmpty {
            clearStagedLoadedSessions(except: [])
            closeOwnedResourcesIfNeeded()
        } else {
            clearStagedLoadedSessions(except: authorizedCommitRefreshIDs)
        }
    }

    private func closeOwnedResourcesIfNeeded() {
        guard !ownedResourcesClosed else {
            return
        }
        ownedResourcesClosed = true
        closeOwnedResources()
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await accessTokenContext(policy: policy).token
    }

    func accessTokenContext(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext {
        try ensureOpen()
        guard let coordinatedSession else {
            throw CancellationError()
        }
        let context = try await coordinatedSession.accessTokenContext(policy: policy)
        try ensureOpen(allowingCompletedAuthorizedCommit: context.token)
        return try await revalidateAccessContextBeforeReturning(context, policy: policy)
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        try ensureOpen()
        guard let coordinatedSession else {
            throw CancellationError()
        }
        let context = try await coordinatedSession.currentAccessTokenContext()
        return try await revalidateAccessContextBeforeReturning(context, policy: nil)
    }

    private func revalidateAccessContextBeforeReturning(
        _ context: AuthSessionAccessContext,
        policy: AuthTokenRefreshPolicy?
    ) async throws -> AuthSessionAccessContext {
        switch context.token {
        case .refreshed:
            try ensureOpen(allowingCompletedAuthorizedCommit: context.token)
            return try await revalidateCurrentAccessContextBeforeReturning(context, policy: policy)
        case .current:
            return try await revalidateCurrentAccessContextBeforeReturning(context, policy: policy)
        }
    }

    private func revalidateCurrentAccessContextBeforeReturning(
        _ context: AuthSessionAccessContext,
        policy: AuthTokenRefreshPolicy?
    ) async throws -> AuthSessionAccessContext {
        try ensureOpen(allowingCompletedAuthorizedCommit: context.token)
        guard !context.accessToken.isEmpty else {
            return try await handleMissingCurrentTokenContext(context)
        }
        await beforeCurrentTokenContextSnapshotForTesting()
        try ensureOpen(allowingCompletedAuthorizedCommit: context.token)
        let snapshot = await userCore.currentTokenSnapshot()
        try ensureOpen(allowingCompletedAuthorizedCommit: context.token)
        if snapshot.loginRequired {
            throw NetworkError.invalidRequest(
                reason: "Protected Mavio endpoints require a current access token."
            )
        }
        guard let currentToken = snapshot.token?.token, !currentToken.isEmpty else {
            return try await handleMissingCurrentTokenContext(context, snapshot: snapshot)
        }
        guard currentToken == context.accessToken else {
            if policy == .reuseIfValid, snapshot.token?.nearlyExpired() ?? true {
                return try await refreshAfterExpiredReplacementToken(currentToken)
            }
            return currentAccessContext(token: currentToken, sessionGeneration: snapshot.sessionGeneration)
        }
        return bindingCurrentAccessContext(context, sessionGeneration: snapshot.sessionGeneration)
    }

    private func refreshAfterExpiredReplacementToken(_ currentToken: String) async throws -> AuthSessionAccessContext {
        guard let coordinatedSession else {
            throw CancellationError()
        }
        do {
            let refreshedContext = try await coordinatedSession.accessTokenContext(policy: .forceRefresh)
            try ensureOpen(allowingCompletedAuthorizedCommit: refreshedContext.token)
            return try await revalidateAccessContextBeforeReturning(refreshedContext, policy: .forceRefresh)
        } catch let error as TokenRefreshFlightError {
            throw AuthSessionReuseRefreshFailure(currentAccessToken: currentToken, refreshError: error)
        }
    }

    private func handleMissingCurrentTokenContext(
        _ context: AuthSessionAccessContext,
        snapshot existingSnapshot: CurrentTokenSnapshot? = nil
    ) async throws -> AuthSessionAccessContext {
        let snapshot: CurrentTokenSnapshot
        if let existingSnapshot {
            snapshot = existingSnapshot
        } else {
            snapshot = await userCore.currentTokenSnapshot()
            try ensureOpen()
        }
        if snapshot.loginRequired {
            throw NetworkError.invalidRequest(
                reason: "Protected Mavio endpoints require a current access token."
            )
        }
        if let token = snapshot.token?.token, !token.isEmpty {
            return currentAccessContext(token: token, sessionGeneration: snapshot.sessionGeneration)
        }
        let failureReportGate = context.failureReportGate ?? TokenRefreshFailureReportGate()
        failureReportGate.bindSessionIfUnset(
            epoch: scopeEpoch.rawValue,
            generation: snapshot.sessionGeneration
        )
        await beforeMissingCurrentTokenFailureReportForTesting()
        try Task.checkCancellation()
        try ensureOpen()
        await handleRefreshFailure(failureReportGate: failureReportGate)
        try ensureOpen()
        throw NetworkError.invalidRequest(
            reason: "Protected Mavio endpoints require a current access token."
        )
    }

    private func bindingCurrentAccessContext(
        _ context: AuthSessionAccessContext,
        sessionGeneration: UInt64
    ) -> AuthSessionAccessContext {
        let failureReportGate = context.failureReportGate ?? TokenRefreshFailureReportGate()
        failureReportGate.bindSessionIfUnset(epoch: scopeEpoch.rawValue, generation: sessionGeneration)
        return AuthSessionAccessContext(
            token: context.token,
            failureReportGate: failureReportGate
        )
    }

    private func currentAccessContext(
        token: String,
        sessionGeneration: UInt64
    ) -> AuthSessionAccessContext {
        let failureReportGate = TokenRefreshFailureReportGate()
        failureReportGate.bindSessionIfUnset(epoch: scopeEpoch.rawValue, generation: sessionGeneration)
        return AuthSessionAccessContext(
            token: .current(token),
            failureReportGate: failureReportGate
        )
    }

    fileprivate func currentAccessToken(scopeEpoch capturedEpoch: NetworkSessionEpoch) async -> String? {
        guard !lifecycle.isClosed, isCurrentScope(capturedEpoch) else {
            return nil
        }
        let snapshot = await userCore.currentTokenSnapshot()
        guard !lifecycle.isClosed, isCurrentScope(capturedEpoch) else {
            return nil
        }
        guard !snapshot.loginRequired else {
            return nil
        }
        return snapshot.token?.token
    }

    fileprivate func isAccessTokenNearlyExpired(scopeEpoch capturedEpoch: NetworkSessionEpoch) async -> Bool {
        guard !lifecycle.isClosed, isCurrentScope(capturedEpoch) else {
            return true
        }
        let nearlyExpired = await userCore.isTokenNearlyExpired()
        return !lifecycle.isClosed && isCurrentScope(capturedEpoch) ? nearlyExpired : true
    }

    func beginAuthSessionCommit() async -> UInt64 {
        await acquireSessionTransition()
        defer { releaseSessionTransition() }
        await waitForPendingRefreshFailureClear()
        return await retireCurrentSessionAndOpenNextEpoch(recordPendingAuthSessionCommit: true).sessionGeneration
    }

    func retireSessionForSignOut() async -> RetiredSessionAuthorization {
        await acquireSessionTransition()
        defer { releaseSessionTransition() }
        let retiredSession = await retireCurrentSessionAndOpenNextEpoch(
            recordPendingAuthSessionCommit: false
        )
        return RetiredSessionAuthorization(token: retiredSession.token?.token)
    }

    private func retireCurrentSessionAndOpenNextEpoch(
        recordPendingAuthSessionCommit: Bool
    ) async -> RetiredUserSession {
        let transition = sessionEpochController.beginTransition(ifOpen: scopeEpoch)
        pendingAuthSessionCommit = nil
        await beforeUserCoreUpdateForTesting()
        let retiredSession = await userCore.retireSession()
        await afterSessionRetirementForTesting()
        coordinatedSession?.close()
        refreshGeneration &+= 1
        clearStagedLoadedSessions(except: [])
        guard let transition, !lifecycle.isClosed else {
            return retiredSession
        }
        coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: callbackTarget.makeRefreshCallbacks(scopeEpoch: transition.epoch),
            refreshCoordinator: refreshCoordinator
        )
        scopeEpoch = transition.epoch
        guard sessionEpochController.open(transition) else {
            coordinatedSession?.close()
            coordinatedSession = nil
            return retiredSession
        }
        if recordPendingAuthSessionCommit {
            pendingAuthSessionCommit = (retiredSession.sessionGeneration, transition.epoch)
        }
        return retiredSession
    }

    private func waitForPendingRefreshFailureClear() async {
        while let pendingClear = pendingRefreshFailureClear {
            let waiter = Task {
                try? await pendingClear.wait()
            }
            _ = await waiter.value
        }
    }

    private func acquireSessionTransition() async {
        guard sessionTransitionInProgress else {
            sessionTransitionInProgress = true
            return
        }
        await withCheckedContinuation { continuation in
            sessionTransitionWaiters.append(continuation)
        }
    }

    private func tryAcquireSessionTransition() -> Bool {
        guard !sessionTransitionInProgress else {
            return false
        }
        sessionTransitionInProgress = true
        return true
    }

    private func releaseSessionTransition() {
        guard !sessionTransitionWaiters.isEmpty else {
            sessionTransitionInProgress = false
            return
        }
        sessionTransitionWaiters.removeFirst().resume()
    }

    func commitAuthSession(_ jwt: JwtDetail, expectedSessionGeneration: UInt64) async -> Bool {
        guard let pendingAuthSessionCommit,
              pendingAuthSessionCommit.generation == expectedSessionGeneration,
              pendingAuthSessionCommit.epoch == scopeEpoch else {
            return false
        }
        let didCommit = await userCore.updateTokenIfSessionGeneration(
            token: Token(token: jwt.token, expiresAt: jwt.expiresAtDate),
            expectedGeneration: expectedSessionGeneration
        )
        await afterAuthSessionCommitUserCoreUpdateForTesting()
        if didCommit,
           let currentPendingAuthSessionCommit = self.pendingAuthSessionCommit,
           currentPendingAuthSessionCommit.generation == pendingAuthSessionCommit.generation,
           currentPendingAuthSessionCommit.epoch == pendingAuthSessionCommit.epoch {
            self.pendingAuthSessionCommit = nil
        }
        return didCommit
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        try await loadRefreshedSessionFollowingTransitions(
            failureReportGate: TokenRefreshFailureReportGate.current
        )
    }

    func loadRefreshedSession(failureReportGate: TokenRefreshFailureReportGate?) async throws -> AuthSessionRefreshResult {
        try await loadRefreshedSessionFollowingTransitions(failureReportGate: failureReportGate)
    }

    fileprivate func loadRefreshedSession(scopeEpoch capturedEpoch: NetworkSessionEpoch) async throws -> AuthSessionRefreshResult {
        try await loadRefreshedSession(
            failureReportGate: TokenRefreshFailureReportGate.current,
            scopeEpoch: capturedEpoch
        )
    }

    private func loadRefreshedSessionFollowingTransitions(
        failureReportGate: TokenRefreshFailureReportGate?
    ) async throws -> AuthSessionRefreshResult {
        try ensureOpen()
        try Task.checkCancellation()
        var invalidatedRefreshGeneration = try await awaitRefreshFailureClearIfNeeded()
        try ensureOpen()
        try Task.checkCancellation()
        let loadEpoch = scopeEpoch
        try ensureCurrentScope(loadEpoch)
        let storeSessionGeneration = await userCore.sessionGeneration()
        try ensureCurrentScope(loadEpoch)
        failureReportGate?.bindSessionIfUnset(
            epoch: loadEpoch.rawValue,
            generation: storeSessionGeneration
        )
        let jwt = try await refreshTokenLoader()
        invalidatedRefreshGeneration = try await awaitRefreshFailureClearIfNeeded() ?? invalidatedRefreshGeneration
        try ensureCurrentScope(loadEpoch)
        let token = Token(token: jwt.token, expiresAt: jwt.expiresAtDate)
        try Task.checkCancellation()
        await acquireSessionTransition()
        defer { releaseSessionTransition() }
        try ensureCurrentScope(loadEpoch)
        let refreshID = try await stageLoadedSession(
            token,
            scopeEpoch: loadEpoch,
            storeSessionGeneration: storeSessionGeneration,
            failureReportGate: failureReportGate,
            invalidatedRefreshGeneration: invalidatedRefreshGeneration
        )
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    private func loadRefreshedSession(
        failureReportGate: TokenRefreshFailureReportGate?,
        scopeEpoch capturedEpoch: NetworkSessionEpoch
    ) async throws -> AuthSessionRefreshResult {
        try ensureCurrentScope(capturedEpoch)
        try Task.checkCancellation()
        var invalidatedRefreshGeneration = try await awaitRefreshFailureClearIfNeeded()
        try ensureCurrentScope(capturedEpoch)
        try Task.checkCancellation()
        let storeSessionGeneration = await userCore.sessionGeneration()
        try ensureCurrentScope(capturedEpoch)
        failureReportGate?.bindSessionIfUnset(
            epoch: capturedEpoch.rawValue,
            generation: storeSessionGeneration
        )
        let jwt = try await refreshTokenLoader()
        invalidatedRefreshGeneration = try await awaitRefreshFailureClearIfNeeded() ?? invalidatedRefreshGeneration
        try ensureCurrentScope(capturedEpoch)
        let token = Token(token: jwt.token, expiresAt: jwt.expiresAtDate)
        try Task.checkCancellation()
        let refreshID = try await stageLoadedSession(
            token,
            scopeEpoch: capturedEpoch,
            storeSessionGeneration: storeSessionGeneration,
            failureReportGate: failureReportGate,
            invalidatedRefreshGeneration: invalidatedRefreshGeneration
        )
        return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
    }

    private func ensureOpen() throws {
        if lifecycle.isClosed {
            throw CancellationError()
        }
    }

    private func isCurrentScope(_ capturedEpoch: NetworkSessionEpoch) -> Bool {
        capturedEpoch == scopeEpoch
            && sessionEpochController.isOpen(epoch: capturedEpoch)
    }

    private func ensureCurrentScope(_ capturedEpoch: NetworkSessionEpoch) throws {
        guard !lifecycle.isClosed, isCurrentScope(capturedEpoch) else {
            throw CancellationError()
        }
    }

    private func ensureOpen(allowingCompletedAuthorizedCommit token: AuthSessionAccessToken) throws {
        guard lifecycle.isClosed else {
            return
        }
        guard case .refreshed(let result) = token,
              let refreshID = result.refreshID,
              completedAuthorizedCommitRefreshIDs.contains(refreshID) else {
            throw CancellationError()
        }
    }

    private func awaitRefreshFailureClearIfNeeded() async throws -> UInt64? {
        var invalidatedRefreshGeneration: UInt64?
        while let pendingClear = pendingRefreshFailureClear {
            await beforePendingRefreshFailureWaitForTesting()
            if try await pendingClear.wait() {
                invalidatedRefreshGeneration = pendingClear.invalidatedRefreshGeneration
            }
        }
        return invalidatedRefreshGeneration
    }

    private func stageLoadedSession(
        _ token: Token,
        scopeEpoch capturedEpoch: NetworkSessionEpoch,
        storeSessionGeneration: UInt64,
        failureReportGate: TokenRefreshFailureReportGate?,
        invalidatedRefreshGeneration: UInt64?
    ) async throws -> UInt64 {
        var generationInvalidatedByClear = invalidatedRefreshGeneration
        while true {
            try Task.checkCancellation()
            try ensureCurrentScope(capturedEpoch)
            if let pendingClear = pendingRefreshFailureClear {
                if try await pendingClear.wait() {
                    generationInvalidatedByClear = pendingClear.invalidatedRefreshGeneration
                }
                continue
            }

            nextRefreshID &+= 1
            let refreshID = nextRefreshID
            stagedLoadedSessions[refreshID] = StagedLoadedSession(
                token: token,
                scopeEpoch: capturedEpoch,
                refreshGeneration: generationInvalidatedByClear ?? refreshGeneration,
                storeSessionGeneration: storeSessionGeneration,
                failureReportGate: failureReportGate
            )
            return refreshID
        }
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try await commitRefreshedSession(result, scopeEpoch: scopeEpoch)
    }

    fileprivate func commitRefreshedSession(
        _ result: AuthSessionRefreshResult,
        scopeEpoch capturedEpoch: NetworkSessionEpoch
    ) async throws {
        try Task.checkCancellation()
        guard isCurrentOrClosedScope(capturedEpoch) else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        if lifecycle.isClosed, !isAuthorizedRefreshCommit(result) {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        activeCommitCount += 1
        defer {
            activeCommitCount = max(0, activeCommitCount - 1)
            if lifecycle.isClosed, activeCommitCount == 0, authorizedCommitRefreshIDs.isEmpty {
                clearStagedLoadedSessions(except: [])
                closeOwnedResourcesIfNeeded()
            }
        }

        guard let refreshID = result.refreshID,
              let staged = stagedLoadedSessions.removeValue(forKey: refreshID) else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }

        await beforeUserCoreUpdateForTesting()
        guard isCurrentOrClosedScope(capturedEpoch),
              staged.scopeEpoch == capturedEpoch,
              staged.refreshGeneration == refreshGeneration else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        let didCommit = await userCore.updateTokenIfSessionGeneration(
            token: staged.token,
            expectedGeneration: staged.storeSessionGeneration
        )
        guard didCommit else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        if let failureReportGate = staged.failureReportGate {
            failureReportGate.updateSession(
                epoch: capturedEpoch.rawValue,
                generation: await userCore.sessionGeneration()
            )
        }
    }

    private func isCurrentOrClosedScope(_ capturedEpoch: NetworkSessionEpoch) -> Bool {
        capturedEpoch == scopeEpoch && (
            sessionEpochController.isOpen(epoch: capturedEpoch) || lifecycle.isClosed
        )
    }

    func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
        discardLoadedSession(result, scopeEpoch: scopeEpoch)
    }

    fileprivate func discardLoadedSession(
        _ result: AuthSessionRefreshResult,
        scopeEpoch capturedEpoch: NetworkSessionEpoch
    ) {
        guard let refreshID = result.refreshID else {
            return
        }
        guard stagedLoadedSessions[refreshID]?.scopeEpoch == capturedEpoch else {
            return
        }
        stagedLoadedSessions.removeValue(forKey: refreshID)?.failureReportGate?.invalidateSessionBinding()
    }

    func handleRefreshFailure() async {
        await handleRefreshFailure(failureReportGate: nil)
    }

    fileprivate func handleRefreshFailure(scopeEpoch capturedEpoch: NetworkSessionEpoch) async {
        guard let failureReportGate = TokenRefreshFailureReportGate.current else {
            return
        }
        await runRefreshFailureCleanup(
            failureReportGate: failureReportGate,
            requiredEpoch: capturedEpoch
        )
    }

    fileprivate func beginAuthorizedRefreshCommit(
        _ authorization: TokenRefreshCommitAuthorization,
        scopeEpoch capturedEpoch: NetworkSessionEpoch
    ) -> Bool {
        guard let refreshID = authorization.refreshID else {
            return false
        }
        guard !lifecycle.isClosed,
              isCurrentScope(capturedEpoch),
              stagedLoadedSessions[refreshID]?.scopeEpoch == capturedEpoch else {
            return false
        }
        authorizedCommitRefreshIDs.insert(refreshID)
        return true
    }

    fileprivate func endAuthorizedRefreshCommit(
        _ authorization: TokenRefreshCommitAuthorization,
        scopeEpoch capturedEpoch: NetworkSessionEpoch
    ) {
        guard let refreshID = authorization.refreshID else {
            return
        }
        if lifecycle.isClosed || capturedEpoch != scopeEpoch {
            completedAuthorizedCommitRefreshIDs.insert(refreshID)
        }
        authorizedCommitRefreshIDs.remove(refreshID)
        if lifecycle.isClosed, activeCommitCount == 0, authorizedCommitRefreshIDs.isEmpty {
            clearStagedLoadedSessions(except: [])
            closeOwnedResourcesIfNeeded()
        }
    }

    private func isAuthorizedRefreshCommit(_ result: AuthSessionRefreshResult) -> Bool {
        guard let refreshID = result.refreshID,
              authorizedCommitRefreshIDs.contains(refreshID),
              TokenRefreshCommitAuthorization.current?.authorizes(result) == true else {
            return false
        }
        return true
    }
}

@_spi(AuthSessionRefreshLoading)
extension AppAuthSessionCoordinator: AuthSessionRefreshFailureContextHandling {
    func handleRefreshFailure(failureReportGate: TokenRefreshFailureReportGate?) async {
        await runRefreshFailureCleanup(
            failureReportGate: failureReportGate,
            requiredEpoch: nil
        )
    }

    private func runRefreshFailureCleanup(
        failureReportGate: TokenRefreshFailureReportGate?,
        requiredEpoch: NetworkSessionEpoch?
    ) async {
        var ownsSessionTransition = tryAcquireSessionTransition()
        if !ownsSessionTransition, pendingRefreshFailureClear == nil {
            await beforeRefreshFailureTransitionRetryForTesting()
            await acquireSessionTransition()
            ownsSessionTransition = true
        }
        let cleanup = Task {
            await self.handleRefreshFailureDuringSession(
                failureReportGate: failureReportGate,
                requiredEpoch: requiredEpoch,
                mayBeginTransition: ownsSessionTransition
            )
        }
        let shouldNotifySessionInvalidation = await cleanup.value
        if ownsSessionTransition {
            releaseSessionTransition()
        }
        guard shouldNotifySessionInvalidation else {
            return
        }
        if Task.isCancelled {
            let notification = Task {
                await self.notifySessionInvalidationIfOpen()
            }
            await notification.value
            return
        }
        await notifySessionInvalidationIfOpen()
    }

    private func handleRefreshFailureDuringSession(
        failureReportGate: TokenRefreshFailureReportGate?,
        requiredEpoch: NetworkSessionEpoch?,
        mayBeginTransition: Bool
    ) async -> Bool {
        guard !lifecycle.isClosed else {
            return false
        }
        let terminalEpoch = requiredEpoch ?? scopeEpoch
        if let currentPendingClear = pendingRefreshFailureClear {
            guard requiredEpoch == nil,
                  currentPendingClear.sourceEpoch == terminalEpoch else {
                return false
            }
            if failureReportGate == nil {
                activeRefreshFailureClearCount += 1
                refreshGeneration &+= 1
                clearStagedLoadedSessions(except: [])
                await beforeExistingPendingRefreshFailureGenerationCaptureForTesting()
                let snapshot = await userCore.currentTokenSnapshot()
                guard pendingRefreshFailureClear === currentPendingClear,
                      !snapshot.loginRequired || snapshot.token != nil else {
                    return await finishRefreshFailureParticipation(currentPendingClear)
                }
                currentPendingClear.addClearSessionGeneration(snapshot.sessionGeneration)
                return await performRefreshFailureClear(currentPendingClear)
            }
            await beforeExistingPendingRefreshFailureGenerationCaptureForTesting()
            let snapshot = await userCore.currentTokenSnapshot()
            guard pendingRefreshFailureClear === currentPendingClear,
                  !snapshot.loginRequired || snapshot.token != nil,
                  consumesFailureBindingIfValid(
                    failureReportGate,
                    epoch: terminalEpoch,
                    generation: snapshot.sessionGeneration
                  ) else {
                return false
            }
            activeRefreshFailureClearCount += 1
            refreshGeneration &+= 1
            clearStagedLoadedSessions(except: [])
            currentPendingClear.addClearSessionGeneration(snapshot.sessionGeneration)
            return await performRefreshFailureClear(currentPendingClear)
        }

        guard mayBeginTransition,
              terminalEpoch == scopeEpoch,
              sessionEpochController.isOpen(epoch: terminalEpoch) else {
            return false
        }
        await beforeNewRefreshFailureGenerationCaptureForTesting()
        let snapshot = await userCore.currentTokenSnapshot()
        guard !snapshot.loginRequired || snapshot.token != nil,
              consumesFailureBindingIfValid(
                failureReportGate,
                epoch: terminalEpoch,
                generation: snapshot.sessionGeneration
              ),
              let sessionTransition = sessionEpochController.beginTransition(ifOpen: terminalEpoch) else {
            return false
        }
        let pendingClear = PendingRefreshFailureClear(
            sourceEpoch: terminalEpoch,
            transition: sessionTransition,
            invalidatedRefreshGeneration: refreshGeneration
        )
        pendingRefreshFailureClear = pendingClear
        activeRefreshFailureClearCount += 1
        refreshGeneration &+= 1
        clearStagedLoadedSessions(except: [])
        pendingClear.addClearSessionGeneration(snapshot.sessionGeneration)
        return await performRefreshFailureClear(pendingClear)
    }

    private func consumesFailureBindingIfValid(
        _ failureReportGate: TokenRefreshFailureReportGate?,
        epoch: NetworkSessionEpoch,
        generation: UInt64
    ) -> Bool {
        guard let failureReportGate else {
            return true
        }
        return failureReportGate.consumeSessionBindingIfMatches(
            epoch: epoch.rawValue,
            generation: generation
        )
    }

    private func performRefreshFailureClear(_ pendingClear: PendingRefreshFailureClear) async -> Bool {
        let clearSessionGenerations = await pendingClear.waitForClearSessionGenerations()
        await beforeRefreshFailureClearForTesting()
        guard !lifecycle.isClosed else {
            activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
            if activeRefreshFailureClearCount == 0, pendingRefreshFailureClear === pendingClear {
                pendingRefreshFailureClear = nil
                activeRefreshFailureClearDidClearSession = false
                activeRefreshFailureClearSessionInvalidationGeneration = nil
                activeRefreshFailureClearDidAttemptSessionInvalidation = false
                activeRefreshFailureClearShouldNotifySessionInvalidation = false
                pendingClear.complete(didClearSession: false)
            }
            return false
        }
        var didClearSession = false
        var sessionInvalidationGeneration: UInt64?
        for clearSessionGeneration in clearSessionGenerations {
            if let clearedGeneration = await userCore.clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(clearSessionGeneration) {
                didClearSession = true
                sessionInvalidationGeneration = clearedGeneration
            }
        }
        if didClearSession {
            activeRefreshFailureClearDidClearSession = true
            activeRefreshFailureClearSessionInvalidationGeneration = sessionInvalidationGeneration
        }
        return await finishRefreshFailureParticipation(pendingClear)
    }

    private func finishRefreshFailureParticipation(_ pendingClear: PendingRefreshFailureClear) async -> Bool {
        guard let completion = await completeRefreshFailureClearIfNeeded(pendingClear) else {
            return false
        }
        rotateRefreshScopeAndOpen(pendingClear.transition)
        if pendingRefreshFailureClear === pendingClear {
            pendingRefreshFailureClear = nil
        }
        pendingClear.complete(didClearSession: completion.didClearSession)
        return completion.shouldNotifySessionInvalidation
    }

    private func rotateRefreshScopeAndOpen(_ transition: SessionEpochTransition) {
        pendingAuthSessionCommit = nil
        coordinatedSession?.close()
        coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: callbackTarget.makeRefreshCallbacks(scopeEpoch: transition.epoch),
            refreshCoordinator: refreshCoordinator
        )
        scopeEpoch = transition.epoch
        _ = sessionEpochController.open(transition)
    }

    private func notifySessionInvalidationIfOpen() async {
        await beforeSessionInvalidationHandlerForTesting()
        guard !lifecycle.isClosed else {
            return
        }
        await sessionInvalidationHandler()
    }

    private func completeRefreshFailureClearIfNeeded(
        _ pendingClear: PendingRefreshFailureClear
    ) async -> (didClearSession: Bool, shouldNotifySessionInvalidation: Bool)? {
        guard pendingRefreshFailureClear === pendingClear else {
            activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
            return nil
        }

        let shouldAttemptSessionInvalidation = activeRefreshFailureClearCount == 1
            && activeRefreshFailureClearDidClearSession
            && !activeRefreshFailureClearDidAttemptSessionInvalidation
            && !lifecycle.isClosed
        if shouldAttemptSessionInvalidation {
            var shouldEmitSessionInvalidation = true
            if shouldEmitSessionInvalidation {
                await beforeSetLoginVCForTesting()
                if lifecycle.isClosed {
                    shouldEmitSessionInvalidation = false
                }
            }
            if shouldEmitSessionInvalidation {
                if let sessionInvalidationGeneration = activeRefreshFailureClearSessionInvalidationGeneration,
                   await userCore.sessionRequiresLoginIfSessionGeneration(sessionInvalidationGeneration) {
                    activeRefreshFailureClearDidAttemptSessionInvalidation = true
                } else {
                    shouldEmitSessionInvalidation = false
                }
            }
            if shouldEmitSessionInvalidation {
                activeRefreshFailureClearShouldNotifySessionInvalidation = true
            }
        }

        activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
        if activeRefreshFailureClearCount == 0, pendingRefreshFailureClear === pendingClear {
            let clearDidMutateSession = activeRefreshFailureClearDidClearSession
            let shouldNotifySessionInvalidation = activeRefreshFailureClearShouldNotifySessionInvalidation
            activeRefreshFailureClearDidClearSession = false
            activeRefreshFailureClearSessionInvalidationGeneration = nil
            activeRefreshFailureClearDidAttemptSessionInvalidation = false
            activeRefreshFailureClearShouldNotifySessionInvalidation = false
            return (clearDidMutateSession, shouldNotifySessionInvalidation)
        }
        return nil
    }

    private func clearStagedLoadedSessions(except preservedRefreshIDs: Set<UInt64>) {
        let stagedSessions = stagedLoadedSessions.filter { !preservedRefreshIDs.contains($0.key) }.values
        stagedLoadedSessions = stagedLoadedSessions.filter { preservedRefreshIDs.contains($0.key) }
        stagedSessions.forEach { staged in
            staged.failureReportGate?.invalidateSessionBinding()
        }
    }
}
