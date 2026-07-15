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
    func sleep(for duration: Duration) async
}

extension RecordingEntryGate: RecordingEntryGating {}
extension RecordingGuideStore: RecordingGuideMarking {}

struct SystemRecordingFlowSleeper: RecordingFlowSleeping {
    func sleep(for duration: Duration) async {
        try? await Task.sleep(for: duration)
    }
}

@MainActor
@Observable
final class RecordingFlow {
    typealias UserIDProvider = @Sendable () async -> String?
    typealias GateFactory = @Sendable (String) -> any RecordingEntryGating

    private static let contentFadeDuration = Duration.milliseconds(200)
    private static let pageTransitionDuration = Duration.milliseconds(250)

    private let userIDProvider: UserIDProvider
    private let gateFactory: GateFactory
    private let guideMarker: any RecordingGuideMarking
    private let orientationController: any RecordingOrientationControlling
    private let sleeper: any RecordingFlowSleeping

    private var source: RecordingSource?
    private var activeUserID: String?
    private var activeGate: (any RecordingEntryGating)?

    private(set) var route: RecordingRoute?
    private(set) var output: RecordingFlowOutput?
    private(set) var isTransitioning = false
    private(set) var isPageTransitioning = false
    private(set) var isContentVisible = false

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
        guard route == nil, !isTransitioning else { return }

        output = nil
        self.source = source
        route = .checking(source)
        await orientationController.prepareForPortraitEntry()

        guard let userID = await userIDProvider() else {
            await finishPortrait(with: .entryFailed(source))
            return
        }
        activeUserID = userID

        if source == .profile {
            await enterFullscreen(.guide(.tripod))
            return
        }

        let gate = gateFactory(userID)
        activeGate = gate
        await handleEntryDecision(await gate.begin(), nilOutput: .entryFailed(source))
    }

    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {
        guard case .permissionAlert = route,
              let gate = activeGate,
              source == .home else {
            return
        }

        switch action {
        case .cancel:
            route = .checking(.home)
            await gate.respondToPermissionAlert(.cancel)
            await finishPortrait(with: .returned(.home))
        case .openSettings:
            route = .openingSettings
            await gate.respondToPermissionAlert(.openSettings)
            guard route == .openingSettings else { return }
            route = .awaitingSettings
        }
    }

    func resumeAfterSettings() async {
        guard route == .awaitingSettings,
              let gate = activeGate else {
            return
        }

        route = .checking(.home)
        await handleEntryDecision(
            await gate.resumeAfterSettings(),
            nilOutput: .returned(.home)
        )
    }

    func closeGuide() async {
        guard case .guide = route, !isTransitioning else { return }
        isTransitioning = true
        await exitToSource()
        isTransitioning = false
    }

    func skipGuide() async {
        guard canSkipGuide, !isTransitioning else { return }
        isTransitioning = true
        await markGuideSeen()
        await completeGuide()
        isTransitioning = false
    }

    func advanceGuide() async {
        guard case let .guide(page) = route, !isTransitioning else { return }
        isTransitioning = true

        if page == .reminders {
            await markGuideSeen()
            await completeGuide()
        } else if let nextPage = RecordingGuidePage(rawValue: page.rawValue + 1) {
            isPageTransitioning = true
            route = .guide(nextPage)
            await sleeper.sleep(for: Self.pageTransitionDuration)
            isPageTransitioning = false
        }

        isTransitioning = false
    }

    func backGuide() async {
        guard case let .guide(page) = route,
              page != .tripod,
              !isTransitioning,
              let previousPage = RecordingGuidePage(rawValue: page.rawValue - 1) else {
            return
        }

        isTransitioning = true
        isPageTransitioning = true
        route = .guide(previousPage)
        await sleeper.sleep(for: Self.pageTransitionDuration)
        isPageTransitioning = false
        isTransitioning = false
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
        nilOutput: RecordingFlowOutput
    ) async {
        switch decision {
        case .showGuide:
            activeGate = nil
            await enterFullscreen(.guide(.tripod))
        case .enterCamera:
            activeGate = nil
            await enterFullscreen(.camera(.initializing))
        case .notEnoughStorage:
            await finishPortrait(with: .notEnoughStorage)
        case let .permissionAlert(alert):
            route = .permissionAlert(alert)
        case .cameraUnavailable:
            await finishPortrait(with: .cameraUnavailable)
        case .microphoneUnavailable:
            await finishPortrait(with: .microphoneUnavailable)
        case nil:
            await finishPortrait(with: nilOutput)
        }
    }

    private func enterFullscreen(_ destination: RecordingRoute) async {
        isTransitioning = true
        isContentVisible = false
        route = destination
        await Task.yield()
        await orientationController.enterLandscape()
        isContentVisible = true
        await sleeper.sleep(for: Self.contentFadeDuration)
        isTransitioning = false
    }

    private func completeGuide() async {
        guard let source else { return }
        switch source {
        case .home:
            route = .camera(.initializing)
            await sleeper.sleep(for: Self.contentFadeDuration)
        case .profile:
            await exitToSource()
        }
    }

    private func exitToSource() async {
        guard let source else { return }
        route = .exiting(source)
        isContentVisible = false
        await sleeper.sleep(for: Self.contentFadeDuration)
        await orientationController.leaveForPortrait()
        route = nil
        output = .returned(source)
        clearAttempt()
    }

    private func markGuideSeen() async {
        guard let activeUserID else { return }
        await guideMarker.markSeen(userID: activeUserID)
    }

    private func finishPortrait(with output: RecordingFlowOutput) async {
        await orientationController.leaveForPortrait()
        route = nil
        self.output = output
        clearAttempt()
    }

    private func clearAttempt() {
        source = nil
        activeUserID = nil
        activeGate = nil
        isPageTransitioning = false
        isContentVisible = false
    }
}
