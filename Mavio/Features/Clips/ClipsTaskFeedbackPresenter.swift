import Foundation
import Observation

enum ClipsTaskFeedbackVisibility: Equatable, Sendable {
    case hidden
    case appearing
    case visible
    case disappearing
}

enum ClipsTaskCardContentTransition: Equatable, Sendable {
    case stable
    case crossfading
}

struct ClipsTaskCardState: Equatable, Identifiable, Sendable {
    enum Phase: Equatable, Sendable {
        case active
        case failed
    }

    let id: UUID
    let batch: ClipTaskBatch
    let item: ClipTaskItem
    let title: String
    let metadata: String
    let selectedClipCount: Int?
    let aggregateDuration: TimeInterval?
    let progress: Double
    let phase: Phase
}

struct ClipsToastState: Equatable, Identifiable, Sendable {
    let id: UUID
    let style: MavioToastStyle
    let copy: String

    static func success(_ copy: String, id: UUID = UUID()) -> Self {
        Self(id: id, style: .success, copy: copy)
    }

    static func failure(_ copy: String, id: UUID = UUID()) -> Self {
        Self(id: id, style: .warning, copy: copy)
    }
}

enum ClipsTaskCopy {
    static func success(for operation: ClipTaskOperation) -> String {
        switch operation {
        case .download, .stitch:
            "Saved to Photos"
        case .delete:
            "Deleted"
        }
    }

    static func failure(for operation: ClipTaskOperation) -> String {
        switch operation {
        case .download:
            "Download Failed"
        case .stitch:
            "Create Video Failed"
        case .delete:
            "Delete Failed"
        }
    }

    static func title(for batch: ClipTaskBatch, item: ClipTaskItem) -> String {
        batch.operation == .stitch ? "Creating video" : item.title
    }

    static func metadata(for batch: ClipTaskBatch, item: ClipTaskItem) -> String {
        if batch.operation == .stitch, let aggregateDuration = batch.aggregateDuration {
            return "\(batch.clipIDs.count) clips, \(ClipsFormatting.timestamp(seconds: aggregateDuration))"
        }
        let roundedDuration = Int(item.duration.rounded())
        let minutes = roundedDuration / 60
        let seconds = roundedDuration % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

protocol ClipsFeedbackClock: Sendable {
    func sleep(for duration: Duration) async throws
}

struct ContinuousClipsFeedbackClock: ClipsFeedbackClock {
    func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}

@MainActor
@Observable
final class ClipsTaskFeedbackPresenter {
    private enum PendingCardTerminal {
        case success(batchID: UUID, toast: ClipsToastState)
        case silentRemoval(batchID: UUID)
    }

    private static let cardFadeDelay = Duration.milliseconds(200)
    private static let cardContentFadeDelay = Duration.milliseconds(100)
    private static let cardMinimumVisibleDelay = Duration.milliseconds(600)
    private static let toastVisibleDelay = Duration.seconds(2)

    private let clock: any ClipsFeedbackClock
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var cardContentTask: Task<Void, Never>?
    @ObservationIgnored private var cardHoldTask: Task<Void, Never>?
    @ObservationIgnored private var cardRemovalTask: Task<Void, Never>?
    @ObservationIgnored private var terminalResolutionTask: Task<Void, Never>?
    @ObservationIgnored private var generation: UInt = 0
    @ObservationIgnored private var cardGeneration: UInt = 0
    @ObservationIgnored private var minimumCardHoldSatisfied = false
    @ObservationIgnored private var pendingTerminal: PendingCardTerminal?
    @ObservationIgnored private var itemsByOriginalBatchID: [UUID: [UUID: ClipTaskItem]] = [:]

    private(set) var card: ClipsTaskCardState?
    private(set) var toast: ClipsToastState?
    private(set) var cardVisibility: ClipsTaskFeedbackVisibility = .hidden
    private(set) var toastVisibility: ClipsTaskFeedbackVisibility = .hidden
    private(set) var cardContentTransition: ClipsTaskCardContentTransition = .stable
    private(set) var isToastCoolingDown = false
    private(set) var isKeyboardVisible = false
    private(set) var isContentObscured = false

    init(clock: any ClipsFeedbackClock = ContinuousClipsFeedbackClock()) {
        self.clock = clock
    }

    func consume(_ event: ClipTaskQueueEvent) {
        switch event {
        case let .batchStarted(batch, item):
            showActiveCard(for: batch, item: item)
        case let .itemChanged(batch, item, progress):
            updateCard(for: batch, item: item, progress: progress)
        case let .progress(batchID, progress):
            updateProgress(for: batchID, progress: progress)
        case .itemsCommitted:
            break
        case let .batchSucceeded(batch):
            handleSuccess(for: batch)
        case let .batchFailed(batch, _):
            handleFailure(for: batch)
        case let .photosPermissionDenied(batch):
            handleStop(for: batch.id)
        case let .batchStopped(batchID):
            handleStop(for: batchID)
        case .idle:
            handleIdle()
        }
    }

    func showToast(_ toast: ClipsToastState) {
        guard !isKeyboardVisible,
              self.toast == nil,
              !isToastCoolingDown
        else { return }

        self.toast = toast
        toastVisibility = .appearing
        let lifecycleGeneration = generation
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self, clock] in
            do {
                try await clock.sleep(for: MavioToastMotion.fadeDelay)
                guard let self, self.isCurrent(lifecycleGeneration) else { return }
                self.toastVisibility = .visible

                try await clock.sleep(for: Self.toastVisibleDelay)
                guard self.isCurrent(lifecycleGeneration) else { return }
                self.toastVisibility = .disappearing

                try await clock.sleep(for: MavioToastMotion.fadeDelay)
                guard self.isCurrent(lifecycleGeneration) else { return }
                self.toast = nil
                self.toastVisibility = .hidden
                self.isToastCoolingDown = true

                try await clock.sleep(for: MavioToastMotion.fadeDelay)
                guard self.isCurrent(lifecycleGeneration) else { return }
                self.isToastCoolingDown = false
                self.toastTask = nil
            } catch {
                return
            }
        }
    }

