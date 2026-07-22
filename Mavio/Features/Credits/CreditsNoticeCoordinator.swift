import Foundation
import MavioNetwork

@MainActor
final class CreditsNoticeCoordinator: ObservableObject {
    enum SceneActivity: Equatable {
        case active
        case inactive
        case background
    }

    enum PresentationBlocker: Hashable {
        case recording
        case clipsPlayback
        case accountDeletionConfirmation
        case sessionDeletionConfirmation
    }

    typealias FetchNotice = @Sendable () async throws -> CreditNoticeView?
    typealias MarkRead = @Sendable (String) async throws -> Void
    typealias RefreshCurrentUser = @Sendable () async throws -> Void
    typealias Now = @Sendable () -> Duration
    typealias SleepUntil = @Sendable (Duration) async throws -> Void

    private let fetchNotice: FetchNotice
    private let markRead: MarkRead
    private let refreshCurrentUser: RefreshCurrentUser
    private let now: Now
    private let sleepUntil: SleepUntil
    private var identity: UserSessionIdentity?
    private var sceneActivity = SceneActivity.inactive
    private var pollingSuspendedIdentity: UserSessionIdentity?
    private var loopTask: Task<Void, Never>?
    private var fetchTask: Task<Result<CreditNoticeView?, Error>, Never>?
    private var fetchFlightID: UInt64 = 0
    private var accountEpoch: UInt64 = 0
    private var seenIDs: Set<String> = []
    private var blockers: Set<PresentationBlocker> = []
    private var pendingBanner: (notice: CreditNoticeView, identity: UserSessionIdentity)?
    private var fullyVisibleIDs: Set<String> = []
    private var pendingAcknowledgementIDs: Set<String> = []
    private var acknowledgementTasks: [String: Task<Void, Never>] = [:]
    private var refreshTasks: [String: Task<Void, Never>] = [:]

    @Published private(set) var banner: CreditNoticeView?

    init(
        fetchNotice: @escaping FetchNotice = {
            try await MavioAPIClient.send(MavioUserAPI.creditNotice())
        },
        markRead: @escaping MarkRead = { id in
            _ = try await MavioAPIClient.send(MavioUserAPI.markCreditNoticeRead(id: id))
        },
        refreshCurrentUser: @escaping RefreshCurrentUser,
        now: @escaping Now = { .zero },
        sleepUntil: SleepUntil? = nil
    ) {
        self.fetchNotice = fetchNotice
        self.markRead = markRead
        self.refreshCurrentUser = refreshCurrentUser
        self.now = now
        self.sleepUntil = sleepUntil ?? { deadline in
            try await Task.sleep(for: max(.zero, deadline - now()))
        }
    }

    deinit {
        loopTask?.cancel()
        fetchTask?.cancel()
        acknowledgementTasks.values.forEach { $0.cancel() }
        refreshTasks.values.forEach { $0.cancel() }
    }

    func setSceneActivity(_ activity: SceneActivity) {
        guard sceneActivity != activity else { return }
        sceneActivity = activity
        if activity != .active {
            fetchFlightID &+= 1
            fetchTask?.cancel()
            fetchTask = nil
        }
        if activity == .active {
            retryPendingAcknowledgements()
        }
        restartLoopIfPossible()
    }

    func setIdentity(_ identity: UserSessionIdentity?) {
        guard self.identity != identity else { return }
        accountEpoch &+= 1
        fetchFlightID &+= 1
        fetchTask?.cancel()
        fetchTask = nil
        acknowledgementTasks.values.forEach { $0.cancel() }
        acknowledgementTasks.removeAll()
        refreshTasks.values.forEach { $0.cancel() }
        refreshTasks.removeAll()
        self.identity = identity
        pollingSuspendedIdentity = nil
        seenIDs.removeAll()
        fullyVisibleIDs.removeAll()
        pendingAcknowledgementIDs.removeAll()
        banner = nil
        pendingBanner = nil
        restartLoopIfPossible()
    }

    func setPollingSuspended(
        _ isSuspended: Bool,
        for identity: UserSessionIdentity
    ) {
        guard self.identity == identity else { return }
        if isSuspended {
            pollingSuspendedIdentity = identity
            fetchFlightID &+= 1
            fetchTask?.cancel()
            fetchTask = nil
        } else {
            guard pollingSuspendedIdentity == identity else { return }
            pollingSuspendedIdentity = nil
        }
        restartLoopIfPossible()
    }

