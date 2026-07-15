import Foundation
import Observation

enum RecordingSource: Equatable, Sendable {
    case home
    case profile
}

enum RecordingGuidePage: Int, CaseIterable, Equatable, Sendable {
    case tripod
    case height
    case zoom
    case reminders
}

enum RecordingGuideTransitionDirection: Equatable, Sendable {
    case forward
    case backward
}

struct RecordingGuideTransition: Equatable, Sendable {
    let id: UInt
    let fromPage: RecordingGuidePage
    let toPage: RecordingGuidePage
    let direction: RecordingGuideTransitionDirection

    var duration: TimeInterval {
        RecordingDesign.Motion.guideTransitionDuration
    }

    func horizontalOffsets(at progress: Double) -> RecordingGuideTransitionOffsets {
        let progress = min(max(progress, 0), 1)
        switch direction {
        case .forward:
            return RecordingGuideTransitionOffsets(
                outgoing: -progress,
                incoming: 1 - progress
            )
        case .backward:
            return RecordingGuideTransitionOffsets(
                outgoing: progress,
                incoming: progress - 1
            )
        }
    }
}

struct RecordingGuideTransitionOffsets: Equatable, Sendable {
    let outgoing: Double
    let incoming: Double
}

enum RecordingCameraRoute: Equatable, Sendable {
    case initializing
    case preview
    case recording
    case exiting
}

enum RecordingRoute: Equatable, Sendable {
    case checking(RecordingSource)
    case permissionAlert(RecordingPermissionAlert)
    case openingSettings
    case awaitingSettings
    case guide(RecordingGuidePage)
    case camera(RecordingCameraRoute)
    case exiting(RecordingSource)
}

enum RecordingFlowOutput: Equatable, Sendable {
    case returned(RecordingSource)
    case entryFailed(RecordingSource)
    case notEnoughStorage
    case cameraUnavailable
    case microphoneUnavailable
}

protocol RecordingEntryGating: Sendable {
    func begin() async -> RecordingEntryDecision?
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async
    func resumeAfterSettings() async -> RecordingEntryDecision?
}

protocol RecordingGuideMarking: Sendable {
    func markSeen(userID: String) async
}

protocol RecordingFlowSleeping: Sendable {
    func sleep(for duration: Duration) async throws
}

extension RecordingEntryGate: RecordingEntryGating {}
extension RecordingGuideStore: RecordingGuideMarking {}

struct SystemRecordingFlowSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}

@MainActor
@Observable
final class RecordingFlow {
    typealias UserIDProvider = @Sendable () async -> String?
    typealias GateFactory = @Sendable (String) -> any RecordingEntryGating

    private static let contentFadeDuration = Duration.milliseconds(200)
    private let userIDProvider: UserIDProvider
    private let gateFactory: GateFactory
    private let guideMarker: any RecordingGuideMarking
    private let orientationController: any RecordingOrientationControlling
    private let sleeper: any RecordingFlowSleeping

    private var source: RecordingSource?
    private var activeUserID: String?
    private var activeGate: (any RecordingEntryGating)?
    private var attemptGeneration: UInt = 0
    private var guideTransitionSequence: UInt = 0
    private var guideTransitionAttemptGeneration: UInt?
    private var teardownTask: Task<Void, Never>?

    private(set) var route: RecordingRoute?
    private(set) var output: RecordingFlowOutput?
    private(set) var isTransitioning = false
    private(set) var isPageTransitioning = false
    private(set) var isContentVisible = false
    private(set) var guideTransition: RecordingGuideTransition?

    var isFullscreenPresented: Bool {
        switch route {
        case .guide, .camera, .exiting:
            true
        case .checking, .permissionAlert, .openingSettings, .awaitingSettings, nil:
            false
        }
    }

    var canSkipGuide: Bool {
        guard case let .guide(page) = route else { return false }
        return page != .reminders
    }

    var lockedLandscape: RecordingLandscapeOrientation {
        orientationController.lockedLandscape ?? .landscapeRight
    }

    var permissionAlert: RecordingPermissionAlert? {
        guard case let .permissionAlert(alert) = route else { return nil }
        return alert
    }

    init(
        userIDProvider: @escaping UserIDProvider,
        gateFactory: @escaping GateFactory,
        guideMarker: any RecordingGuideMarking,
        orientationController: any RecordingOrientationControlling,
        sleeper: any RecordingFlowSleeping
    ) {
        self.userIDProvider = userIDProvider
        self.gateFactory = gateFactory
        self.guideMarker = guideMarker
        self.orientationController = orientationController
        self.sleeper = sleeper
    }

    convenience init() {
        let guideStore = RecordingGuideStore()
        self.init(
            userIDProvider: {
                await UserCore.shared.currentIdentity()?.userID
            },
            gateFactory: { userID in
                RecordingEntryGate(
                    userID: userID,
                    capacityReader: SystemRecordingCapacityReader(),
                    permissionAuthorizer: SystemRecordingPermissionAuthorizer(),
                    capabilityChecker: RecordingCapabilityService(),
                    guideStateReader: guideStore,
                    settingsOpener: SystemRecordingSettingsOpener()
                )
            },
            guideMarker: guideStore,
            orientationController: RecordingOrientationController(),
            sleeper: SystemRecordingFlowSleeper()
        )
    }

