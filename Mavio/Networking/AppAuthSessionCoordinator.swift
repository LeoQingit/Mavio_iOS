import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork
@_spi(SessionEpochFencing) import MavioNetwork

enum AppAuthSessionCoordinatorError: Error, Equatable {
    case staleRefreshCommit
}

struct LogoutRetirementResult: Sendable {
    let authorization: RetiredSessionAuthorization
    let accountLifecycleGeneration: UInt64
}

private struct StagedLoadedSession {
    let token: Token
    let scopeEpoch: NetworkSessionEpoch
    let refreshGeneration: UInt64
    let storeSessionGeneration: UInt64
    let failureReportGate: TokenRefreshFailureReportGate?
}

private final class MissingTokenCleanupAdmissionGate: @unchecked Sendable {
    private enum State: Equatable {
        case pending
        case admitted
        case cancelled
    }

    private let lock = NSLock()
    private var state = State.pending

    func cancelIfPending() -> Bool {
        lock.withLock {
            switch state {
            case .pending:
                state = .cancelled
                return true
            case .cancelled:
                return true
            case .admitted:
                return false
            }
        }
    }

    func admitIfActive() -> Bool {
        lock.withLock {
            guard state == .pending else {
                return false
            }
            state = .admitted
            return true
        }
    }
}

private final class RefreshFailureCleanupCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Bool?
    private var continuations: [UUID: CheckedContinuation<Bool, Never>] = [:]

    func wait(
        returnIfCancelled: @escaping @Sendable () -> Bool
    ) async -> Bool {
        let continuationID = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if let result {
                    lock.unlock()
                    continuation.resume(returning: result)
                    return
                }
                if Task.isCancelled, returnIfCancelled() {
                    lock.unlock()
                    continuation.resume(returning: false)
                    return
                }
                continuations[continuationID] = continuation
                lock.unlock()
            }
        } onCancel: {
            if returnIfCancelled() {
                cancelWait(continuationID)
            }
        }
    }

    func complete(_ result: Bool) {
        lock.lock()
        guard self.result == nil else {
            lock.unlock()
            return
        }
        self.result = result
        let pendingContinuations = Array(continuations.values)
        continuations.removeAll()
        lock.unlock()

        pendingContinuations.forEach { $0.resume(returning: result) }
    }

    private func cancelWait(_ continuationID: UUID) {
        lock.lock()
        let continuation = continuations.removeValue(forKey: continuationID)
        lock.unlock()
        continuation?.resume(returning: false)
    }
}

private final class PendingRefreshFailureClear: @unchecked Sendable {
    let sourceEpoch: NetworkSessionEpoch
    let transition: SessionEpochTransition
    let invalidatedRefreshGeneration: UInt64
    let credentialRetirementFailureCapture: CredentialRetirementFailureCapture?
    private let lock = NSLock()
    private var isCompleted = false
    private var didClearSession = false
    private var clearSessionGenerations: [UInt64: Bool] = [:]
    private var continuations: [UUID: CheckedContinuation<Bool, Error>] = [:]
    private var aggregateContinuations: [CheckedContinuation<Bool, Never>] = []
    private var generationContinuations: [CheckedContinuation<Set<UInt64>, Never>] = []

    init(
        sourceEpoch: NetworkSessionEpoch,
        transition: SessionEpochTransition,
        invalidatedRefreshGeneration: UInt64,
        credentialRetirementFailureCapture: CredentialRetirementFailureCapture? = nil
    ) {
        self.sourceEpoch = sourceEpoch
        self.transition = transition
        self.invalidatedRefreshGeneration = invalidatedRefreshGeneration
        self.credentialRetirementFailureCapture = credentialRetirementFailureCapture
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
        let pendingAggregateContinuations = aggregateContinuations
        aggregateContinuations.removeAll()
        lock.unlock()

        for continuation in pendingContinuations {
            continuation.resume(returning: didClearSession)
        }
        for continuation in pendingAggregateContinuations {
            continuation.resume(returning: didClearSession)
        }
    }

    func waitForAggregateCompletion() async -> Bool {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isCompleted {
                let didClearSession = didClearSession
                lock.unlock()
                continuation.resume(returning: didClearSession)
                return
            }
            aggregateContinuations.append(continuation)
            lock.unlock()
        }
    }

    func addClearSessionGeneration(
        _ generation: UInt64,
        terminalAdmitted: Bool
    ) {
        lock.lock()
        clearSessionGenerations[generation] =
            (clearSessionGenerations[generation] ?? false) || terminalAdmitted
        let pendingContinuations: [CheckedContinuation<Set<UInt64>, Never>]
        if clearSessionGenerations.isEmpty {
            pendingContinuations = []
        } else {
            pendingContinuations = generationContinuations
            generationContinuations.removeAll()
        }
        let generations = Set(clearSessionGenerations.keys)
        lock.unlock()

        for continuation in pendingContinuations {
            continuation.resume(returning: generations)
        }
    }

    func waitForClearSessionGenerations() async -> Set<UInt64> {
        await withCheckedContinuation { continuation in
            lock.lock()
            if !clearSessionGenerations.isEmpty {
                let generations = Set(clearSessionGenerations.keys)
                lock.unlock()
                continuation.resume(returning: generations)
                return
            }
            generationContinuations.append(continuation)
            lock.unlock()
        }
    }

    func sessionWrites() -> [UInt64: Bool] {
        lock.withLock {
            clearSessionGenerations
        }
    }
}

