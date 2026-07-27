import Foundation
@_spi(SessionEpochFencing) import MavioNetwork

@MainActor
final class AppSessionViewState: ObservableObject {
    enum DisplayState: Equatable {
        case loading
        case loginRequired
        case networkWiring
    }

    enum CurrentUserFailureFeedback {
        case profile
        case accountAdmission
        case silent

        fileprivate var priority: Int {
            switch self {
            case .accountAdmission: 2
            case .profile: 1
            case .silent: 0
            }
        }
    }

    struct Toast: Equatable {
        let text: String
        let style: MavioToastStyle
    }

    typealias CurrentUserLoader = @Sendable () async throws -> UserView
    typealias Sleep = @Sendable (Duration) async throws -> Void
    typealias AuthenticatedRoutePublicationPreparation = @Sendable () async -> Void
    typealias RegistrationReferralPublicationPreparation = @Sendable () async -> Void
    typealias LogoutRetirement = @Sendable () async throws -> LogoutRetirementResult?
    typealias LogoutTransport = @Sendable (RetiredSessionAuthorization) async throws -> Void
    typealias DeleteAccountRequest = @Sendable () async throws -> Void
    typealias AccountCleanupTargetCapture = @Sendable (String) -> AnalysisAccountCleanupTarget
    typealias AccountCleanupMarkerAppend = @Sendable (AnalysisAccountCleanupTarget) throws -> Void
    typealias AccountDataPurge = @Sendable (AnalysisAccountCleanupTarget) async throws -> Void
    typealias AccountCleanupMarkerRemove = @Sendable (AnalysisAccountCleanupTarget) throws -> Void

    static let toastVisibleDuration = Duration.seconds(2)
    static let toastDuration = MavioToastMotion.fadeDelay + toastVisibleDuration

    @Published private(set) var displayState: DisplayState = .loading
    @Published private(set) var snapshot: CurrentUserSnapshot?
    @Published private(set) var currentUser = CurrentUserPresentation.placeholder
    @Published private(set) var currentIdentity: UserSessionIdentity?
    @Published private(set) var toast: Toast?
    @Published private(set) var authenticationResetGeneration: UInt64 = 0
    @Published private(set) var isLoggingOut = false
    @Published private(set) var isDeletingAccount = false
    let creditsNoticeCoordinator: CreditsNoticeCoordinator

    var loginRequired: Bool {
        displayState == .loginRequired
    }

    var showsNetworkWiring: Bool {
        displayState == .networkWiring
    }

    private enum RefreshOutcome {
        case published(CurrentUserSnapshot, UserSessionIdentity)
        case transientFailure
        case terminalInvalidation
        case stale

        var succeeded: Bool {
            if case .published = self { return true }
            return false
        }
    }

    private let notificationCenter: NotificationCenter
    private let userCore: UserCore
    private let loadCurrentUser: CurrentUserLoader
    private let sleep: Sleep
    private let prepareAuthenticatedRoutePublication: AuthenticatedRoutePublicationPreparation
    private let prepareRegistrationReferralPublication:
        RegistrationReferralPublicationPreparation
    private let retireSessionForLogout: LogoutRetirement
    private let sendRetiredSessionSignOut: LogoutTransport
    private let deleteAccountRequest: DeleteAccountRequest
    private let accountCleanupTarget: AccountCleanupTargetCapture
    private let appendAccountCleanup: AccountCleanupMarkerAppend
    private let purgeAccountData: AccountDataPurge
    private let removeAccountCleanup: AccountCleanupMarkerRemove
    private var observer: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private var backgroundRefreshTask: Task<Void, Never>?
    private var refreshTask: Task<RefreshOutcome, Never>?
    private var refreshFlightID: UInt64 = 0
    private var completedRefreshFlightID: UInt64?
    private var refreshFailureFeedback: CurrentUserFailureFeedback?
    private var activeAccountLifecycleGeneration: UInt64?
    private var isHoldingRegistrationSuccess = false
    private var toastTask: Task<Void, Never>?
    private var toastID: UInt64 = 0
    private var routeIntentGeneration: UInt64 = 0
    private var terminalInvalidationHandled = false
    private var accountWorkIsFrozen = false
    private var deletingAccountIdentity: UserSessionIdentity?
    private var suppressedLogoutLifecycleGeneration: UInt64?
    private var pendingLogoutNotificationGenerations: Set<UInt64> = []
    private var accountExitTaskSequence: UInt64 = 0
    private var accountExitTasks: [UInt64: Task<Void, Never>] = [:]
    private var accountExitBarriers: [UserSessionIdentity: AccountExitBarrier] = [:]

