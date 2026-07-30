import Foundation
import Observation

enum RecordingSource: Equatable, Sendable {
    case home
    case profile
}

enum RecordingGuidePage: Int, CaseIterable, Equatable, Sendable {
    case mountItHigh
    case fillTheFrame
    case betterResults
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

    func opacities(at progress: Double) -> RecordingGuideTransitionOpacities {
        let progress = min(max(progress, 0), 1)
        return RecordingGuideTransitionOpacities(
            outgoing: 1 - progress,
            incoming: progress
        )
    }
}

struct RecordingGuideTransitionOpacities: Equatable, Sendable {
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

enum RecordingEntryPresentation: String, Equatable, Sendable {
    case notEnoughStorage = "Not Enough Storage"
    case cameraUnavailable = "Camera Unavailable"
    case microphoneUnavailable = "Microphone Unavailable"
    case recordingFailed = "Recording Failed"
}

struct RecordingFlowOutputDisposition: Equatable, Sendable {
    let source: RecordingSource
    let presentation: RecordingEntryPresentation?

    init(_ output: RecordingFlowOutput) {
        switch output {
        case let .returned(source):
            self.source = source
            presentation = nil
        case .notEnoughStorage:
            source = .home
            presentation = .notEnoughStorage
        case .cameraUnavailable:
            source = .home
            presentation = .cameraUnavailable
        case .microphoneUnavailable:
            source = .home
            presentation = .microphoneUnavailable
        case let .entryFailed(source):
            self.source = source
            presentation = .recordingFailed
        }
    }
}

struct RecordingCameraReadyAttempt: Equatable, Sendable {
    let id: UInt
    let orientation: RecordingLandscapeOrientation
}

protocol RecordingEntryGating: Sendable {
    func begin() async -> RecordingEntryDecision?
    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async
    func resumeAfterSettings() async -> RecordingEntryDecision?
    func selectedConfiguration() async -> RecordingConfiguration?
}

extension RecordingEntryGating {
    func selectedConfiguration() async -> RecordingConfiguration? { nil }
}

protocol RecordingGuideMarking: Sendable {
    func hasSeenGuide(userID: String) async -> Bool
    func setSeen(_ seen: Bool, userID: String) async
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
    typealias IdentityProvider = @Sendable () async -> UserSessionIdentity?
    typealias GateFactory = @Sendable (String) -> any RecordingEntryGating

    private static let contentFadeDuration = Duration.milliseconds(200)
    private let userIDProvider: UserIDProvider
    private let identityProvider: IdentityProvider?
    private let writeIdentityProvider: IdentityProvider?
    private let gateFactory: GateFactory
    private let guideMarker: any RecordingGuideMarking
    private let orientationController: any RecordingOrientationControlling
    private let sleeper: any RecordingFlowSleeping

    private var source: RecordingSource?
    private var activeUserID: String?
    private var activeIdentity: UserSessionIdentity?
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
    private(set) var cameraConfiguration: RecordingConfiguration?
    private(set) var cameraReadyAttempt: RecordingCameraReadyAttempt?
    private(set) var skipNextTime = false

    var cameraAttemptID: UInt? {
        guard case .camera = route else { return nil }
        return attemptGeneration
    }

    var guideFinalActionTitle: String {
        source == .profile ? "Done" : "Start"
    }

    var attemptVersion: UInt { attemptGeneration }

    var cameraIdentity: UserSessionIdentity? {
        guard case .camera = route else { return nil }
        return activeIdentity
    }

    var isFullscreenPresented: Bool {
        switch route {
        case .guide, .camera, .exiting:
            true
        case .checking, .permissionAlert, .openingSettings, .awaitingSettings, nil:
            false
        }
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
        identityProvider: IdentityProvider? = nil,
        writeIdentityProvider: IdentityProvider? = nil,
        gateFactory: @escaping GateFactory,
        guideMarker: any RecordingGuideMarking,
        orientationController: any RecordingOrientationControlling,
        sleeper: any RecordingFlowSleeping
    ) {
        self.userIDProvider = userIDProvider
        self.identityProvider = identityProvider
        self.writeIdentityProvider = writeIdentityProvider
        self.gateFactory = gateFactory
        self.guideMarker = guideMarker
        self.orientationController = orientationController
        self.sleeper = sleeper
    }