    func setBlocker(_ blocker: PresentationBlocker, isBlocked: Bool) {
        if isBlocked {
            blockers.insert(blocker)
        } else {
            blockers.remove(blocker)
            presentPendingBannerIfPossible()
        }
    }

    func dismissBanner(id: String) {
        guard banner?.id == id else { return }
        banner = nil
        presentPendingBannerIfPossible()
    }

    func bannerDidBecomeFullyVisible(id: String) {
        guard banner?.id == id,
              let identity,
              fullyVisibleIDs.insert(id).inserted else { return }
        pendingAcknowledgementIDs.insert(id)
        startAcknowledgement(id: id, identity: identity, epoch: accountEpoch)

        let refreshCurrentUser = self.refreshCurrentUser
        let epoch = accountEpoch
        refreshTasks[id]?.cancel()
        refreshTasks[id] = Task { @MainActor [weak self] in
            try? await refreshCurrentUser()
            guard let self, accountEpoch == epoch else { return }
            refreshTasks[id] = nil
        }
    }

    func waitForFetchForTesting() async {
        _ = await fetchTask?.value
        await Task.yield()
    }

    private func restartLoopIfPossible() {
        loopTask?.cancel()
        loopTask = nil
        guard sceneActivity == .active,
              let identity,
              pollingSuspendedIdentity != identity else { return }
        let now = self.now
        let sleepUntil = self.sleepUntil
        let capturedIdentity = identity
        let capturedEpoch = accountEpoch
        loopTask = Task { @MainActor [weak self] in
            do {
                while !Task.isCancelled {
                    await self?.performFetch(
                        identity: capturedIdentity,
                        epoch: capturedEpoch
                    )
                    try Task.checkCancellation()
                    try await sleepUntil(now() + .seconds(60))
                }
            } catch {}
        }
    }

    private func performFetch(identity: UserSessionIdentity?, epoch: UInt64) async {
        guard let identity,
              self.identity == identity,
              accountEpoch == epoch,
              sceneActivity == .active,
              pollingSuspendedIdentity != identity else { return }

        let task: Task<Result<CreditNoticeView?, Error>, Never>
        let flightID: UInt64
        if let current = fetchTask {
            task = current
            flightID = fetchFlightID
        } else {
            fetchFlightID &+= 1
            flightID = fetchFlightID
            let fetchNotice = self.fetchNotice
            task = Task {
                do { return .success(try await fetchNotice()) }
                catch { return .failure(error) }
            }
            fetchTask = task
        }

        let result = await task.value
        guard fetchFlightID == flightID else { return }
        fetchTask = nil
        guard !Task.isCancelled,
              self.identity == identity,
              accountEpoch == epoch,
              sceneActivity == .active,
              pollingSuspendedIdentity != identity,
              case .success(let notice) = result,
              let notice,
              !seenIDs.contains(notice.id),
              banner == nil,
              pendingBanner == nil else { return }
        seenIDs.insert(notice.id)
        if blockers.isEmpty, banner == nil {
            banner = notice
        } else {
            pendingBanner = (notice, identity)
        }
    }

    private func presentPendingBannerIfPossible() {
        guard blockers.isEmpty,
              banner == nil,
              let pendingBanner,
              pendingBanner.identity == identity else { return }
        self.pendingBanner = nil
        banner = pendingBanner.notice
    }

    private func retryPendingAcknowledgements() {
        guard let identity else { return }
        let epoch = accountEpoch
        for id in pendingAcknowledgementIDs {
            startAcknowledgement(id: id, identity: identity, epoch: epoch)
        }
    }

    private func startAcknowledgement(
        id: String,
        identity: UserSessionIdentity,
        epoch: UInt64
    ) {
        guard acknowledgementTasks[id] == nil else { return }
        let markRead = self.markRead
        acknowledgementTasks[id] = Task { @MainActor [weak self] in
            let succeeded: Bool
            do {
                try await markRead(id)
                succeeded = true
            } catch {
                succeeded = false
            }
            guard let self,
                  self.identity == identity,
                  accountEpoch == epoch else { return }
            acknowledgementTasks[id] = nil
            if succeeded {
                pendingAcknowledgementIDs.remove(id)
            }
        }
    }
}