private final class CredentialRetirementFailureCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var storedError: AccountCredentialStoreError?

    var error: AccountCredentialStoreError? {
        lock.withLock { storedError }
    }

    func record(_ error: AccountCredentialStoreError) {
        lock.withLock {
            if storedError == nil {
                storedError = error
            }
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

final class AppAuthSessionCommitAuthorization: @unchecked Sendable {
    fileprivate let id = UUID()
    private let lifecycle: AppAuthSessionCoordinatorLifecycle
    private let callerCancellationLock = NSLock()
    private var rejectedForCallerCancellation = false

    fileprivate init(lifecycle: AppAuthSessionCoordinatorLifecycle) {
        self.lifecycle = lifecycle
    }

    func enterWriteBoundary() -> Bool {
        lifecycle.enterCommitWriteBoundary(id: id)
    }

    func enterLoginCommitWriteBoundary() -> Bool {
        guard !Task.isCancelled else {
            callerCancellationLock.withLock {
                rejectedForCallerCancellation = true
            }
            revoke()
            return false
        }
        return enterWriteBoundary()
    }

    var wasRejectedForCallerCancellation: Bool {
        callerCancellationLock.withLock {
            rejectedForCallerCancellation
        }
    }

    var hasEnteredWriteBoundary: Bool {
        lifecycle.hasEnteredCommitWriteBoundary(id: id)
    }

    func revoke() {
        lifecycle.revokeCommit(id: id)
    }

    func finish() {
        lifecycle.finishCommit(id: id)
    }
}

private final class AppAuthSessionCoordinatorLifecycle: @unchecked Sendable {
    private enum CommitState {
        case pending
        case entered
    }

    private let lock = NSLock()
    private var closed = false
    private var commits: [UUID: CommitState] = [:]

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
            commits = commits.filter { $0.value == .entered }
            return true
        }
    }

    func admitTerminalCleanupIfOpen(_ consumeBinding: () -> Bool) -> Bool {
        lock.withLock {
            guard !closed else {
                return false
            }
            return consumeBinding()
        }
    }

    func makeCommitAuthorization() -> AppAuthSessionCommitAuthorization? {
        lock.withLock {
            guard !closed else {
                return nil
            }
            let authorization = AppAuthSessionCommitAuthorization(lifecycle: self)
            commits[authorization.id] = .pending
            return authorization
        }
    }

    fileprivate func enterCommitWriteBoundary(id: UUID) -> Bool {
        lock.withLock {
            guard !closed, commits[id] == .pending else {
                return false
            }
            commits[id] = .entered
            return true
        }
    }

    fileprivate func hasEnteredCommitWriteBoundary(id: UUID) -> Bool {
        lock.withLock {
            commits[id] == .entered
        }
    }

    fileprivate func revokeCommit(id: UUID) {
        lock.withLock {
            guard commits[id] == .pending else {
                return
            }
            commits.removeValue(forKey: id)
        }
    }

    fileprivate func finishCommit(id: UUID) {
        _ = lock.withLock {
            commits.removeValue(forKey: id)
        }
    }
}

