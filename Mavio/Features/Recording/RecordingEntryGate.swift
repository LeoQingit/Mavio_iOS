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

    private enum State {
        case idle
        case checking
        case awaitingPermissionResponse
        case awaitingSettingsReturn
    }

    private let userID: String
    private let capacityReader: any RecordingCapacityReading
    private let permissionAuthorizer: any RecordingPermissionAuthorizing
    private let capabilityChecker: any RecordingCapabilityChecking
    private let guideStateReader: any RecordingGuideStateReading
    private let settingsOpener: any RecordingSettingsOpening
    private var state = State.idle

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
        state = .checking

        do {
            if let available = try await capacityReader.availableCapacityForImportantUsage(),
               available <= Self.minimumAvailableCapacityBytes {
                return finish(with: .notEnoughStorage)
            }
        } catch is CancellationError {
            state = .idle
            return nil
        } catch {
            // Capacity-read failures do not block entry.
        }

        var denied: Set<RecordingPermission> = []
        for permission in [RecordingPermission.camera, .microphone] {
            switch await permissionAuthorizer.authorizationStatus(for: permission) {
            case .allowed:
                break
            case .denied:
                denied.insert(permission)
            case .notDetermined:
                if !(await permissionAuthorizer.requestAccess(for: permission)) {
                    denied.insert(permission)
                }
            }
        }

        guard denied.isEmpty else {
            state = .awaitingPermissionResponse
            return .permissionAlert(Self.permissionAlert(for: denied))
        }
        return await capabilityAndGuideDecision()
    }

    func respondToPermissionAlert(_ action: RecordingPermissionAlertAction) async {
        guard state == .awaitingPermissionResponse else { return }
        switch action {
        case .cancel:
            state = .idle
        case .openSettings:
            state = .awaitingSettingsReturn
            await settingsOpener.openSettings()
        }
    }

    func resumeAfterSettings() async -> RecordingEntryDecision? {
        guard state == .awaitingSettingsReturn else { return nil }
        state = .checking

        let cameraAllowed = await permissionAuthorizer.authorizationStatus(for: .camera) == .allowed
        let microphoneAllowed = await permissionAuthorizer.authorizationStatus(for: .microphone) == .allowed
        guard cameraAllowed, microphoneAllowed else {
            state = .idle
            return nil
        }
        return await capabilityAndGuideDecision()
    }

    private func capabilityAndGuideDecision() async -> RecordingEntryDecision {
        switch await capabilityChecker.checkCapability() {
        case .cameraUnavailable:
            return finish(with: .cameraUnavailable)
        case .microphoneUnavailable:
            return finish(with: .microphoneUnavailable)
        case .supported:
            let decision: RecordingEntryDecision = await guideStateReader.hasSeenGuide(userID: userID)
                ? .enterCamera
                : .showGuide
            return finish(with: decision)
        }
    }

    private func finish(with decision: RecordingEntryDecision) -> RecordingEntryDecision {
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
