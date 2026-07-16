import Foundation

enum RecordingPermission: Hashable, Sendable {
    case camera
    case microphone
}

enum RecordingPermissionStatus: Sendable {
    case allowed
    case denied
    case notDetermined
}

enum RecordingCapabilityResult: Sendable {
    case supported
    case cameraUnavailable
    case microphoneUnavailable
}

protocol RecordingCapacityReading: Sendable {
    func availableCapacityForImportantUsage() async throws -> Int64?
}

protocol RecordingPermissionAuthorizing: Sendable {
    func authorizationStatus(for permission: RecordingPermission) async -> RecordingPermissionStatus
    func requestAccess(for permission: RecordingPermission) async -> Bool
}

protocol RecordingCapabilityChecking: Sendable {
    func checkCapability() async -> RecordingCapabilityResult
}

protocol RecordingConfigurationChecking: RecordingCapabilityChecking {
    func checkConfiguration() async -> RecordingConfigurationSelection
}

protocol RecordingGuideStateReading: Sendable {
    func hasSeenGuide(userID: String) async -> Bool
}

protocol RecordingSettingsOpening: Sendable {
    func openSettings() async
}

struct RecordingPermissionAlert: Equatable, Sendable {
    let title: String
    let message: String
    let cancelButtonTitle: String
    let settingsButtonTitle: String

    init(
        title: String,
        message: String,
        cancelButtonTitle: String = "Cancel",
        settingsButtonTitle: String = "Open Settings"
    ) {
        self.title = title
        self.message = message
        self.cancelButtonTitle = cancelButtonTitle
        self.settingsButtonTitle = settingsButtonTitle
    }
}

enum RecordingEntryDecision: Equatable, Sendable {
    case showGuide
    case enterCamera
    case notEnoughStorage
    case permissionAlert(RecordingPermissionAlert)
    case cameraUnavailable
    case microphoneUnavailable
}

enum RecordingPermissionAlertAction: Sendable {
    case cancel
    case openSettings
}