private struct SessionTransitionWaiter {
    let id: UUID
    let continuation: CheckedContinuation<Void, Error>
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
    private let closeOwnedResources: @Sendable () -> Void
    private let beforeRefreshFailureClearForTesting: @Sendable () async -> Void
    private let afterRefreshFailureClearForTesting: @Sendable () async -> Void
    private let beforeExistingPendingRefreshFailureGenerationCaptureForTesting: @Sendable () async -> Void
    private let beforeNewRefreshFailureGenerationCaptureForTesting: @Sendable () async -> Void
    private let beforeRefreshFailureTransitionRetryForTesting: @Sendable () async -> Void
    private let beforeMissingCurrentTokenFailureReportForTesting: @Sendable () async -> Void
    private let beforeCurrentTokenContextSnapshotForTesting: @Sendable () async -> Void
    private let beforePendingRefreshFailureWaitForTesting: @Sendable () async -> Void
    private let beforeUserCoreUpdateForTesting: @Sendable () async -> Void
    private let afterRefreshSessionCommitUserCoreUpdateForTesting: @Sendable () async -> Void
    private let afterSessionRetirementForTesting: @Sendable () async -> Void
    private let sessionTransitionWaiterRegisteredForTesting: @Sendable () -> Void
    private let sessionTransitionWaiterResumedForTesting: @Sendable () -> Void
    private let beforeAuthSessionCommitUserCoreUpdateForTesting: @Sendable () async -> Void
    private let afterAuthSessionCommitUserCoreUpdateForTesting: @Sendable () async -> Void
    private let refreshTokenLoader: @Sendable () async throws -> JwtDetail
    private var coordinatedSession: MavioNetwork.CoordinatedAuthSession?
    private var stagedLoadedSessions: [UInt64: StagedLoadedSession] = [:]
    private var refreshGeneration: UInt64 = 0
    private var nextRefreshID: UInt64 = 0
    private var pendingRefreshFailureClear: PendingRefreshFailureClear?
    private var activeRefreshFailureClearCount = 0
    private var activeRefreshFailureClearDidClearSession = false
    private var activeCommitCount = 0
    private var authorizedCommitRefreshIDs: Set<UInt64> = []
    private var successfulAuthorizedCommitFailureGates:
        [UInt64: TokenRefreshFailureReportGate] = [:]
    private var ownedResourcesClosed = false
    private var scopeEpoch = NetworkSessionEpoch(rawValue: 0)
    private var pendingAuthSessionCommit: (
        generation: UInt64,
        epoch: NetworkSessionEpoch,
        authorization: AppAuthSessionCommitAuthorization
    )?
    private var sessionTransitionInProgress = false
    private var sessionTransitionWaiters: [SessionTransitionWaiter] = []

    init(
        userCore: UserCore = .shared,
        closeOwnedResources: @escaping @Sendable () -> Void = {},
        beforeRefreshFailureClearForTesting: @escaping @Sendable () async -> Void = {},
        afterRefreshFailureClearForTesting: @escaping @Sendable () async -> Void = {},
        beforeExistingPendingRefreshFailureGenerationCaptureForTesting: @escaping @Sendable () async -> Void = {},
        beforeNewRefreshFailureGenerationCaptureForTesting: @escaping @Sendable () async -> Void = {},
        beforeRefreshFailureTransitionRetryForTesting: @escaping @Sendable () async -> Void = {},
        beforeMissingCurrentTokenFailureReportForTesting: @escaping @Sendable () async -> Void = {},
        beforeCurrentTokenContextSnapshotForTesting: @escaping @Sendable () async -> Void = {},
        beforePendingRefreshFailureWaitForTesting: @escaping @Sendable () async -> Void = {},
        beforeUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        afterRefreshSessionCommitUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        afterSessionRetirementForTesting: @escaping @Sendable () async -> Void = {},
        sessionTransitionWaiterRegisteredForTesting: @escaping @Sendable () -> Void = {},
        sessionTransitionWaiterResumedForTesting: @escaping @Sendable () -> Void = {},
        beforeAuthSessionCommitUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        afterAuthSessionCommitUserCoreUpdateForTesting: @escaping @Sendable () async -> Void = {},
        refreshCoordinator: MavioNetwork.TokenRefreshCoordinator = MavioNetwork.TokenRefreshCoordinator(),
        refreshTokenLoader: @escaping @Sendable () async throws -> JwtDetail
    ) {
        let callbackTarget = AppAuthSessionCoordinatorCallbackTarget()
        self.callbackTarget = callbackTarget
        self.userCore = userCore
        self.sessionEpochController = SessionEpochController()
        self.refreshCoordinator = refreshCoordinator
        self.closeOwnedResources = closeOwnedResources
        self.beforeRefreshFailureClearForTesting = beforeRefreshFailureClearForTesting
        self.afterRefreshFailureClearForTesting = afterRefreshFailureClearForTesting
        self.beforeExistingPendingRefreshFailureGenerationCaptureForTesting =
            beforeExistingPendingRefreshFailureGenerationCaptureForTesting
        self.beforeNewRefreshFailureGenerationCaptureForTesting =
            beforeNewRefreshFailureGenerationCaptureForTesting
        self.beforeRefreshFailureTransitionRetryForTesting = beforeRefreshFailureTransitionRetryForTesting
        self.beforeMissingCurrentTokenFailureReportForTesting = beforeMissingCurrentTokenFailureReportForTesting
        self.beforeCurrentTokenContextSnapshotForTesting = beforeCurrentTokenContextSnapshotForTesting
        self.beforePendingRefreshFailureWaitForTesting = beforePendingRefreshFailureWaitForTesting
        self.beforeUserCoreUpdateForTesting = beforeUserCoreUpdateForTesting
        self.afterRefreshSessionCommitUserCoreUpdateForTesting =
            afterRefreshSessionCommitUserCoreUpdateForTesting
        self.afterSessionRetirementForTesting = afterSessionRetirementForTesting
        self.sessionTransitionWaiterRegisteredForTesting = sessionTransitionWaiterRegisteredForTesting
        self.sessionTransitionWaiterResumedForTesting = sessionTransitionWaiterResumedForTesting
        self.beforeAuthSessionCommitUserCoreUpdateForTesting = beforeAuthSessionCommitUserCoreUpdateForTesting
        self.afterAuthSessionCommitUserCoreUpdateForTesting = afterAuthSessionCommitUserCoreUpdateForTesting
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
        clearPendingAuthSessionCommitAfterCloseRequest()
        coordinatedSession?.close()
        if activeCommitCount == 0, authorizedCommitRefreshIDs.isEmpty {
            clearStagedLoadedSessions(except: [])
            closeOwnedResourcesIfNeeded()
        } else {
            clearStagedLoadedSessions(except: authorizedCommitRefreshIDs)
        }
    }