    func start(source: RecordingSource) async {
        if let teardownTask {
            await teardownTask.value
            self.teardownTask = nil
            guard !Task.isCancelled else { return }
        }
        guard route == nil, !isTransitioning else { return }

        let generation = beginAttempt(source: source)
        output = nil
        route = .checking(source)
        do {
            try await orientationController.prepareForPortraitEntry()
        } catch {
            await finishPortrait(with: .entryFailed(source), generation: generation)
            return
        }
        guard await continueCurrentAttempt(generation, source: source) else { return }

        let userID = await userIDProvider()
        guard await continueCurrentAttempt(generation, source: source) else { return }
        guard let userID else {
            await finishPortrait(with: .entryFailed(source), generation: generation)
            return
        }
        activeUserID = userID

        if source == .profile {
            await enterFullscreen(.guide(.tripod), generation: generation, source: source)
            return
        }

        let gate = gateFactory(userID)
        activeGate = gate
        let decision = await gate.begin()
        guard await continueCurrentAttempt(generation, source: source) else { return }
        await handleEntryDecision(
            decision,
            nilOutput: .entryFailed(source),
            generation: generation,
            source: source
        )
    }

    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {
        guard case .permissionAlert = route,
              let gate = activeGate,
              source == .home else {
            return
        }
        let generation = attemptGeneration

        switch action {
        case .cancel:
            route = .checking(.home)
            await gate.respondToPermissionAlert(.cancel)
            guard await continueCurrentAttempt(generation, source: .home) else { return }
            await finishPortrait(with: .returned(.home), generation: generation)
        case .openSettings:
            route = .openingSettings
            await gate.respondToPermissionAlert(.openSettings)
            guard await continueCurrentAttempt(generation, source: .home),
                  route == .openingSettings else { return }
            route = .awaitingSettings
        }
    }

    func resumeAfterSettings() async {
        guard route == .awaitingSettings,
              let gate = activeGate else {
            return
        }
        let generation = attemptGeneration

        route = .checking(.home)
        let decision = await gate.resumeAfterSettings()
        guard await continueCurrentAttempt(generation, source: .home) else { return }
        await handleEntryDecision(
            decision,
            nilOutput: .returned(.home),
            generation: generation,
            source: .home
        )
    }

    func closeGuide() async {
        guard case .guide = route, !isTransitioning, let source else { return }
        let generation = attemptGeneration
        isTransitioning = true
        await exitToSource(generation: generation, source: source)
    }

    func skipGuide() async {
        guard canSkipGuide, !isTransitioning, let source else { return }
        let generation = attemptGeneration
        isTransitioning = true
        guard await markGuideSeen(generation: generation, source: source) else { return }
        await completeGuide(generation: generation, source: source)
        guard isCurrent(generation) else { return }
        isTransitioning = false
    }

    func advanceGuide() async {
        guard case let .guide(page) = route, !isTransitioning, let source else { return }
        let generation = attemptGeneration
        isTransitioning = true

        if page == .reminders {
            guard await markGuideSeen(generation: generation, source: source) else { return }
            await completeGuide(generation: generation, source: source)
        } else if let nextPage = RecordingGuidePage(rawValue: page.rawValue + 1) {
            guard transitionGuide(
                from: page,
                to: nextPage,
                direction: .forward,
                generation: generation
            ) else { return }
            return
        }

        guard isCurrent(generation) else { return }
        isTransitioning = false
    }

    func backGuide() async {
        guard case let .guide(page) = route,
              page != .tripod,
              !isTransitioning,
              source != nil,
              let previousPage = RecordingGuidePage(rawValue: page.rawValue - 1) else {
            return
        }

        let generation = attemptGeneration
        isTransitioning = true
        _ = transitionGuide(
            from: page,
            to: previousPage,
            direction: .backward,
            generation: generation
        )
    }

    func completeGuideTransition(id: UInt) {
        guard guideTransition?.id == id,
              guideTransitionAttemptGeneration == attemptGeneration else {
            return
        }
        guideTransition = nil
        guideTransitionAttemptGeneration = nil
        isPageTransitioning = false
        isTransitioning = false
    }

    func cancel() {
        guard source != nil || route != nil || isTransitioning else { return }

        invalidateAttempt()
        route = nil
        output = nil
        clearAttempt()

        let orientationController = orientationController
        teardownTask = Task { @MainActor in
            await orientationController.leaveForPortrait()
        }
    }