actor RecordingEntryGate {
    static let minimumAvailableCapacityBytes = Int64(512 * 1_024 * 1_024)

    private enum State: Equatable {
        case idle
        case checking(UUID)
        case awaitingPermissionResponse(UUID)
        case awaitingSettingsReturn(UUID)
    }

    private let userID: String
    private let capacityReader: any RecordingCapacityReading
    private let permissionAuthorizer: any RecordingPermissionAuthorizing
    private let capabilityChecker: any RecordingCapabilityChecking
    private let guideStateReader: any RecordingGuideStateReading
    private let settingsOpener: any RecordingSettingsOpening
    private var state = State.idle
    private var checkedConfiguration: RecordingConfiguration?

    init(
        userID: String,
        capacityReader: any RecordingCapacityReading,
        permissionAuthorizer: any RecordingPermissionAuthorizing,
        capabilityChecker: any RecordingCapabilityChecking,
        guideStateReader: any RecordingGuideStateReading,
        settingsOpener: any RecordingSettingsOpening
    ) {
        self.userID = userID
        self.capacityReader = capacityReader
        self.permissionAuthorizer = permissionAuthorizer
        self.capabilityChecker = capabilityChecker
        self.guideStateReader = guideStateReader
        self.settingsOpener = settingsOpener
    }

    func begin() async -> RecordingEntryDecision? {
        guard state == .idle else { return nil }
        checkedConfiguration = nil
        let attempt = UUID()
        state = .checking(attempt)

        do {
            let available = try await capacityReader.availableCapacityForImportantUsage()
            guard continueChecking(attempt) else { return nil }
            if let available,
               available <= Self.minimumAvailableCapacityBytes {
                return finish(with: .notEnoughStorage, attempt: attempt)
            }
        } catch is CancellationError {
            endAttemptIfCurrent(attempt)
            return nil
        } catch {
            // Capacity-read failures do not block entry.
            guard continueChecking(attempt) else { return nil }
        }

        var denied: Set<RecordingPermission> = []
        for permission in [RecordingPermission.camera, .microphone] {
            let status = await permissionAuthorizer.authorizationStatus(for: permission)
            guard continueChecking(attempt) else { return nil }
            switch status {
            case .allowed:
                break
            case .denied:
                denied.insert(permission)
            case .notDetermined:
                let allowed = await permissionAuthorizer.requestAccess(for: permission)
                guard continueChecking(attempt) else { return nil }
                if !allowed {
                    denied.insert(permission)
                }
            }
        }

        guard denied.isEmpty else {
            state = .awaitingPermissionResponse(attempt)
            return .permissionAlert(Self.permissionAlert(for: denied))
        }
        return await capabilityAndGuideDecision(attempt: attempt)
    }

    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {
        guard case let .awaitingPermissionResponse(attempt) = state else { return }
        switch action {
        case .cancel:
            state = .idle
        case .openSettings:
            state = .awaitingSettingsReturn(attempt)
            await settingsOpener.openSettings()
            if Task.isCancelled { endAttemptIfCurrent(attempt) }
        }
    }

    func resumeAfterSettings() async -> RecordingEntryDecision? {
        guard case let .awaitingSettingsReturn(attempt) = state else { return nil }
        state = .checking(attempt)

        let cameraAllowed = await permissionAuthorizer.authorizationStatus(for: .camera) == .allowed
        guard continueChecking(attempt) else { return nil }
        let microphoneAllowed = await permissionAuthorizer.authorizationStatus(for: .microphone) == .allowed
        guard continueChecking(attempt) else { return nil }
        guard cameraAllowed, microphoneAllowed else {
            state = .idle
            return nil
        }
        return await capabilityAndGuideDecision(attempt: attempt)
    }

    func selectedConfiguration() -> RecordingConfiguration? {
        checkedConfiguration
    }

    private func capabilityAndGuideDecision(attempt: UUID) async -> RecordingEntryDecision? {
        let capability: RecordingCapabilityResult
        if let checker = capabilityChecker as? any RecordingConfigurationChecking {
            switch await checker.checkConfiguration() {
            case let .supported(configuration):
                checkedConfiguration = configuration
                capability = .supported
            case let .unavailable(unavailable):
                checkedConfiguration = nil
                capability = unavailable
            }
        } else {
            capability = await capabilityChecker.checkCapability()
        }
        guard continueChecking(attempt) else { return nil }
        switch capability {
        case .cameraUnavailable:
            return finish(with: .cameraUnavailable, attempt: attempt)
        case .microphoneUnavailable:
            return finish(with: .microphoneUnavailable, attempt: attempt)
        case .supported:
            let hasSeenGuide = await guideStateReader.hasSeenGuide(userID: userID)
            guard continueChecking(attempt) else { return nil }
            let decision: RecordingEntryDecision = hasSeenGuide
                ? .enterCamera
                : .showGuide
            return finish(with: decision, attempt: attempt)
        }
    }

    private func continueChecking(_ attempt: UUID) -> Bool {
        if Task.isCancelled {
            endAttemptIfCurrent(attempt)
            return false
        }
        return state == .checking(attempt)
    }

    private func endAttemptIfCurrent(_ attempt: UUID) {
        switch state {
        case let .checking(current),
             let .awaitingPermissionResponse(current),
             let .awaitingSettingsReturn(current):
            guard current == attempt else { return }
            state = .idle
        case .idle:
            return
        }
    }

    private func finish(
        with decision: RecordingEntryDecision,
        attempt: UUID
    ) -> RecordingEntryDecision? {
        guard state == .checking(attempt) else { return nil }
        state = .idle
        return decision
    }

    private static func permissionAlert(
        for denied: Set<RecordingPermission>
    ) -> RecordingPermissionAlert {
        if denied == [.camera, .microphone] {
            return RecordingPermissionAlert(
                title: "Camera & Microphone Access Required",
                message: "Allow camera and microphone access in Settings to record your session."
            )
        }
        if denied.contains(.camera) {
            return RecordingPermissionAlert(
                title: "Camera Access Required",
                message: "Allow camera access in Settings to record your session."
            )
        }
        return RecordingPermissionAlert(
            title: "Microphone Access Required",
            message: "Allow microphone access in Settings to record your session."
        )
    }
}
