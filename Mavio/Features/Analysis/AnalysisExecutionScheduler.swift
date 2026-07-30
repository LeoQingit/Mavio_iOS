import Foundation

struct AnalysisExecutionLease: Equatable, Sendable {
    let sessionID: UUID
    let token: UUID
}

enum AnalysisSchedulerDirective: Equatable, Sendable {
    case start(AnalysisExecutionLease)
    case cancel(AnalysisExecutionLease)
}

actor AnalysisExecutionScheduler {
    private struct CameraReservation: Equatable {
        let requestID: UUID
        let token: UUID
    }

    private var stack: [UUID] = []
    private var active: AnalysisExecutionLease?
    private var cancelling: AnalysisExecutionLease?
    private var failedHoldingPriority: UUID?
    private var failedRetryRequested: UUID?
    private let implicitCameraRequestID = UUID()
    private var cameraReservation: CameraReservation?
    private var supersededCameraReservationTokens: Set<UUID> = []
    private var cameraReservationTokensByRequestID: [UUID: UUID] = [:]
    private var cameraReservationRequestIDsByToken: [UUID: UUID] = [:]

    var activeLease: AnalysisExecutionLease? {
        active
    }

    var prioritySessionID: UUID? {
        failedHoldingPriority ?? stack.last ?? active?.sessionID
    }

    func enter(_ sessionID: UUID) -> [AnalysisSchedulerDirective] {
        if active?.sessionID == sessionID, cancelling == nil { return [] }

        if let failedHoldingPriority {
            guard failedHoldingPriority != sessionID else { return [] }
            stack.removeAll { $0 == failedHoldingPriority }
            self.failedHoldingPriority = nil
            failedRetryRequested = nil
        }

        stack.removeAll { $0 == sessionID }
        stack.append(sessionID)

        guard let active else {
            return failedHoldingPriority == nil ? startHighestPriority() : []
        }

        guard cancelling == nil else { return [] }
        cancelling = active
        return [.cancel(active)]
    }

    func beginCameraReservation() -> (
        token: UUID,
        directives: [AnalysisSchedulerDirective]
    ) {
        beginCameraReservation(requestID: implicitCameraRequestID)
    }

    func beginCameraReservation(requestID: UUID) -> (
        token: UUID,
        directives: [AnalysisSchedulerDirective]
    ) {
        if let token = cameraReservationTokensByRequestID[requestID] {
            return (token, [])
        }
        if let cameraReservation {
            supersededCameraReservationTokens.insert(cameraReservation.token)
        }

        let token = UUID()
        cameraReservation = CameraReservation(requestID: requestID, token: token)
        cameraReservationTokensByRequestID[requestID] = token
        cameraReservationRequestIDsByToken[token] = requestID
        guard let active, cancelling == nil else { return (token, []) }
        cancelling = active
        return (token, [.cancel(active)])
    }

    func cancelCameraReservation(token: UUID) -> [AnalysisSchedulerDirective] {
        if supersededCameraReservationTokens.remove(token) != nil {
            removeCameraReservation(token: token)
            return []
        }
        guard cameraReservation?.token == token else { return [] }
        cameraReservation = nil
        removeCameraReservation(token: token)
        return startHighestPriority()
    }

    func promoteCameraReservation(
        token: UUID,
        to sessionID: UUID
    ) -> [AnalysisSchedulerDirective] {
        if supersededCameraReservationTokens.remove(token) != nil {
            removeCameraReservation(token: token)
            return enter(sessionID)
        }
        guard cameraReservation?.token == token else { return [] }
        cameraReservation = nil
        removeCameraReservation(token: token)
        return enter(sessionID)
    }

    func enterFailedPriority(_ sessionID: UUID) -> [AnalysisSchedulerDirective] {
        if failedHoldingPriority == sessionID { return [] }

        if let failedHoldingPriority {
            stack.removeAll { $0 == failedHoldingPriority }
        }
        stack.removeAll { $0 == sessionID }
        stack.append(sessionID)
        failedHoldingPriority = sessionID
        failedRetryRequested = nil

        guard let active, cancelling == nil else { return [] }
        cancelling = active
        return [.cancel(active)]
    }

    func workerStopped(
        _ lease: AnalysisExecutionLease,
        discardingSession: Bool = false
    ) -> [AnalysisSchedulerDirective] {
        guard active == lease, cancelling == lease else { return [] }

        active = nil
        cancelling = nil
        if discardingSession {
            stack.removeAll { $0 == lease.sessionID }
        }
        if failedRetryRequested != nil {
            return startRetriedFailedPriority()
        }
        return startHighestPriority()
    }

    func completed(_ lease: AnalysisExecutionLease) -> [AnalysisSchedulerDirective] {
        guard active == lease, cancelling == nil else { return [] }

        active = nil
        stack.removeAll { $0 == lease.sessionID }
        return startHighestPriority()
    }

    func failed(
        _ lease: AnalysisExecutionLease,
        pageVisible: Bool
    ) -> [AnalysisSchedulerDirective] {
        guard active == lease, cancelling == nil else { return [] }

        active = nil
        if pageVisible {
            failedHoldingPriority = lease.sessionID
            return []
        }

        stack.removeAll { $0 == lease.sessionID }
        return startHighestPriority()
    }

    func releaseFailedPriority(_ sessionID: UUID) -> [AnalysisSchedulerDirective] {
        guard failedHoldingPriority == sessionID else { return [] }

        failedHoldingPriority = nil
        failedRetryRequested = nil
        stack.removeAll { $0 == sessionID }
        return startHighestPriority()
    }

    func retryFailedPriority(_ sessionID: UUID) -> [AnalysisSchedulerDirective] {
        guard failedHoldingPriority == sessionID,
              failedRetryRequested != sessionID else { return [] }

        failedRetryRequested = sessionID
        return startRetriedFailedPriority()
    }

    func retire(_ sessionID: UUID) -> [AnalysisSchedulerDirective] {
        stack.removeAll { $0 == sessionID }
        let heldFailedPriority = failedHoldingPriority == sessionID
        if heldFailedPriority {
            failedHoldingPriority = nil
            failedRetryRequested = nil
        }

        if let active, active.sessionID == sessionID {
            guard cancelling == nil else { return [] }
            cancelling = active
            return [.cancel(active)]
        }

        return heldFailedPriority ? startHighestPriority() : []
    }

    func logout() -> [AnalysisSchedulerDirective] {
        let directives = cancelling == nil
            ? active.map { [AnalysisSchedulerDirective.cancel($0)] } ?? []
            : []
        stack = []
        active = nil
        cancelling = nil
        failedHoldingPriority = nil
        failedRetryRequested = nil
        cameraReservation = nil
        supersededCameraReservationTokens.removeAll()
        cameraReservationTokensByRequestID.removeAll()
        cameraReservationRequestIDsByToken.removeAll()
        return directives
    }

    func isCurrent(_ lease: AnalysisExecutionLease) -> Bool {
        active == lease
    }

#if DEBUG
    func replaceCurrentLeaseForTesting(
        _ lease: AnalysisExecutionLease
    ) -> AnalysisExecutionLease? {
        guard active == lease else { return nil }
        let replacement = AnalysisExecutionLease(sessionID: lease.sessionID, token: UUID())
        active = replacement
        if cancelling == lease { cancelling = replacement }
        return replacement
    }
#endif

    private func startHighestPriority() -> [AnalysisSchedulerDirective] {
        guard active == nil,
              cancelling == nil,
              cameraReservation == nil,
              failedHoldingPriority == nil,
              let sessionID = stack.last else { return [] }

        let lease = AnalysisExecutionLease(sessionID: sessionID, token: UUID())
        active = lease
        return [.start(lease)]
    }

    private func removeCameraReservation(token: UUID) {
        guard let requestID = cameraReservationRequestIDsByToken.removeValue(
            forKey: token
        ) else { return }
        cameraReservationTokensByRequestID[requestID] = nil
    }

    private func startRetriedFailedPriority() -> [AnalysisSchedulerDirective] {
        guard let sessionID = failedRetryRequested,
              failedHoldingPriority == sessionID,
              active == nil,
              cancelling == nil else { return [] }

        failedRetryRequested = nil
        failedHoldingPriority = nil
        return startHighestPriority()
    }
}