    func setKeyboardVisible(_ visible: Bool) {
        isKeyboardVisible = visible
    }

    func setContentObscured(_ obscured: Bool) {
        isContentObscured = obscured
    }

    func clear() {
        generation &+= 1
        toastTask?.cancel()
        cardContentTask?.cancel()
        cardHoldTask?.cancel()
        cardRemovalTask?.cancel()
        terminalResolutionTask?.cancel()
        toastTask = nil
        cardContentTask = nil
        cardHoldTask = nil
        cardRemovalTask = nil
        terminalResolutionTask = nil
        card = nil
        toast = nil
        cardVisibility = .hidden
        toastVisibility = .hidden
        cardContentTransition = .stable
        isToastCoolingDown = false
        isKeyboardVisible = false
        isContentObscured = false
        minimumCardHoldSatisfied = false
        pendingTerminal = nil
        itemsByOriginalBatchID.removeAll()
    }

    private func showActiveCard(for batch: ClipTaskBatch, item: ClipTaskItem) {
        cardRemovalTask?.cancel()
        cardRemovalTask = nil
        if let currentCard = card,
           currentCard.phase == .failed,
           currentCard.batch.originalBatchID != batch.originalBatchID {
            itemsByOriginalBatchID[currentCard.batch.originalBatchID] = nil
        }
        remember(item, for: batch)

        let nextCard = makeCard(batch: batch, item: item, progress: 0, phase: .active)
        if card == nil {
            showInitialCard(nextCard)
        } else {
            card = nextCard
            if cardVisibility == .disappearing {
                cardVisibility = .visible
            }
            beginCardContentCrossfade()
        }

        if case let .silentRemoval(batchID) = pendingTerminal, batchID != batch.id {
            pendingTerminal = nil
        }
        resolvePendingTerminalIfReady()
    }

    private func updateCard(for batch: ClipTaskBatch, item: ClipTaskItem, progress: Double) {
        guard let currentCard = card,
              currentCard.batch.id == batch.id,
              currentCard.phase == .active
        else { return }

        remember(item, for: batch)
        card = makeCard(batch: batch, item: item, progress: progress, phase: .active)
        beginCardContentCrossfade()
    }

    private func updateProgress(for batchID: UUID, progress: Double) {
        guard let currentCard = card,
              currentCard.batch.id == batchID,
              currentCard.phase == .active
        else { return }

        let normalizedProgress = min(max(progress, 0), 1)
        guard currentCard.progress != normalizedProgress else { return }

        card = ClipsTaskCardState(
            id: currentCard.id,
            batch: currentCard.batch,
            item: currentCard.item,
            title: currentCard.title,
            metadata: currentCard.metadata,
            selectedClipCount: currentCard.selectedClipCount,
            aggregateDuration: currentCard.aggregateDuration,
            progress: normalizedProgress,
            phase: currentCard.phase
        )
        beginCardContentCrossfade()
    }

    private func handleSuccess(for batch: ClipTaskBatch) {
        guard card?.batch.id == batch.id else { return }
        itemsByOriginalBatchID[batch.originalBatchID] = nil
        pendingTerminal = isKeyboardVisible
            ? .silentRemoval(batchID: batch.id)
            : .success(
                batchID: batch.id,
                toast: .success(ClipsTaskCopy.success(for: batch.operation))
            )
        scheduleTerminalResolution()
    }

    private func handleFailure(for batch: ClipTaskBatch) {
        guard let currentCard = card,
              currentCard.batch.originalBatchID == batch.originalBatchID
        else { return }

        pendingTerminal = nil
        cardRemovalTask?.cancel()
        cardRemovalTask = nil
        let failedItem = batch.clipIDs.lazy.compactMap {
            self.itemsByOriginalBatchID[batch.originalBatchID]?[$0]
        }.first ?? currentCard.item
        card = makeCard(batch: batch, item: failedItem, progress: currentCard.progress, phase: .failed)
        beginCardContentCrossfade()
        showToast(.failure(ClipsTaskCopy.failure(for: batch.operation)))
    }

