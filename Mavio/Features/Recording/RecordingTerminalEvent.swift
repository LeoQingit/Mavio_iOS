import CoreMedia
import Foundation

enum RecordingTerminalReason: CaseIterable, Equatable, Sendable {
    case userStop
    case closeDiscard
    case background
    case lock
    case lowStorage
    case criticalThermal
    case runtimeError
    case mediaServicesReset
    case microphoneLoss
    case writerFailure
    case startupFailure
}

enum RecordingPersistenceIntent: Equatable, Sendable {
    case preserve
    case discard
    case preserveIfValid
}

enum RecordingHapticIntent: Equatable, Sendable {
    case light
    case none
}

enum RecordingNavigationIntent: Equatable, Sendable {
    case upload
    case home
    case uploadIfValidOtherwiseHome
}

enum RecordingToastIntent: Equatable, Sendable {
    case none
    case recordingStopped
    case recordingStoppedLowStorage
    case recordingStoppedDeviceTooHot
    case recordingFailed
    case recordingStoppedIfValidOtherwiseRecordingFailed
}

struct RecordingTerminalEvent: Equatable, Sendable {
    let reason: RecordingTerminalReason
    let persistence: RecordingPersistenceIntent
    let haptic: RecordingHapticIntent
    let navigation: RecordingNavigationIntent
    let toast: RecordingToastIntent

    init(
        reason: RecordingTerminalReason,
        persistence: RecordingPersistenceIntent,
        haptic: RecordingHapticIntent,
        navigation: RecordingNavigationIntent,
        toast: RecordingToastIntent
    ) {
        self.reason = reason
        self.persistence = persistence
        self.haptic = haptic
        self.navigation = navigation
        self.toast = toast
    }

    init(reason: RecordingTerminalReason) {
        switch reason {
        case .userStop:
            self.init(
                reason: reason,
                persistence: .preserve,
                haptic: .light,
                navigation: .upload,
                toast: .none
            )
        case .closeDiscard:
            self.init(
                reason: reason,
                persistence: .discard,
                haptic: .none,
                navigation: .home,
                toast: .none
            )
        case .background, .lock:
            self.init(
                reason: reason,
                persistence: .preserveIfValid,
                haptic: .none,
                navigation: .uploadIfValidOtherwiseHome,
                toast: .none
            )
        case .lowStorage:
            self.init(
                reason: reason,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStoppedLowStorage
            )
        case .criticalThermal:
            self.init(
                reason: reason,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStoppedDeviceTooHot
            )
        case .runtimeError, .mediaServicesReset, .writerFailure:
            self.init(
                reason: reason,
                persistence: .preserveIfValid,
                haptic: .none,
                navigation: .uploadIfValidOtherwiseHome,
                toast: .recordingStoppedIfValidOtherwiseRecordingFailed
            )
        case .microphoneLoss:
            self.init(
                reason: reason,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStopped
            )
        case .startupFailure:
            self.init(
                reason: reason,
                persistence: .discard,
                haptic: .none,
                navigation: .home,
                toast: .recordingFailed
            )
        }
    }
}

final class RecordingTerminalEventArbiter: @unchecked Sendable {
    private let lock = NSLock()
    private var event: RecordingTerminalEvent?
    private var commonStartHostTime: CMTime?

    var state: RecordingCaptureBoundaryState {
        lock.withLock {
            RecordingCaptureBoundaryState(
                commonStartHostTime: commonStartHostTime,
                terminalEvent: event
            )
        }
    }

    var acceptedEvent: RecordingTerminalEvent? {
        lock.withLock { event }
    }

    @discardableResult
    func accept(_ candidate: RecordingTerminalEvent) -> Bool {
        lock.withLock {
            guard event == nil else { return false }
            event = candidate
            return true
        }
    }

    func acceptAndReturn(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        lock.withLock {
            if let event { return event }
            event = candidate
            return candidate
        }
    }

    func resolve(_ candidate: RecordingTerminalEvent) -> RecordingCaptureBoundaryState {
        lock.withLock {
            if event == nil { event = candidate }
            return RecordingCaptureBoundaryState(
                commonStartHostTime: commonStartHostTime,
                terminalEvent: event
            )
        }
    }

    func resolveUserStopAfterCommonStart(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        lock.withLock {
            if commonStartHostTime != nil, event == nil { event = candidate }
            return RecordingCaptureBoundaryState(
                commonStartHostTime: commonStartHostTime,
                terminalEvent: event
            )
        }
    }

    func clear(_ expected: RecordingTerminalEvent) {
        lock.withLock {
            if event == expected { event = nil }
        }
    }

    @discardableResult
    func establishCommonStart(at hostTime: CMTime) -> Bool {
        lock.withLock {
            guard commonStartHostTime == nil, event == nil else { return false }
            commonStartHostTime = hostTime
            return true
        }
    }

    func reset() {
        lock.withLock {
            event = nil
            commonStartHostTime = nil
        }
    }
}

struct RecordingCaptureBoundaryState: Equatable, Sendable {
    let commonStartHostTime: CMTime?
    let terminalEvent: RecordingTerminalEvent?

    init(
        commonStartHostTime: CMTime? = nil,
        terminalEvent: RecordingTerminalEvent? = nil
    ) {
        self.commonStartHostTime = commonStartHostTime
        self.terminalEvent = terminalEvent
    }
}

struct RecordingCaptureUserStopResult: Sendable {
    let boundaryState: RecordingCaptureBoundaryState
    let finalizationHandle: RecordingFinalizationHandle?
}