    init(
        notificationCenter: NotificationCenter = .default,
        userCore: UserCore = .shared,
        loadCurrentUser: @escaping CurrentUserLoader = {
            try await MavioAPIClient.send(MavioUserAPI.me())
        },
        creditsNoticeCoordinator: CreditsNoticeCoordinator? = nil,
        prepareAuthenticatedRoutePublication: @escaping
            AuthenticatedRoutePublicationPreparation = {},
        prepareRegistrationReferralPublication: @escaping
            RegistrationReferralPublicationPreparation = {},
        retireSessionForLogout: @escaping LogoutRetirement = {
            try await MavioAPIClient.retireSessionForSignOut()
        },
        sendRetiredSessionSignOut: @escaping LogoutTransport = { authorization in
            try await MavioAPIClient.sendRetiredSessionSignOut(authorization)
        },
        deleteAccountRequest: @escaping DeleteAccountRequest = {
            _ = try await MavioAPIClient.send(MavioUserAPI.deleteAccount())
        },
        accountCleanupTarget: @escaping AccountCleanupTargetCapture = { userID in
            AnalysisSessionStore.accountCleanupTarget(ownerUserID: userID)
        },
        appendAccountCleanup: @escaping AccountCleanupMarkerAppend = { target in
            try AccountCleanupJournal.shared.append(target)
        },
        purgeAccountData: @escaping AccountDataPurge = { target in
            try await AnalysisSessionStore.accountCleanupAdapter.deleteAccountData(
                target: target
            )
        },
        removeAccountCleanup: @escaping AccountCleanupMarkerRemove = { target in
            try AccountCleanupJournal.shared.remove(target)
        },
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) }
    ) {
        let noticeRefreshRelay = CreditsNoticeRefreshRelay()
        self.notificationCenter = notificationCenter
        self.userCore = userCore
        self.loadCurrentUser = loadCurrentUser
        self.creditsNoticeCoordinator = creditsNoticeCoordinator ?? CreditsNoticeCoordinator(
            refreshCurrentUser: { await noticeRefreshRelay.refresh() }
        )
        self.prepareAuthenticatedRoutePublication = prepareAuthenticatedRoutePublication
        self.prepareRegistrationReferralPublication = prepareRegistrationReferralPublication
        self.retireSessionForLogout = retireSessionForLogout
        self.sendRetiredSessionSignOut = sendRetiredSessionSignOut
        self.deleteAccountRequest = deleteAccountRequest
        self.accountCleanupTarget = accountCleanupTarget
        self.appendAccountCleanup = appendAccountCleanup
        self.purgeAccountData = purgeAccountData
        self.removeAccountCleanup = removeAccountCleanup
        self.sleep = sleep
        observer = notificationCenter.addObserver(
            forName: UserCore.loginRequiredNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let required = notification.userInfo?[UserCore.loginRequiredNotificationValueKey] as? Bool
            let rawReason = notification.userInfo?[UserCore.sessionChangeReasonNotificationValueKey] as? String
            let reason = rawReason.flatMap(UserSessionChangeReason.init(rawValue:))
            guard let lifecycleGeneration = Self.notificationLifecycleGeneration(
                notification.userInfo?[UserCore.accountLifecycleGenerationNotificationValueKey]
            ) else { return }
            Task { @MainActor in
                await self?.applySessionNotification(
                    loginRequired: required == true,
                    reason: reason,
                    lifecycleGeneration: lifecycleGeneration
                )
            }
        }
        noticeRefreshRelay.state = self
        loadTask = Task { @MainActor [weak self] in
            await self?.bootstrap()
        }
    }

    deinit {
        if let observer {
            notificationCenter.removeObserver(observer)
        }
        loadTask?.cancel()
        backgroundRefreshTask?.cancel()
        refreshTask?.cancel()
        toastTask?.cancel()
        accountExitTasks.values.forEach { $0.cancel() }
    }

    func waitForInitialLoginRequiredLoadForTesting() async {
        await waitForBootstrapForTesting()
    }

    func waitForBootstrapForTesting() async {
        await loadTask?.value
    }

    func waitForCurrentUserRefreshForTesting() async {
        await backgroundRefreshTask?.value
    }

    @discardableResult
    func refreshCurrentUser(
        feedback: CurrentUserFailureFeedback = .profile
    ) async -> Bool {
        await refreshCurrentUser(
            feedback: feedback,
            retriesLifecycleAdvance: true
        )
    }

    private func refreshCurrentUser(
        feedback: CurrentUserFailureFeedback,
        retriesLifecycleAdvance: Bool
    ) async -> Bool {
        guard !accountWorkIsFrozen,
              (displayState == .networkWiring || isHoldingRegistrationSuccess),
              let lifecycleGeneration = activeAccountLifecycleGeneration else {
            return false
        }

        let task: Task<RefreshOutcome, Never>
        let flightID: UInt64
        if let activeTask = refreshTask {
            task = activeTask
            flightID = refreshFlightID
            if feedback.priority > (refreshFailureFeedback ?? .silent).priority {
                refreshFailureFeedback = feedback
            }
        } else {
            refreshFlightID &+= 1
            flightID = refreshFlightID
            let loadCurrentUser = self.loadCurrentUser
            let userCore = self.userCore
            task = Task {
                do {
                    let view = try await loadCurrentUser()
                    let nextSnapshot = CurrentUserSnapshot(view)
                    let published = await userCore.update(
                        snapshot: nextSnapshot,
                        expectedAccountLifecycleGeneration: lifecycleGeneration
                    )
                    return published
                        ? .published(
                            nextSnapshot,
                            UserSessionIdentity(
                                userID: nextSnapshot.id,
                                generation: lifecycleGeneration
                            )
                        )
                        : .stale
                } catch is CancellationError {
                    return .stale
                } catch {
                    let tokenState = await userCore.currentTokenSnapshot()
                    if tokenState.token == nil, tokenState.loginRequired {
                        return .terminalInvalidation
                    }
                    let lifecycleIsCurrent = await userCore.accountLifecycleGeneration()
                        == lifecycleGeneration
                    guard lifecycleIsCurrent else { return .stale }
                    return .transientFailure
                }
            }
            refreshTask = task
            refreshFailureFeedback = feedback
        }

        let outcome = await task.value
        applyRefreshOutcome(outcome, flightID: flightID)
        if case .stale = outcome,
           retriesLifecycleAdvance,
           !accountWorkIsFrozen,
           displayState == .networkWiring || isHoldingRegistrationSuccess,
           let currentLifecycleGeneration = await userCore
               .authenticatedAccountLifecycleGeneration(),
           currentLifecycleGeneration != lifecycleGeneration {
            activeAccountLifecycleGeneration = currentLifecycleGeneration
            return await refreshCurrentUser(
                feedback: feedback,
                retriesLifecycleAdvance: false
            )
        }
        return outcome.succeeded
    }

    func admitAccountAction(
        requiresWrite: Bool = true,
        isCurrent: @escaping @MainActor () -> Bool
    ) async -> UserSessionIdentity? {
        guard !accountWorkIsFrozen, !Task.isCancelled, isCurrent() else { return nil }
        if let candidate = currentIdentity {
            let authoritative = requiresWrite
                ? await userCore.currentAccountWriteIdentity()
                : await userCore.currentIdentity()
            guard !Task.isCancelled,
                  isCurrent(),
                  currentIdentity == candidate,
                  authoritative == candidate else {
                return nil
            }
            return candidate
        }

        guard await refreshCurrentUser(feedback: .accountAdmission),
              !Task.isCancelled,
              isCurrent(),
              let candidate = currentIdentity else {
            return nil
        }
        let authoritative = requiresWrite
            ? await userCore.currentAccountWriteIdentity()
            : await userCore.currentIdentity()
        guard !Task.isCancelled,
              isCurrent(),
              currentIdentity == candidate,
              authoritative == candidate else {
            return nil
        }
        return candidate
    }

    func logout(
        completeAccountExit: @escaping @MainActor () async -> Void = {}
    ) async {
        guard !isLoggingOut, displayState == .networkWiring else { return }
        let exitingIdentity = currentIdentity
        let exitBarrier = exitingIdentity.map { identity in
            let barrier = AccountExitBarrier()
            accountExitBarriers[identity] = barrier
            return barrier
        }
        isLoggingOut = true
        accountWorkIsFrozen = true
        routeIntentGeneration &+= 1
        refreshFlightID &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        refreshFailureFeedback = nil
        backgroundRefreshTask?.cancel()
        backgroundRefreshTask = nil

        let retirement: LogoutRetirementResult
        do {
            guard let result = try await retireSessionForLogout() else {
                throw CancellationError()
            }
            retirement = result
        } catch {
            if let exitingIdentity, let exitBarrier {
                await exitBarrier.release()
                if accountExitBarriers[exitingIdentity] === exitBarrier {
                    accountExitBarriers[exitingIdentity] = nil
                }
            }
            isLoggingOut = false
            accountWorkIsFrozen = false
            await applyPendingLogoutNotifications()
            if displayState == .networkWiring {
                startBackgroundCurrentUserRefresh()
            }
            return
        }

        suppressedLogoutLifecycleGeneration = retirement.accountLifecycleGeneration
        let retirementIsCurrent = await userCore.accountLifecycleGeneration()
            == retirement.accountLifecycleGeneration
        if retirementIsCurrent {
            enterAuthentication(reason: .logout)
        }
        isLoggingOut = false
        await applyPendingLogoutNotifications()
        let sendRetiredSessionSignOut = self.sendRetiredSessionSignOut
        Task {
            try? await sendRetiredSessionSignOut(retirement.authorization)
        }
        startAccountExitTask(
            completeAccountExit,
            identity: exitingIdentity,
            barrier: exitBarrier
        )
    }

    func deleteAccount(
        confirmed: Bool,
        expectedIdentity: UserSessionIdentity? = nil,
        completeAccountExit: @escaping @MainActor () async -> Void = {}
    ) async {
        guard confirmed,
              !isDeletingAccount,
              !isLoggingOut,
              displayState == .networkWiring else {
            return
        }
        let admittedIdentity: UserSessionIdentity?
        if let expectedIdentity {
            admittedIdentity = await userCore.beginAccountDeletion(
                expectedIdentity: expectedIdentity
            )
        } else {
            admittedIdentity = await userCore.beginAccountDeletion()
        }
        guard let identity = admittedIdentity else {
            return
        }
        let cleanupTarget = accountCleanupTarget(identity.userID)
        deletingAccountIdentity = identity
        isDeletingAccount = true
        creditsNoticeCoordinator.setPollingSuspended(true, for: identity)

        do {
            try await deleteAccountRequest()
        } catch {
            let remainsCurrent = await userCore.cancelAccountDeletionIfCurrent(identity)
            guard remainsCurrent else {
                finishDeletingAccountPresentation(if: identity)
                return
            }
            creditsNoticeCoordinator.setPollingSuspended(false, for: identity)
            finishDeletingAccountPresentation(if: identity)
            presentToast(
                text: AuthenticationSupport.failureMessage(for: error),
                style: .warning
            )
            return
        }

        let markerWasAppended: Bool
        do {
            try appendAccountCleanup(cleanupTarget)
            markerWasAppended = true
        } catch {
            markerWasAppended = false
        }

        let retirement = await userCore.retireDeletedSessionIfCurrent(identity)

        finishDeletingAccountPresentation(if: identity)
        switch retirement {
        case .complete:
            enterAuthentication(reason: .deletion)
            startDeletionExitAndCleanup(
                cleanupTarget,
                markerWasAppended: markerWasAppended,
                completeAccountExit: completeAccountExit
            )
        case .durabilityPending:
            enterAuthentication(reason: .deletion)
            startDeletionExitAndCleanup(
                cleanupTarget,
                markerWasAppended: markerWasAppended,
                requiresCredentialRetirementRetry: true,
                completeAccountExit: completeAccountExit
            )
        case .stale:
            startAccountCleanup(
                cleanupTarget,
                markerWasAppended: markerWasAppended,
                barrier: accountExitBarriers[identity]
            )
        }
    }

    func accountPresentation(sessions: [AnalysisSession]) -> CurrentUserPresentation {
        guard let snapshot else { return .placeholder }
        return CurrentUserPresentation(
            snapshot: snapshot,
            sessions: sessions,
            identity: currentIdentity
        )
    }

    func presentToast(text: String, style: MavioToastStyle) {
        toastID &+= 1
        let presentationID = toastID
        toastTask?.cancel()
        toast = Toast(text: text, style: style)
        let sleep = self.sleep
        toastTask = Task { @MainActor [weak self] in
            do {
                try await sleep(Self.toastDuration)
            } catch {
                return
            }
            guard let self, toastID == presentationID else { return }
            toast = nil
            toastTask = nil
        }
    }

    func authenticationFlowCompleted() {
        let capturedIntent = routeIntentGeneration
        Task { @MainActor [weak self] in
            guard let self else { return }
            if isHoldingRegistrationSuccess {
                _ = await revealHeldAuthenticatedRoute(capturedIntent: capturedIntent)
            } else {
                _ = await publishAuthenticatedRoute(capturedIntent: capturedIntent)
            }
        }
    }

    func registrationFlowCommitted() async -> Bool {
        guard displayState == .loginRequired,
              let lifecycleGeneration = await userCore
                .authenticatedAccountLifecycleGeneration() else {
            return false
        }
        let currentGeneration = await userCore.accountLifecycleGeneration()
        guard lifecycleGeneration == currentGeneration else { return false }
        activeAccountLifecycleGeneration = lifecycleGeneration
        accountWorkIsFrozen = false
        isHoldingRegistrationSuccess = true
        terminalInvalidationHandled = false
        startBackgroundCurrentUserRefresh()
        return true
    }

    func publishRegistrationReferralRedemption(_ view: UserView) async -> Bool {
        guard !Task.isCancelled,
              !accountWorkIsFrozen,
              isHoldingRegistrationSuccess,
              let lifecycleGeneration = activeAccountLifecycleGeneration,
              await userCore.authenticatedAccountLifecycleGeneration() == lifecycleGeneration else {
            return false
        }
        if let pendingRefresh = refreshTask {
            refreshFlightID &+= 1
            pendingRefresh.cancel()
            backgroundRefreshTask?.cancel()
            backgroundRefreshTask = nil
            _ = await pendingRefresh.value
            refreshTask = nil
            refreshFailureFeedback = nil
        }
        guard !Task.isCancelled,
              !accountWorkIsFrozen,
              isHoldingRegistrationSuccess,
              activeAccountLifecycleGeneration == lifecycleGeneration,
              await userCore.authenticatedAccountLifecycleGeneration() == lifecycleGeneration else {
            return false
        }
        await prepareRegistrationReferralPublication()
        guard !Task.isCancelled,
              !accountWorkIsFrozen,
              isHoldingRegistrationSuccess,
              activeAccountLifecycleGeneration == lifecycleGeneration,
              await userCore.authenticatedAccountLifecycleGeneration() == lifecycleGeneration else {
            return false
        }
        let nextSnapshot = CurrentUserSnapshot(view)
        guard await userCore.update(
            snapshot: nextSnapshot,
            expectedAccountLifecycleGeneration: lifecycleGeneration
        ),
        !Task.isCancelled,
        isHoldingRegistrationSuccess,
        activeAccountLifecycleGeneration == lifecycleGeneration,
        await userCore.authenticatedAccountLifecycleGeneration() == lifecycleGeneration else {
            return false
        }
        let identity = UserSessionIdentity(
            userID: nextSnapshot.id,
            generation: lifecycleGeneration
        )
        snapshot = nextSnapshot
        currentUser = CurrentUserPresentation(snapshot: nextSnapshot)
        currentIdentity = identity
        creditsNoticeCoordinator.setIdentity(identity)
        return true
    }

    func authenticationFlowExited() {
        enterAuthentication(reason: nil)
    }

    private func bootstrap() async {
        let capturedIntent = routeIntentGeneration
        do {
            let restoredToken = try await userCore.restoreCredential()
            guard !Task.isCancelled,
                  capturedIntent == routeIntentGeneration else { return }
            if restoredToken == nil {
                enterAuthentication(reason: nil)
            } else {
                let published = await publishAuthenticatedRoute(capturedIntent: capturedIntent)
                if !published,
                   capturedIntent == routeIntentGeneration,
                   displayState == .loading {
                    enterAuthentication(reason: nil)
                }
            }
        } catch {
            if capturedIntent == routeIntentGeneration {
                enterAuthentication(reason: nil)
            }
        }
    }

    private func startBackgroundCurrentUserRefresh() {
        backgroundRefreshTask?.cancel()
        backgroundRefreshTask = Task { @MainActor [weak self] in
            _ = await self?.refreshCurrentUser()
        }
    }

    private func applySessionNotification(
        loginRequired required: Bool,
        reason: UserSessionChangeReason?,
        lifecycleGeneration: UInt64
    ) async {
        let currentGeneration = await userCore.accountLifecycleGeneration()
        guard lifecycleGeneration == currentGeneration else { return }
        if required {
            if reason == .logout {
                if isLoggingOut {
                    pendingLogoutNotificationGenerations.insert(lifecycleGeneration)
                    return
                }
                if lifecycleGeneration == suppressedLogoutLifecycleGeneration {
                    return
                }
            }
            enterAuthentication(reason: reason)
            return
        }
        guard displayState == .networkWiring else { return }
        let capturedIntent = routeIntentGeneration
        _ = await publishAuthenticatedRoute(capturedIntent: capturedIntent)
    }

    private func applyPendingLogoutNotifications() async {
        let pending = pendingLogoutNotificationGenerations
        pendingLogoutNotificationGenerations.removeAll()
        for lifecycleGeneration in pending {
            await applySessionNotification(
                loginRequired: true,
                reason: .logout,
                lifecycleGeneration: lifecycleGeneration
            )
        }
    }

    private func startAccountExitTask(
        _ operation: @escaping @MainActor () async -> Void,
        identity: UserSessionIdentity? = nil,
        barrier: AccountExitBarrier? = nil
    ) {
        accountExitTaskSequence &+= 1
        let taskID = accountExitTaskSequence
        accountExitTasks[taskID] = Task { @MainActor [weak self] in
            await operation()
            if let identity, let barrier {
                await barrier.release()
                if self?.accountExitBarriers[identity] === barrier {
                    self?.accountExitBarriers[identity] = nil
                }
            }
            self?.accountExitTasks[taskID] = nil
        }
    }

    private func startAccountCleanup(
        _ target: AnalysisAccountCleanupTarget,
        markerWasAppended: Bool,
        barrier: AccountExitBarrier? = nil
    ) {
        let purgeAccountData = self.purgeAccountData
        let appendAccountCleanup = self.appendAccountCleanup
        let removeAccountCleanup = self.removeAccountCleanup
        Task {
            await barrier?.wait()
            do {
                try await purgeAccountData(target)
                if markerWasAppended {
                    try? removeAccountCleanup(target)
                }
            } catch {
                if !markerWasAppended {
                    try? appendAccountCleanup(target)
                }
            }
        }
    }

    private func startDeletionExitAndCleanup(
        _ target: AnalysisAccountCleanupTarget,
        markerWasAppended: Bool,
        requiresCredentialRetirementRetry: Bool = false,
        completeAccountExit: @escaping @MainActor () async -> Void
    ) {
        let purgeAccountData = self.purgeAccountData
        let appendAccountCleanup = self.appendAccountCleanup
        let removeAccountCleanup = self.removeAccountCleanup
        let userCore = self.userCore
        let sleep = self.sleep
        accountExitTaskSequence &+= 1
        let taskID = accountExitTaskSequence
        accountExitTasks[taskID] = Task { @MainActor [weak self] in
            await withTaskCancellationHandler {
                await completeAccountExit()
                guard !Task.isCancelled else { return }
                if requiresCredentialRetirementRetry {
                    var becameDurable = false
                    for attempt in 0..<3 {
                        if await userCore.retryPendingDeletedCredentialRetirement() {
                            becameDurable = true
                            break
                        }
                        guard attempt < 2 else { break }
                        do {
                            try await sleep(.seconds(1 << attempt))
                        } catch {
                            return
                        }
                    }
                    guard becameDurable else { return }
                }
                do {
                    try await purgeAccountData(target)
                    if markerWasAppended {
                        try? removeAccountCleanup(target)
                    }
                } catch {
                    if !markerWasAppended {
                        try? appendAccountCleanup(target)
                    }
                }
            } onCancel: {
                if !markerWasAppended {
                    try? appendAccountCleanup(target)
                }
            }
            self?.accountExitTasks[taskID] = nil
        }
    }

    private func finishDeletingAccountPresentation(if identity: UserSessionIdentity) {
        guard deletingAccountIdentity == identity else { return }
        deletingAccountIdentity = nil
        isDeletingAccount = false
    }

    private nonisolated static func notificationLifecycleGeneration(
        _ value: Any?
    ) -> UInt64? {
        if value is Bool { return nil }
        if let generation = value as? UInt64 { return generation }
        guard let number = value as? NSNumber,
              let generation = UInt64(number.stringValue),
              NSNumber(value: generation).compare(number) == .orderedSame else {
            return nil
        }
        return generation
    }

    private func publishAuthenticatedRoute(capturedIntent: UInt64) async -> Bool {
        guard let expectedLifecycleGeneration = await userCore
            .authenticatedAccountLifecycleGeneration() else {
            return false
        }
        await prepareAuthenticatedRoutePublication()
        guard !Task.isCancelled,
              capturedIntent == routeIntentGeneration,
              let validatedLifecycleGeneration = await userCore
                .authenticatedAccountLifecycleGeneration(),
              validatedLifecycleGeneration == expectedLifecycleGeneration,
              capturedIntent == routeIntentGeneration else {
            return false
        }

        activeAccountLifecycleGeneration = validatedLifecycleGeneration
        accountWorkIsFrozen = false
        isHoldingRegistrationSuccess = false
        terminalInvalidationHandled = false
        displayState = .networkWiring
        startBackgroundCurrentUserRefresh()
        return true
    }

    private func revealHeldAuthenticatedRoute(capturedIntent: UInt64) async -> Bool {
        guard isHoldingRegistrationSuccess,
              let expectedLifecycleGeneration = activeAccountLifecycleGeneration else {
            return false
        }
        await prepareAuthenticatedRoutePublication()
        guard !Task.isCancelled,
              capturedIntent == routeIntentGeneration,
              let validatedLifecycleGeneration = await userCore
                .authenticatedAccountLifecycleGeneration(),
              validatedLifecycleGeneration == expectedLifecycleGeneration else {
            return false
        }
        isHoldingRegistrationSuccess = false
        displayState = .networkWiring
        return true
    }

    private func applyRefreshOutcome(
        _ outcome: RefreshOutcome,
        flightID: UInt64
    ) {
        guard flightID == refreshFlightID else { return }
        let isFirstApplication = completedRefreshFlightID != flightID
        guard isFirstApplication else { return }
        completedRefreshFlightID = flightID
        refreshTask = nil
        let feedback = refreshFailureFeedback ?? .silent
        refreshFailureFeedback = nil
        switch outcome {
        case .published(let nextSnapshot, let identity):
            snapshot = nextSnapshot
            currentUser = CurrentUserPresentation(snapshot: nextSnapshot)
            currentIdentity = identity
            creditsNoticeCoordinator.setIdentity(identity)
        case .transientFailure:
            switch feedback {
            case .profile:
                presentToast(text: "Unable to refresh profile", style: .warning)
            case .accountAdmission:
                presentToast(
                    text: "Still loading your account. Please try again.",
                    style: .warning
                )
            case .silent:
                break
            }
        case .terminalInvalidation:
            enterAuthentication(reason: .terminalInvalidation)
        case .stale:
            break
        }
    }

    private func enterAuthentication(reason: UserSessionChangeReason?) {
        if reason == .terminalInvalidation, terminalInvalidationHandled {
            return
        }
        let wasHoldingRegistrationSuccess = isHoldingRegistrationSuccess
        let shouldResetAuthentication = reason != nil
            && (displayState != .loginRequired || wasHoldingRegistrationSuccess)
        routeIntentGeneration &+= 1
        refreshFlightID &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        refreshFailureFeedback = nil
        backgroundRefreshTask?.cancel()
        backgroundRefreshTask = nil
        activeAccountLifecycleGeneration = nil
        accountWorkIsFrozen = true
        deletingAccountIdentity = nil
        isDeletingAccount = false
        creditsNoticeCoordinator.setIdentity(nil)
        isHoldingRegistrationSuccess = false
        if shouldResetAuthentication {
            authenticationResetGeneration &+= 1
        }
        snapshot = nil
        currentUser = .placeholder
        currentIdentity = nil
        clearToast()
        displayState = .loginRequired
        terminalInvalidationHandled = reason == .terminalInvalidation
        if reason == .terminalInvalidation {
            presentToast(
                text: "Your session has expired. Please log in again.",
                style: .warning
            )
        }
    }

    private func clearToast() {
        toastID &+= 1
        toastTask?.cancel()
        toastTask = nil
        toast = nil
    }
}

@MainActor
private final class CreditsNoticeRefreshRelay {
    weak var state: AppSessionViewState?

    func refresh() async {
        _ = await state?.refreshCurrentUser(feedback: .silent)
    }
}

private actor AccountExitBarrier {
    private var isReleased = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isReleased else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        guard !isReleased else { return }
        isReleased = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}