    private func handleStop(for batchID: UUID) {
        guard let card, card.batch.id == batchID else { return }
        itemsByOriginalBatchID[card.batch.originalBatchID] = nil
        pendingTerminal = .silentRemoval(batchID: batchID)
        resolvePendingTerminalIfReady()
    }

    private func handleIdle() {
        guard let card, card.phase == .failed else { return }
        let batchID = card.batch.id
        itemsByOriginalBatchID[card.batch.originalBatchID] = nil
        pendingTerminal = .silentRemoval(batchID: batchID)
        resolvePendingTerminalIfReady()
    }

    private func showInitialCard(_ nextCard: ClipsTaskCardState) {
        cardGeneration &+= 1
        minimumCardHoldSatisfied = false
        card = nextCard
        cardVisibility = .appearing
        cardContentTransition = .stable
        let lifecycleGeneration = generation
        let displayedCardGeneration = cardGeneration

        cardHoldTask?.cancel()
        cardHoldTask = Task { @MainActor [weak self, clock] in
            do {
                try await clock.sleep(for: Self.cardFadeDelay)
                guard let self,
                      self.isCurrent(lifecycleGeneration),
                      self.cardGeneration == displayedCardGeneration,
                      self.card != nil
                else { return }
                self.cardVisibility = .visible

                try await clock.sleep(for: Self.cardMinimumVisibleDelay)
                guard self.isCurrent(lifecycleGeneration),
                      self.cardGeneration == displayedCardGeneration,
                      self.card != nil
                else { return }
                self.minimumCardHoldSatisfied = true
                self.cardHoldTask = nil
                self.resolvePendingTerminalIfReady()
            } catch {
                return
            }
        }
    }

    private func beginCardContentCrossfade() {
        cardContentTransition = .crossfading
        let lifecycleGeneration = generation
        let displayedCardGeneration = cardGeneration
        cardContentTask?.cancel()
        cardContentTask = Task { @MainActor [weak self, clock] in
            do {
                try await clock.sleep(for: Self.cardContentFadeDelay)
                guard let self,
                      self.isCurrent(lifecycleGeneration),
                      self.cardGeneration == displayedCardGeneration,
                      self.card != nil
                else { return }
                self.cardContentTransition = .stable
                self.cardContentTask = nil
            } catch {
                return
            }
        }
    }

    private func resolvePendingTerminalIfReady() {
        guard minimumCardHoldSatisfied, let pendingTerminal else { return }

        switch pendingTerminal {
        case let .success(batchID, toast):
            guard card?.batch.id == batchID else {
                self.pendingTerminal = nil
                showToast(toast)
                return
            }
            self.pendingTerminal = nil
            removeCurrentCard { [weak self] in
                self?.showToast(toast)
            }
        case let .silentRemoval(batchID):
            guard card?.batch.id == batchID else {
                self.pendingTerminal = nil
                return
            }
            self.pendingTerminal = nil
            removeCurrentCard()
        }
    }

    private func scheduleTerminalResolution() {
        let lifecycleGeneration = generation
        terminalResolutionTask?.cancel()
        terminalResolutionTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, self.isCurrent(lifecycleGeneration) else { return }
            self.terminalResolutionTask = nil
            self.resolvePendingTerminalIfReady()
        }
    }

    private func removeCurrentCard(afterRemoval: (@MainActor () -> Void)? = nil) {
        guard card != nil else {
            afterRemoval?()
            return
        }

        cardVisibility = .disappearing
        let lifecycleGeneration = generation
        let displayedCardGeneration = cardGeneration
        cardRemovalTask?.cancel()
        cardRemovalTask = Task { @MainActor [weak self, clock] in
            do {
                try await clock.sleep(for: Self.cardFadeDelay)
                guard let self,
                      self.isCurrent(lifecycleGeneration),
                      self.cardGeneration == displayedCardGeneration
                else { return }
                self.card = nil
                self.cardVisibility = .hidden
                self.cardContentTransition = .stable
                self.minimumCardHoldSatisfied = false
                self.cardRemovalTask = nil
                afterRemoval?()
            } catch {
                return
            }
        }
    }

    private func makeCard(
        batch: ClipTaskBatch,
        item: ClipTaskItem,
        progress: Double,
        phase: ClipsTaskCardState.Phase
    ) -> ClipsTaskCardState {
        .init(
            id: batch.id,
            batch: batch,
            item: item,
            title: ClipsTaskCopy.title(for: batch, item: item),
            metadata: ClipsTaskCopy.metadata(for: batch, item: item),
            selectedClipCount: batch.operation == .stitch ? batch.clipIDs.count : nil,
            aggregateDuration: batch.operation == .stitch ? batch.aggregateDuration : nil,
            progress: min(max(progress, 0), 1),
            phase: phase
        )
    }

    private func remember(_ item: ClipTaskItem, for batch: ClipTaskBatch) {
        itemsByOriginalBatchID[batch.originalBatchID, default: [:]][item.clipID] = item
    }

    private func isCurrent(_ lifecycleGeneration: UInt) -> Bool {
        generation == lifecycleGeneration && !Task.isCancelled
    }
}