    func teardown() async {
        cancel()
        await teardownTask?.value
        teardownTask = nil
    }

    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        orientationController.recordRecentLandscape(orientation)
    }

    @discardableResult
    func consumeOutput() -> RecordingFlowOutput? {
        defer { output = nil }
        return output
    }

    private func handleEntryDecision(
        _ decision: RecordingEntryDecision?,
        nilOutput: RecordingFlowOutput,
        generation: UInt,
        source: RecordingSource
    ) async {
        guard isCurrent(generation) else { return }
        switch decision {
        case .showGuide:
            activeGate = nil
            await enterFullscreen(.guide(.tripod), generation: generation, source: source)
        case .enterCamera:
            activeGate = nil
            await enterFullscreen(.camera(.initializing), generation: generation, source: source)
        case .notEnoughStorage:
            await finishPortrait(with: .notEnoughStorage, generation: generation)
        case let .permissionAlert(alert):
            route = .permissionAlert(alert)
        case .cameraUnavailable:
            await finishPortrait(with: .cameraUnavailable, generation: generation)
        case .microphoneUnavailable:
            await finishPortrait(with: .microphoneUnavailable, generation: generation)
        case nil:
            await finishPortrait(with: nilOutput, generation: generation)
        }
    }

    private func enterFullscreen(
        _ destination: RecordingRoute,
        generation: UInt,
        source: RecordingSource
    ) async {
        guard isCurrent(generation) else { return }
        isTransitioning = true
        isContentVisible = false
        route = destination
        await Task.yield()
        guard await continueCurrentAttempt(generation, source: source) else { return }
        do {
            try await orientationController.enterLandscape()
        } catch {
            await failCurrentAttempt(generation, source: source)
            return
        }
        guard await continueCurrentAttempt(generation, source: source) else { return }
        isContentVisible = true
        do {
            try await sleeper.sleep(for: Self.contentFadeDuration)
        } catch {
            await failCurrentAttempt(generation, source: source)
            return
        }
        guard await continueCurrentAttempt(generation, source: source) else { return }
        isTransitioning = false
    }

    private func completeGuide(generation: UInt, source: RecordingSource) async {
        guard isCurrent(generation) else { return }
        switch source {
        case .home:
            route = .camera(.initializing)
            do {
                try await sleeper.sleep(for: Self.contentFadeDuration)
            } catch {
                await failCurrentAttempt(generation, source: source)
                return
            }
            _ = await continueCurrentAttempt(generation, source: source)
        case .profile:
            await exitToSource(generation: generation, source: source)
        }
    }

    private func exitToSource(generation: UInt, source: RecordingSource) async {
        guard isCurrent(generation) else { return }
        route = .exiting(source)
        isContentVisible = false
        do {
            try await sleeper.sleep(for: Self.contentFadeDuration)
        } catch {
            await failCurrentAttempt(generation, source: source)
            return
        }
        guard await continueCurrentAttempt(generation, source: source) else { return }
        await orientationController.leaveForPortrait()
        guard await continueCurrentAttempt(generation, source: source) else { return }
        route = nil
        output = .returned(source)
        completeAttempt()
    }

    private func markGuideSeen(generation: UInt, source: RecordingSource) async -> Bool {
        guard isCurrent(generation), let activeUserID else { return false }
        await guideMarker.markSeen(userID: activeUserID)
        return await continueCurrentAttempt(generation, source: source)
    }

    private func transitionGuide(
        from fromPage: RecordingGuidePage,
        to toPage: RecordingGuidePage,
        direction: RecordingGuideTransitionDirection,
        generation: UInt
    ) -> Bool {
        guard isCurrent(generation) else { return false }
        guideTransitionSequence &+= 1
        let transition = RecordingGuideTransition(
            id: guideTransitionSequence,
            fromPage: fromPage,
            toPage: toPage,
            direction: direction
        )
        guideTransition = transition
        guideTransitionAttemptGeneration = generation
        isPageTransitioning = true
        route = .guide(toPage)
        return true
    }

    private func finishPortrait(with output: RecordingFlowOutput, generation: UInt) async {
        guard isCurrent(generation) else { return }
        await orientationController.leaveForPortrait()
        guard isCurrent(generation) else { return }
        route = nil
        self.output = output
        completeAttempt()
    }

    private func continueCurrentAttempt(_ generation: UInt, source: RecordingSource) async -> Bool {
        guard isCurrent(generation) else { return false }
        guard !Task.isCancelled else {
            await failCurrentAttempt(generation, source: source)
            return false
        }
        return true
    }

    private func failCurrentAttempt(_ generation: UInt, source: RecordingSource) async {
        guard isCurrent(generation) else { return }
        await finishPortrait(with: .entryFailed(source), generation: generation)
    }

    private func beginAttempt(source: RecordingSource) -> UInt {
        invalidateAttempt()
        self.source = source
        return attemptGeneration
    }

    private func completeAttempt() {
        clearAttempt()
        invalidateAttempt()
    }

    private func invalidateAttempt() {
        attemptGeneration &+= 1
    }

    private func isCurrent(_ generation: UInt) -> Bool {
        attemptGeneration == generation
    }

    private func clearAttempt() {
        source = nil
        activeUserID = nil
        activeGate = nil
        guideTransition = nil
        guideTransitionAttemptGeneration = nil
        isPageTransitioning = false
        isContentVisible = false
        isTransitioning = false
    }
}