    convenience init(
        userCore: UserCore,
        gateFactory: @escaping GateFactory,
        guideMarker: any RecordingGuideMarking,
        orientationController: any RecordingOrientationControlling,
        sleeper: any RecordingFlowSleeping
    ) {
        self.init(
            userIDProvider: {
                await userCore.currentIdentity()?.userID
            },
            identityProvider: {
                return await userCore.currentIdentity()
            },
            writeIdentityProvider: {
                return await userCore.currentAccountWriteIdentity()
            },
            gateFactory: gateFactory,
            guideMarker: guideMarker,
            orientationController: orientationController,
            sleeper: sleeper
        )
    }

    convenience init(userCore: UserCore = .shared) {
        let guideStore = RecordingGuideStore()
        self.init(
            userCore: userCore,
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

        let userID: String?
        if let identityProvider {
            let admissionProvider = writeIdentityProvider ?? identityProvider
            guard let identity = await admissionProvider() else {
                await finishPortrait(with: .entryFailed(source), generation: generation)
                return
            }
            activeIdentity = identity
            userID = identity.userID
        } else {
            userID = await userIDProvider()
        }
        guard await continueCurrentAttempt(generation, source: source) else { return }
        guard let userID else {
            await finishPortrait(with: .entryFailed(source), generation: generation)
            return
        }
        activeUserID = userID
        skipNextTime = await guideMarker.hasSeenGuide(userID: userID)
        guard await continueCurrentAttempt(generation, source: source) else { return }

        if source == .profile {
            await enterFullscreen(.guide(.mountItHigh), generation: generation, source: source)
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

    func setSkipNextTime(_ selected: Bool) {
        guard route == .guide(.betterResults), !isTransitioning else { return }
        skipNextTime = selected
    }

    func advanceGuide() async {
        guard case let .guide(page) = route, !isTransitioning, let source else { return }
        let generation = attemptGeneration
        isTransitioning = true

        if page == .betterResults {
            guard await persistGuidePreference(generation: generation, source: source) else {
                return
            }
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
              page != .mountItHigh,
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

    func completeCameraTransition() async {
        guard case .camera = route, let source else { return }
        let generation = attemptGeneration
        isContentVisible = false
        await orientationController.leaveForPortrait()
        guard isCurrent(generation), self.source == source else { return }
        route = nil
        completeAttempt()
    }

    func releaseIdleTimer() {
        orientationController.releaseIdleTimer()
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
            cameraConfiguration = await activeGate?.selectedConfiguration()
            guard await continueCurrentAttempt(generation, source: source) else { return }
            activeGate = nil
            await enterFullscreen(.guide(.mountItHigh), generation: generation, source: source)
        case .enterCamera:
            cameraConfiguration = await activeGate?.selectedConfiguration()
            guard await continueCurrentAttempt(generation, source: source) else { return }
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
        if case .camera = destination {
            guard let orientation = orientationController.lockedLandscape else {
                await failCurrentAttempt(generation, source: source)
                return
            }
            cameraReadyAttempt = RecordingCameraReadyAttempt(
                id: generation,
                orientation: orientation
            )
        }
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
            guard let orientation = orientationController.lockedLandscape else {
                await failCurrentAttempt(generation, source: source)
                return
            }
            cameraReadyAttempt = RecordingCameraReadyAttempt(
                id: generation,
                orientation: orientation
            )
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

    private func persistGuidePreference(
        generation: UInt,
        source: RecordingSource
    ) async -> Bool {
        guard isCurrent(generation), let activeUserID else { return false }
        await guideMarker.setSeen(skipNextTime, userID: activeUserID)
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
        if let activeIdentity, let identityProvider,
           await identityProvider() != activeIdentity {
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
        activeIdentity = nil
        activeGate = nil
        cameraConfiguration = nil
        cameraReadyAttempt = nil
        guideTransition = nil
        guideTransitionAttemptGeneration = nil
        isPageTransitioning = false
        isContentVisible = false
        isTransitioning = false
        skipNextTime = false
    }
}

enum RecordingApplicationPhase: Equatable, Sendable {
    case active
    case inactive
    case background
}

@MainActor
@Observable
final class RecordingIntegrationController {
    typealias IdentityProvider = @Sendable () async -> UserSessionIdentity?
    typealias CameraFactory = @MainActor (
        RecordingConfiguration,
        RecordingLandscapeOrientation,
        UserSessionIdentity
    ) -> CameraViewModel
    typealias BeginRecordedPreparation = @MainActor (CameraUploadPreparation) async throws -> UUID
    typealias ShowHome = @MainActor () -> Void
    typealias ShowUpload = @MainActor (UUID) -> Void
    typealias PresentToast = @MainActor (CameraToast) -> Void
    typealias LifecycleAction = @MainActor () -> Void
    typealias ToastSleep = @Sendable (Duration) async throws -> Void

    static let toastVisibleDuration = Duration.seconds(2)
    static let toastDuration = MavioToastMotion.fadeDelay + toastVisibleDuration

    private let flow: RecordingFlow
    private let identityProvider: IdentityProvider
    private let cameraFactory: CameraFactory
    private let beginRecordedPreparation: BeginRecordedPreparation
    private let showHome: ShowHome
    private let showUpload: ShowUpload
    private let presentToast: PresentToast
    private let coordinatorDidEnterBackground: LifecycleAction
    private let coordinatorDidBecomeActive: LifecycleAction
    private let toastSleep: ToastSleep

    private var cameraAttemptID: UInt?
    private var cameraIdentity: UserSessionIdentity?
    private var cameraSynchronizationClaim: RecordingCameraReadyAttempt?
    private var handledCameraAttemptID: UInt?
    private var applicationIsActive = true
    private var toastGeneration: UInt = 0
    private var toastTask: Task<Void, Never>?

    private(set) var cameraViewModel: CameraViewModel?
    private(set) var presentedToast: String?

    init(
        flow: RecordingFlow,
        identityProvider: @escaping IdentityProvider,
        cameraFactory: @escaping CameraFactory,
        beginRecordedPreparation: @escaping BeginRecordedPreparation,
        showHome: @escaping ShowHome,
        showUpload: @escaping ShowUpload,
        presentToast: @escaping PresentToast,
        coordinatorDidEnterBackground: @escaping LifecycleAction,
        coordinatorDidBecomeActive: @escaping LifecycleAction,
        toastSleep: @escaping ToastSleep = { duration in try await Task.sleep(for: duration) }
    ) {
        self.flow = flow
        self.identityProvider = identityProvider
        self.cameraFactory = cameraFactory
        self.beginRecordedPreparation = beginRecordedPreparation
        self.showHome = showHome
        self.showUpload = showUpload
        self.presentToast = presentToast
        self.coordinatorDidEnterBackground = coordinatorDidEnterBackground
        self.coordinatorDidBecomeActive = coordinatorDidBecomeActive
        self.toastSleep = toastSleep
    }

    func synchronizeCameraRoute() async {
        guard let readyAttempt = flow.cameraReadyAttempt,
              flow.cameraAttemptID == readyAttempt.id else { return }
        let attemptID = readyAttempt.id
        if cameraAttemptID == attemptID, cameraViewModel != nil { return }
        guard cameraSynchronizationClaim != readyAttempt else { return }
        cameraSynchronizationClaim = readyAttempt
        guard let configuration = flow.cameraConfiguration else {
            cameraSynchronizationClaim = nil
            await finishWithoutCamera(toast: .cameraUnavailable)
            return
        }
        let identity = await identityProvider()
        guard cameraSynchronizationClaim == readyAttempt else { return }
        guard !Task.isCancelled,
              let identity,
              flow.cameraIdentity.map({ $0 == identity }) ?? true,
              flow.cameraReadyAttempt == readyAttempt else {
            cameraSynchronizationClaim = nil
            await finishStaleOutput()
            return
        }

        let model = cameraFactory(configuration, readyAttempt.orientation, identity)
        guard cameraSynchronizationClaim == readyAttempt,
              flow.cameraReadyAttempt == readyAttempt else {
            model.hostDidDisappear()
            return
        }
        cameraAttemptID = attemptID
        cameraIdentity = identity
        handledCameraAttemptID = nil
        cameraViewModel = model
        cameraSynchronizationClaim = nil
        if !applicationIsActive {
            model.sceneDidEnterBackground()
        }
    }

    func handleCameraOutput(
        _ output: CameraNavigationOutput,
        from model: CameraViewModel
    ) async {
        guard model === cameraViewModel,
              let attemptID = cameraAttemptID,
              handledCameraAttemptID != attemptID,
              let capturedIdentity = cameraIdentity else {
            return
        }
        handledCameraAttemptID = attemptID

        guard await identityProvider() == capturedIdentity,
              flow.cameraAttemptID == attemptID else {
            await finishStaleOutput()
            return
        }

        switch output {
        case let .home(toast):
            await flow.completeCameraTransition()
            guard model === cameraViewModel,
                  cameraAttemptID == attemptID,
                  cameraIdentity == capturedIdentity,
                  await identityProvider() == capturedIdentity else {
                clearCamera()
                showHome()
                return
            }
            clearCamera()
            showHome()
            if let toast { present(toast) }
        case let .upload(preparation, toast):
            guard preparation.reservation.identity == capturedIdentity else {
                await finishStaleOutput()
                return
            }
            let sessionID = preparation.draftPaths.draft.sessionID
            let transitionedAttemptVersion = attemptID &+ 1
            await flow.completeCameraTransition()
            guard model === cameraViewModel,
                  cameraAttemptID == attemptID,
                  cameraIdentity == capturedIdentity,
                  await identityProvider() == capturedIdentity,
                  flow.attemptVersion == transitionedAttemptVersion else {
                let flowAttemptRemainsCurrent = flow.attemptVersion == transitionedAttemptVersion
                if model === cameraViewModel { clearCamera() }
                if flowAttemptRemainsCurrent { showHome() }
                return
            }
            showUpload(sessionID)
            if let toast { present(toast) }
            await Task.yield()
            do {
                let preparedSessionID = try await beginRecordedPreparation(preparation)
                guard preparedSessionID == sessionID,
                      model === cameraViewModel,
                      cameraAttemptID == attemptID,
                      cameraIdentity == capturedIdentity,
                      await identityProvider() == capturedIdentity,
                      flow.attemptVersion == transitionedAttemptVersion else {
                    if model === cameraViewModel { clearCamera() }
                    return
                }
                clearCamera()
            } catch {
                let currentIdentity = await identityProvider()
                let remainsCurrent = model === cameraViewModel
                    && cameraAttemptID == attemptID
                    && cameraIdentity == capturedIdentity
                    && currentIdentity == capturedIdentity
                    && flow.attemptVersion == transitionedAttemptVersion
                if model === cameraViewModel { clearCamera() }
                if remainsCurrent {
                    showHome()
                    present(CameraToast.recordingFailed)
                }
            }
        }
    }

    func applicationPhaseChanged(_ phase: RecordingApplicationPhase) {
        switch phase {
        case .active:
            guard !applicationIsActive else { return }
            applicationIsActive = true
            coordinatorDidBecomeActive()
            cameraViewModel?.sceneDidBecomeActive()
        case .inactive, .background:
            guard applicationIsActive else { return }
            applicationIsActive = false
            cameraViewModel?.sceneDidEnterBackground()
            coordinatorDidEnterBackground()
        }
    }

    func cancel() async {
        cameraViewModel?.hostDidDisappear()
        clearCamera()
        clearToast()
        await flow.teardown()
    }

    func present(_ toast: CameraToast) {
        scheduleToast(toast.rawValue)
        presentToast(toast)
    }

    func present(_ presentation: RecordingEntryPresentation) {
        scheduleToast(presentation.rawValue)
    }

    func dismissToast() {
        clearToast()
    }

    func recordingRouteChanged(_ route: RecordingRoute?) {
        if route != nil { clearToast() }
    }

    func consumeFlowOutput() -> RecordingFlowOutputDisposition? {
        flow.consumeOutput().map(RecordingFlowOutputDisposition.init)
    }

    private func finishWithoutCamera(toast: CameraToast) async {
        await flow.completeCameraTransition()
        clearCamera()
        showHome()
        present(toast)
    }

    private func finishStaleOutput() async {
        await flow.completeCameraTransition()
        clearCamera()
        showHome()
    }

    private func clearCamera() {
        cameraViewModel = nil
        cameraAttemptID = nil
        cameraIdentity = nil
        cameraSynchronizationClaim = nil
    }

    private func scheduleToast(_ text: String) {
        clearToast()
        presentedToast = text
        let generation = toastGeneration
        toastTask = Task { @MainActor [weak self, toastSleep] in
            do {
                try await toastSleep(Self.toastDuration)
            } catch {
                return
            }
            guard let self, toastGeneration == generation else { return }
            presentedToast = nil
            toastTask = nil
        }
    }

    private func clearToast() {
        toastGeneration &+= 1
        toastTask?.cancel()
        toastTask = nil
        presentedToast = nil
    }
}

@MainActor
struct ProductionCameraViewModelFactory {
    let coordinator: AnalysisSessionCoordinator
    let releaseIdleTimer: @MainActor () -> Void

    func make(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation,
        identity: UserSessionIdentity
    ) -> CameraViewModel {
        let reservationRequestID = UUID()
        let outputResolver = RecordingDraftOutputResolver()
        let graph = CameraCaptureGraph { draft in
            outputResolver.outputURL(for: draft)
        }
        let capture = CameraCaptureController(graph: graph)
        return CameraViewModel(
            capture: capture,
            configuration: configuration,
            orientation: orientation,
            identity: identity,
            storage: SystemRecordingCapacityReader(),
            analysis: CameraAnalysisOperations(
                beginReservation: { [coordinator] in
                    await coordinator.beginCameraReservation(
                        requestID: reservationRequestID,
                        expectedIdentity: identity
                    )
                },
                cancelReservation: { [coordinator] reservation in
                    coordinator.cancelCameraReservation(reservation)
                },
                createDraft: { [coordinator] startedAt, identity in
                    let paths = try await coordinator.createRecordingDraft(
                        startedAt: startedAt,
                        identity: identity
                    )
                    outputResolver.register(paths)
                    return paths
                },
                removeDraft: { [coordinator] paths, identity in
                    await coordinator.removeRecordingDraft(
                        paths,
                        expectedIdentity: identity
                    )
                },
                discardDraft: { [coordinator] paths, identity in
                    await coordinator.discardRecordingDraft(
                        paths,
                        expectedIdentity: identity
                    )
                }
            ),
            releaseIdleTimer: releaseIdleTimer
        )
    }
}

@MainActor
private final class RecordingDraftOutputResolver {
    private var pathsBySessionID: [UUID: RecordingDraftPaths] = [:]

    func register(_ paths: RecordingDraftPaths) {
        pathsBySessionID[paths.draft.sessionID] = paths
    }

    func outputURL(for draft: RecordingDraft) -> URL {
        guard let paths = pathsBySessionID[draft.sessionID],
              paths.draft == draft else {
            preconditionFailure("Recording Draft output was not registered")
        }
        return paths.output
    }
}