    private func clearPendingAuthSessionCommitAfterCloseRequest() {
        guard pendingAuthSessionCommit?.authorization.hasEnteredWriteBoundary != true else {
            return
        }
        clearPendingAuthSessionCommit()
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
        if policy == .reuseIfValid {
            let snapshot = await userCore.currentTokenSnapshot()
            try ensureOpen()
            if snapshot.token?.token.isEmpty != false {
                return try await handleMissingCurrentTokenContext(snapshot: snapshot)
            }
        }
        guard let coordinatedSession else {
            throw CancellationError()
        }
        let context = try await coordinatedSession.accessTokenContext(policy: policy)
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
        let allowsLifecycleClose = try consumeCompletedAuthorizedCommitAllowance(for: context)
        return try await revalidateCurrentAccessContextBeforeReturning(
            context,
            policy: policy,
            allowingLifecycleClose: allowsLifecycleClose
        )
    }

    private func revalidateCurrentAccessContextBeforeReturning(
        _ context: AuthSessionAccessContext,
        policy: AuthTokenRefreshPolicy?,
        allowingLifecycleClose: Bool
    ) async throws -> AuthSessionAccessContext {
        try ensureOpen(allowingLifecycleClose: allowingLifecycleClose)
        guard !context.accessToken.isEmpty else {
            return try await handleMissingCurrentTokenContext()
        }
        await beforeCurrentTokenContextSnapshotForTesting()
        try ensureOpen(allowingLifecycleClose: allowingLifecycleClose)
        let snapshot = await userCore.currentTokenSnapshot()
        try ensureOpen(allowingLifecycleClose: allowingLifecycleClose)
        if allowingLifecycleClose,
           context.failureReportGate?.isBoundToSession(
               epoch: scopeEpoch.rawValue,
               generation: snapshot.sessionGeneration
           ) != true {
            throw CancellationError()
        }
        if snapshot.loginRequired {
            throw NetworkError.invalidRequest(
                reason: "Protected Mavio endpoints require a current access token."
            )
        }
        guard let currentToken = snapshot.token?.token, !currentToken.isEmpty else {
            return try await handleMissingCurrentTokenContext(snapshot: snapshot)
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
            return try await revalidateAccessContextBeforeReturning(refreshedContext, policy: .forceRefresh)
        } catch let error as TokenRefreshFlightError {
            throw AuthSessionReuseRefreshFailure(currentAccessToken: currentToken, refreshError: error)
        }
    }

    private func handleMissingCurrentTokenContext(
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
        await beforeMissingCurrentTokenFailureReportForTesting()
        try Task.checkCancellation()
        try ensureOpen()
        let failure = NetworkError.invalidRequest(
            reason: "Protected Mavio endpoints require a current access token."
        )
        let cleanupCompleted = await runRefreshFailureCleanup(
            failureReportGate: nil,
            requiredEpoch: nil,
            requiredSessionGeneration: snapshot.sessionGeneration
        )
        try ensureOpen()
        if cleanupCompleted {
            NetworkRequestAuthoritativeFailureArbiter.current?.publish(failure)
        }
        try Task.checkCancellation()
        throw failure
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

    func beginAuthSessionCommit() async throws -> UInt64 {
        try await acquireSessionTransition()
        defer { releaseSessionTransition() }
        try Task.checkCancellation()
        try await waitForPendingRefreshFailureClear()
        try Task.checkCancellation()
        guard let retiredSession = try await retireCurrentSessionAndOpenNextEpoch(
            recordPendingAuthSessionCommit: true,
            reason: .superseded
        ) else {
            throw CancellationError()
        }
        if Task.isCancelled {
            if let pendingAuthSessionCommit,
               pendingAuthSessionCommit.generation == retiredSession.sessionGeneration {
                revokePendingAuthSessionCommit(
                    matchingGeneration: pendingAuthSessionCommit.generation,
                    epoch: pendingAuthSessionCommit.epoch,
                    authorization: pendingAuthSessionCommit.authorization
                )
            }
            throw CancellationError()
        }
        return retiredSession.sessionGeneration
    }

    func retireSessionForSignOut() async throws -> LogoutRetirementResult? {
        await acquireSessionTransitionIgnoringCallerCancellation()
        defer { releaseSessionTransition() }
        let retiredSession = try await retireCurrentSessionAndOpenNextEpoch(
            recordPendingAuthSessionCommit: false,
            reason: .logout
        )
        guard let retiredSession else { return nil }
        return LogoutRetirementResult(
            authorization: RetiredSessionAuthorization(token: retiredSession.token?.token),
            accountLifecycleGeneration: retiredSession.accountLifecycleGeneration
        )
    }

    private func retireCurrentSessionAndOpenNextEpoch(
        recordPendingAuthSessionCommit: Bool,
        reason: UserSessionChangeReason
    ) async throws -> RetiredUserSession? {
        guard let transition = sessionEpochController.beginTransition(ifOpen: scopeEpoch),
              let retirementAuthorization = lifecycle.makeCommitAuthorization() else {
            return nil
        }
        defer { retirementAuthorization.finish() }
        clearPendingAuthSessionCommit()
        await beforeUserCoreUpdateForTesting()
        let retiredSession: RetiredUserSession
        do {
            guard let session = try await userCore.retireSession(
                authorization: retirementAuthorization,
                reason: reason
            ) else {
                return nil
            }
            retiredSession = session
        } catch {
            rotateRefreshScopeAndOpen(transition)
            throw error
        }
        await afterSessionRetirementForTesting()
        coordinatedSession?.close()
        refreshGeneration &+= 1
        clearStagedLoadedSessions(except: [])
        guard !lifecycle.isClosed else {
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
            if let authorization = lifecycle.makeCommitAuthorization() {
                pendingAuthSessionCommit = (
                    retiredSession.sessionGeneration,
                    transition.epoch,
                    authorization
                )
            }
        }
        return retiredSession
    }

    private func waitForPendingRefreshFailureClear() async throws {
        while let pendingClear = pendingRefreshFailureClear {
            _ = try await pendingClear.wait()
            try Task.checkCancellation()
        }
    }

    private func acquireSessionTransition() async throws {
        try Task.checkCancellation()
        guard sessionTransitionInProgress else {
            sessionTransitionInProgress = true
            return
        }
        let waiterID = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, Error>) in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                sessionTransitionWaiters.append(SessionTransitionWaiter(
                    id: waiterID,
                    continuation: continuation
                ))
                sessionTransitionWaiterRegisteredForTesting()
            }
        } onCancel: {
            Task { await self.cancelSessionTransitionWaiter(id: waiterID) }
        }
    }

    private func acquireSessionTransitionIgnoringCallerCancellation() async {
        let acquisition = Task {
            try await self.acquireSessionTransition()
        }
        _ = try? await acquisition.value
    }

    private func cancelSessionTransitionWaiter(id: UUID) {
        guard let index = sessionTransitionWaiters.firstIndex(where: { $0.id == id }) else {
            return
        }
        let waiter = sessionTransitionWaiters.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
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
        sessionTransitionWaiters.removeFirst().continuation.resume()
        sessionTransitionWaiterResumedForTesting()
    }

    func commitAuthSession(_ jwt: JwtDetail, expectedSessionGeneration: UInt64) async -> Bool {
        guard expectedSessionGeneration != 0,
              let pendingAuthSessionCommit,
              pendingAuthSessionCommit.generation == expectedSessionGeneration,
              pendingAuthSessionCommit.epoch == scopeEpoch,
              sessionEpochController.isOpen(epoch: pendingAuthSessionCommit.epoch) else {
            return false
        }
        await beforeAuthSessionCommitUserCoreUpdateForTesting()
        let didCommit: Bool
        do {
            didCommit = try await userCore.updateTokenIfSessionGeneration(
                token: Token(token: jwt.token, expiresAt: jwt.expiresAtDate),
                expectedGeneration: expectedSessionGeneration,
                authorization: pendingAuthSessionCommit.authorization
            )
        } catch {
            pendingAuthSessionCommit.authorization.finish()
            if self.pendingAuthSessionCommit?.authorization === pendingAuthSessionCommit.authorization {
                self.pendingAuthSessionCommit = nil
            }
            return false
        }
        if pendingAuthSessionCommit.authorization.wasRejectedForCallerCancellation {
            revokePendingAuthSessionCommit(
                matchingGeneration: pendingAuthSessionCommit.generation,
                epoch: pendingAuthSessionCommit.epoch,
                authorization: pendingAuthSessionCommit.authorization
            )
            return false
        }
        await afterAuthSessionCommitUserCoreUpdateForTesting()
        let remainsAuthoritative = self.pendingAuthSessionCommit.map {
            $0.generation == pendingAuthSessionCommit.generation
                && $0.epoch == pendingAuthSessionCommit.epoch
                && $0.authorization === pendingAuthSessionCommit.authorization
        } ?? false
        pendingAuthSessionCommit.authorization.finish()
        if didCommit, remainsAuthoritative {
            self.pendingAuthSessionCommit = nil
            return true
        }
        return false
    }

    private func clearPendingAuthSessionCommit() {
        pendingAuthSessionCommit?.authorization.revoke()
        pendingAuthSessionCommit = nil
    }

    private func revokePendingAuthSessionCommit(
        matchingGeneration generation: UInt64,
        epoch: NetworkSessionEpoch,
        authorization: AppAuthSessionCommitAuthorization
    ) {
        guard let pendingAuthSessionCommit,
              pendingAuthSessionCommit.generation == generation,
              pendingAuthSessionCommit.epoch == epoch,
              pendingAuthSessionCommit.authorization === authorization else {
            return
        }
        pendingAuthSessionCommit.authorization.revoke()
        self.pendingAuthSessionCommit = nil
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
        try await acquireSessionTransition()
        defer { releaseSessionTransition() }
        try Task.checkCancellation()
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

    private func ensureOpen(allowingLifecycleClose: Bool) throws {
        if lifecycle.isClosed, !allowingLifecycleClose {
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

    private func consumeCompletedAuthorizedCommitAllowance(
        for context: AuthSessionAccessContext
    ) throws -> Bool {
        guard lifecycle.isClosed else {
            return false
        }
        guard case .refreshed(let result) = context.token,
              let refreshID = result.refreshID,
              context.failureReportGate?.consumeRefreshCommitCompletion(refreshID) == true else {
            throw CancellationError()
        }
        return true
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
        guard let committedSessionGeneration = try await userCore
            .updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: staged.token,
            expectedGeneration: staged.storeSessionGeneration
        ) else {
            throw AppAuthSessionCoordinatorError.staleRefreshCommit
        }
        await afterRefreshSessionCommitUserCoreUpdateForTesting()
        if let failureReportGate = staged.failureReportGate {
            failureReportGate.updateSession(
                epoch: capturedEpoch.rawValue,
                generation: committedSessionGeneration
            )
            if let refreshID = result.refreshID,
               isAuthorizedRefreshCommit(result) {
                successfulAuthorizedCommitFailureGates[refreshID] = failureReportGate
            }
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

    func handleRefreshFailureSurfacingCredentialIntegrityError() async throws {
        let failureCapture = CredentialRetirementFailureCapture()
        await runRefreshFailureCleanup(
            failureReportGate: nil,
            requiredEpoch: nil,
            credentialRetirementFailureCapture: failureCapture
        )
        if let error = failureCapture.error {
            throw error
        }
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
        guard let refreshID = authorization.refreshID,
              let staged = stagedLoadedSessions[refreshID],
              let coordinatedSession else {
            return false
        }
        guard !lifecycle.isClosed,
              isCurrentScope(capturedEpoch),
              staged.scopeEpoch == capturedEpoch,
              authorization.authorizes(
                AuthSessionRefreshResult(
                    accessToken: staged.token.token,
                    refreshID: refreshID
                ),
                target: coordinatedSession
              ) else {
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
        if let failureReportGate = successfulAuthorizedCommitFailureGates.removeValue(forKey: refreshID),
           lifecycle.isClosed {
            failureReportGate.markRefreshCommitCompleted(refreshID)
        }
        authorizedCommitRefreshIDs.remove(refreshID)
        if lifecycle.isClosed, activeCommitCount == 0, authorizedCommitRefreshIDs.isEmpty {
            clearStagedLoadedSessions(except: [])
            closeOwnedResourcesIfNeeded()
        }
    }

    private func isAuthorizedRefreshCommit(_ result: AuthSessionRefreshResult) -> Bool {
        guard let coordinatedSession,
              let refreshID = result.refreshID,
              authorizedCommitRefreshIDs.contains(refreshID),
              TokenRefreshCommitAuthorization.current?.authorizes(
                result,
                target: coordinatedSession
              ) == true else {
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

    @discardableResult
    private func runRefreshFailureCleanup(
        failureReportGate: TokenRefreshFailureReportGate?,
        requiredEpoch: NetworkSessionEpoch?,
        requiredSessionGeneration: UInt64? = nil,
        credentialRetirementFailureCapture: CredentialRetirementFailureCapture? = nil
    ) async -> Bool {
        let admissionGate = requiredSessionGeneration.map { _ in
            MissingTokenCleanupAdmissionGate()
        }
        let completion = RefreshFailureCleanupCompletion()
        let returnIfCancelled: @Sendable () -> Bool = {
            admissionGate?.cancelIfPending() == true
        }
        if Task.isCancelled {
            _ = returnIfCancelled()
        }
        let cleanup = Task {
            let completed = await self.performRefreshFailureCleanup(
                failureReportGate: failureReportGate,
                requiredEpoch: requiredEpoch,
                requiredSessionGeneration: requiredSessionGeneration,
                admissionGate: admissionGate,
                credentialRetirementFailureCapture: credentialRetirementFailureCapture
            )
            completion.complete(completed)
        }
        return await withTaskCancellationHandler {
            await completion.wait(returnIfCancelled: returnIfCancelled)
        } onCancel: {
            if returnIfCancelled() {
                cleanup.cancel()
            }
        }
    }

    private func performRefreshFailureCleanup(
        failureReportGate: TokenRefreshFailureReportGate?,
        requiredEpoch: NetworkSessionEpoch?,
        requiredSessionGeneration: UInt64?,
        admissionGate: MissingTokenCleanupAdmissionGate?,
        credentialRetirementFailureCapture: CredentialRetirementFailureCapture?
    ) async -> Bool {
        var ownsSessionTransition = tryAcquireSessionTransition()
        if !ownsSessionTransition, pendingRefreshFailureClear == nil {
            await beforeRefreshFailureTransitionRetryForTesting()
            if requiredSessionGeneration != nil {
                do {
                    try await acquireSessionTransition()
                } catch {
                    return false
                }
            } else {
                await acquireSessionTransitionIgnoringCallerCancellation()
            }
            ownsSessionTransition = true
        }
        defer {
            if ownsSessionTransition {
                releaseSessionTransition()
            }
        }
        return await handleRefreshFailureDuringSession(
            failureReportGate: failureReportGate,
            requiredEpoch: requiredEpoch,
            requiredSessionGeneration: requiredSessionGeneration,
            admissionGate: admissionGate,
            mayBeginTransition: ownsSessionTransition,
            credentialRetirementFailureCapture: credentialRetirementFailureCapture
        )
    }

    private func handleRefreshFailureDuringSession(
        failureReportGate: TokenRefreshFailureReportGate?,
        requiredEpoch: NetworkSessionEpoch?,
        requiredSessionGeneration: UInt64?,
        admissionGate: MissingTokenCleanupAdmissionGate?,
        mayBeginTransition: Bool,
        credentialRetirementFailureCapture: CredentialRetirementFailureCapture?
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
            if failureReportGate == nil, requiredSessionGeneration == nil {
                activeRefreshFailureClearCount += 1
                refreshGeneration &+= 1
                clearStagedLoadedSessions(except: [])
                await beforeExistingPendingRefreshFailureGenerationCaptureForTesting()
                let snapshot = await userCore.currentTokenSnapshot()
                guard pendingRefreshFailureClear === currentPendingClear,
                      !snapshot.loginRequired || snapshot.token != nil else {
                    await finishRefreshFailureParticipation(currentPendingClear)
                    return false
                }
                currentPendingClear.addClearSessionGeneration(
                    snapshot.sessionGeneration,
                    terminalAdmitted: false
                )
                return await performRefreshFailureClear(currentPendingClear)
            }
            if failureReportGate == nil, let requiredSessionGeneration {
                await beforeExistingPendingRefreshFailureGenerationCaptureForTesting()
                let snapshot = await userCore.currentTokenSnapshot()
                guard pendingRefreshFailureClear === currentPendingClear,
                      requiredSessionGeneration == snapshot.sessionGeneration,
                      !snapshot.loginRequired || snapshot.token != nil,
                      admissionGate?.admitIfActive() == true else {
                    return false
                }
                activeRefreshFailureClearCount += 1
                refreshGeneration &+= 1
                clearStagedLoadedSessions(except: [])
                currentPendingClear.addClearSessionGeneration(
                    snapshot.sessionGeneration,
                    terminalAdmitted: false
                )
                return await performRefreshFailureClear(currentPendingClear)
            }
            guard let failureReportGate else {
                return false
            }
            await beforeExistingPendingRefreshFailureGenerationCaptureForTesting()
            let snapshot = await userCore.currentTokenSnapshot()
            guard pendingRefreshFailureClear === currentPendingClear,
                  !snapshot.loginRequired || snapshot.token != nil,
                  lifecycle.admitTerminalCleanupIfOpen({
                    failureReportGate.consumeClaimedSessionBindingIfMatches(
                        epoch: terminalEpoch.rawValue,
                        generation: snapshot.sessionGeneration
                    )
                  }) else {
                return false
            }
            activeRefreshFailureClearCount += 1
            refreshGeneration &+= 1
            clearStagedLoadedSessions(except: [])
            currentPendingClear.addClearSessionGeneration(
                snapshot.sessionGeneration,
                terminalAdmitted: true
            )
            return await performRefreshFailureClear(currentPendingClear)
        }

        guard mayBeginTransition,
              terminalEpoch == scopeEpoch,
              sessionEpochController.isOpen(epoch: terminalEpoch) else {
            return false
        }
        await beforeNewRefreshFailureGenerationCaptureForTesting()
        let snapshot = await userCore.currentTokenSnapshot()
        guard requiredSessionGeneration == nil || requiredSessionGeneration == snapshot.sessionGeneration,
              !snapshot.loginRequired || snapshot.token != nil else {
            return false
        }
        let sessionTransition: SessionEpochTransition
        let terminalAdmitted: Bool
        if let failureReportGate {
            guard failureReportGate.isClaimedAndBoundToSession(
                epoch: terminalEpoch.rawValue,
                generation: snapshot.sessionGeneration
            ), let transition = sessionEpochController.beginTransition(ifOpen: terminalEpoch) else {
                return false
            }
            guard lifecycle.admitTerminalCleanupIfOpen({
                failureReportGate.consumeClaimedSessionBindingIfMatches(
                    epoch: terminalEpoch.rawValue,
                    generation: snapshot.sessionGeneration
                )
            }) else {
                _ = sessionEpochController.open(transition)
                return false
            }
            sessionTransition = transition
            terminalAdmitted = true
        } else {
            guard admissionGate?.admitIfActive() ?? true else {
                return false
            }
            guard let transition = sessionEpochController.beginTransition(ifOpen: terminalEpoch) else {
                return false
            }
            sessionTransition = transition
            terminalAdmitted = false
        }
        let pendingClear = PendingRefreshFailureClear(
            sourceEpoch: terminalEpoch,
            transition: sessionTransition,
            invalidatedRefreshGeneration: refreshGeneration,
            credentialRetirementFailureCapture: credentialRetirementFailureCapture
        )
        pendingRefreshFailureClear = pendingClear
        activeRefreshFailureClearCount += 1
        refreshGeneration &+= 1
        clearStagedLoadedSessions(except: [])
        pendingClear.addClearSessionGeneration(
            snapshot.sessionGeneration,
            terminalAdmitted: terminalAdmitted
        )
        return await performRefreshFailureClear(pendingClear)
    }

    private func performRefreshFailureClear(
        _ pendingClear: PendingRefreshFailureClear
    ) async -> Bool {
        _ = await pendingClear.waitForClearSessionGenerations()
        let sessionWrites = pendingClear.sessionWrites()
        await beforeRefreshFailureClearForTesting()
        var didClearSession = false
        for (generation, terminalAdmitted) in sessionWrites {
            do {
                if try await userCore.clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
                    generation,
                    terminalAdmitted: terminalAdmitted,
                    isWriteAuthorized: { [lifecycle] in !lifecycle.isClosed }
                ) != nil {
                    didClearSession = true
                }
            } catch {
                if let error = error as? AccountCredentialStoreError {
                    pendingClear.credentialRetirementFailureCapture?.record(error)
                }
            }
        }
        await afterRefreshFailureClearForTesting()
        if didClearSession {
            activeRefreshFailureClearDidClearSession = true
        }
        if lifecycle.isClosed {
            if let clearDidMutateSession = completeRefreshFailureClearIfNeeded(pendingClear) {
                if pendingRefreshFailureClear === pendingClear {
                    pendingRefreshFailureClear = nil
                }
                pendingClear.complete(didClearSession: clearDidMutateSession)
            }
            return await pendingClear.waitForAggregateCompletion()
        }
        await finishRefreshFailureParticipation(pendingClear)
        return await pendingClear.waitForAggregateCompletion()
    }

    private func finishRefreshFailureParticipation(
        _ pendingClear: PendingRefreshFailureClear
    ) async {
        guard let didClearSession = completeRefreshFailureClearIfNeeded(pendingClear) else {
            return
        }
        rotateRefreshScopeAndOpen(pendingClear.transition)
        if pendingRefreshFailureClear === pendingClear {
            pendingRefreshFailureClear = nil
        }
        pendingClear.complete(didClearSession: didClearSession)
    }

    private func rotateRefreshScopeAndOpen(_ transition: SessionEpochTransition) {
        clearPendingAuthSessionCommit()
        coordinatedSession?.close()
        coordinatedSession = MavioNetwork.CoordinatedAuthSession(
            callbacks: callbackTarget.makeRefreshCallbacks(scopeEpoch: transition.epoch),
            refreshCoordinator: refreshCoordinator
        )
        scopeEpoch = transition.epoch
        _ = sessionEpochController.open(transition)
    }

    private func completeRefreshFailureClearIfNeeded(
        _ pendingClear: PendingRefreshFailureClear
    ) -> Bool? {
        guard pendingRefreshFailureClear === pendingClear else {
            activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
            return nil
        }

        activeRefreshFailureClearCount = max(0, activeRefreshFailureClearCount - 1)
        if activeRefreshFailureClearCount == 0, pendingRefreshFailureClear === pendingClear {
            let clearDidMutateSession = activeRefreshFailureClearDidClearSession
            activeRefreshFailureClearDidClearSession = false
            return clearDidMutateSession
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
