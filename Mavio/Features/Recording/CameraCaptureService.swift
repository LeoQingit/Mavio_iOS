import CoreMedia
import Foundation

struct CameraCaptureTiming: Sendable {
    let sleep: @Sendable (Duration) async throws -> Void

    static let live = CameraCaptureTiming { duration in
        try await Task.sleep(for: duration)
    }
}

enum CameraCaptureError: Error, Equatable, Sendable {
    case cameraUnavailable
}

enum CameraCaptureRuntimeEvent: Equatable, Sendable {
    case rebuilding
    case cameraUnavailable
    case interrupted
    case recovered
    case recordingStarted(CMTime)
    case systemPressure(CameraSystemPressureLevel)
    case thermal(CameraThermalLevel)
    case terminal(RecordingTerminalEvent)
}

struct CameraCaptureReadiness: Equatable, Sendable {
    private(set) var hasPreviewFrame = false
    private(set) var hasMicrophoneWarmup = false
    private(set) var hasEncoderReadiness = false

    var isReady: Bool {
        hasPreviewFrame && hasMicrophoneWarmup && hasEncoderReadiness
    }

    mutating func receive(_ event: CameraCaptureGraphEvent) {
        switch event {
        case .previewFrame:
            hasPreviewFrame = true
        case .microphoneWarm:
            hasMicrophoneWarmup = true
        case .encoderReady:
            hasEncoderReadiness = true
        case .videoTrackStarted, .audioTrackStarted, .recordingStarted, .mediaServicesReset,
             .interruptionBegan, .interruptionEnded, .systemPressure, .thermal,
             .microphoneRouteLost, .captureFailed, .terminal:
            break
        }
    }
}

@MainActor
final class CameraCaptureService {
    private enum ReadinessOperation {
        case activate(CameraCaptureGraphConfiguration)
        case rebuild(CameraCaptureGraphConfiguration)
    }

    private let graph: any CameraCaptureGraphing
    private let timing: CameraCaptureTiming
    private let releaseCameraReservation: @MainActor @Sendable () -> Void
    private var readiness = CameraCaptureReadiness()
    private var readinessContinuation: CheckedContinuation<Void, any Error>?
    private var readinessOperationTask: Task<Void, Never>?
    private var readinessTimeoutTask: Task<Void, Never>?
    private var readinessOperationGeneration = 0
    private var graphOperationCompleted = false
    private var activeConfiguration: CameraCaptureGraphConfiguration?
    private var preparationCleanupTask: Task<Void, Never>?
    private var cameraReservationWasReleased = false
    private var rebuildAttempts = 0
    private var isRebuilding = false
    private var cameraUnavailableWasReported = false
    private var isPreparedForRecording = false
    private var startRequested = false
    private var hasStartedVideoTrack = false
    private var hasStartedAudioTrack = false
    private var zoomGestureStart: CGFloat?

    private(set) var isRecording = false
    private(set) var currentZoom: CGFloat = 1
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?

    var isReady: Bool {
        isPreparedForRecording && readiness.isReady
    }

    var recordingBoundaryState: RecordingCaptureBoundaryState {
        graph.recordingBoundaryState
    }

    init(
        graph: any CameraCaptureGraphing,
        timing: CameraCaptureTiming = .live,
        releaseCameraReservation: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.graph = graph
        self.timing = timing
        self.releaseCameraReservation = releaseCameraReservation
        graph.eventHandler = { [weak self] event in
            self?.receive(event)
        }
    }

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        readiness = CameraCaptureReadiness()
        startRequested = false
        hasStartedVideoTrack = false
        hasStartedAudioTrack = false
        isRecording = false
        currentZoom = 1
        zoomGestureStart = nil
        preparationCleanupTask = nil
        cameraReservationWasReleased = false
        rebuildAttempts = 0
        isRebuilding = false
        cameraUnavailableWasReported = false
        isPreparedForRecording = false
        let graphConfiguration = CameraCaptureGraphConfiguration(
            recording: configuration,
            orientation: orientation,
            zoom: 1
        )
        activeConfiguration = graphConfiguration

        do {
            try await performReadinessOperation(.activate(graphConfiguration))
            isPreparedForRecording = true
        } catch {
            releaseCameraReservationIfNeeded()
            await cleanUpPreparation()
            if error is CancellationError {
                throw error
            }
            throw (error as? CameraCaptureError) ?? .cameraUnavailable
        }
    }

    @discardableResult
    func startRecording(draft: RecordingDraft) throws -> Bool {
        guard isReady, !startRequested, !isRecording else { return false }
        startRequested = true
        do {
            try graph.startRecording(draft: draft)
        } catch {
            startRequested = false
            throw error
        }
        return true
    }

    func discard() {
        guard startRequested || isRecording else { return }
        graph.discard()
        startRequested = false
        hasStartedVideoTrack = false
        hasStartedAudioTrack = false
        isRecording = false
    }

    func beginZoomGesture() {
        guard isReady, !startRequested, !isRecording else { return }
        zoomGestureStart = currentZoom
    }

    func updateZoomGesture(scale: CGFloat) throws {
        guard let zoomGestureStart else { return }
        try setZoom(zoomGestureStart * scale)
    }

    func endZoomGesture() {
        zoomGestureStart = nil
    }

    func setZoom(_ zoom: CGFloat) throws {
        guard isReady, !startRequested, !isRecording else { return }
        let clampedZoom = min(max(zoom, 1), 3)
        try graph.setZoom(clampedZoom)
        currentZoom = clampedZoom
    }

    func stop(boundary: CMTime) -> RecordingFinalizationHandle? {
        guard isRecording
                || (startRequested && recordingBoundaryState.commonStartHostTime != nil) else {
            return nil
        }
        let handle = graph.requestStop(boundary: boundary)
        resetAfterRecordingStop()
        return handle
    }

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        let result = graph.requestUserStop(boundary: boundary)
        if result.finalizationHandle != nil {
            resetAfterRecordingStop()
        }
        return result
    }

    private func resetAfterRecordingStop() {
        startRequested = false
        hasStartedVideoTrack = false
        hasStartedAudioTrack = false
        isRecording = false
        zoomGestureStart = nil
        readiness = CameraCaptureReadiness()
        isPreparedForRecording = false
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        graph.acceptTerminalEvent(candidate)
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        graph.resolveTerminalEvent(candidate)
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {
        graph.clearTerminalEvent(expected)
    }

    func rebuildOnce() async throws {
        guard !startRequested, !isRecording else {
            throw CameraCaptureError.cameraUnavailable
        }

        guard rebuildAttempts == 0, !isRebuilding else {
            await becomeCameraUnavailable()
            throw CameraCaptureError.cameraUnavailable
        }

        guard let activeConfiguration, isReady else {
            throw CameraCaptureError.cameraUnavailable
        }

        rebuildAttempts = 1
        isRebuilding = true
        graph.invalidateReadinessGeneration()
        readiness = CameraCaptureReadiness()
        isPreparedForRecording = false
        runtimeEventHandler?(.rebuilding)
        let rebuildConfiguration = CameraCaptureGraphConfiguration(
            recording: activeConfiguration.recording,
            orientation: activeConfiguration.orientation,
            zoom: currentZoom
        )
        self.activeConfiguration = rebuildConfiguration
        do {
            try await performReadinessOperation(.rebuild(rebuildConfiguration))
            isRebuilding = false
            isPreparedForRecording = true
            runtimeEventHandler?(.recovered)
        } catch {
            await becomeCameraUnavailable()
            throw CameraCaptureError.cameraUnavailable
        }
    }

    private func performReadinessOperation(_ operation: ReadinessOperation) async throws {
        readinessOperationGeneration += 1
        let generation = readinessOperationGeneration
        graphOperationCompleted = false
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    readinessContinuation = continuation
                    readinessOperationTask = Task { @MainActor [weak self, graph] in
                        do {
                            switch operation {
                            case let .activate(configuration):
                                try await graph.activate(configuration: configuration)
                            case let .rebuild(configuration):
                                try await graph.rebuild(configuration: configuration)
                            }
                        } catch {
                            self?.failReadinessOperation(error, generation: generation)
                            return
                        }
                        self?.completeGraphOperation(generation: generation)
                    }
                    readinessTimeoutTask = Task { [weak self, timing] in
                        do {
                            try await timing.sleep(.seconds(5))
                        } catch {
                            return
                        }
                        guard !Task.isCancelled else { return }
                        self?.timeOutReadinessWait(generation: generation)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelReadinessWait(generation: generation)
            }
        }
    }

    private func completeGraphOperation(generation: Int) {
        guard generation == readinessOperationGeneration else { return }
        graphOperationCompleted = true
        completeReadinessIfNeeded()
    }

    private func failReadinessOperation(_ error: any Error, generation: Int) {
        guard generation == readinessOperationGeneration else { return }
        finishReadinessWait(throwing: error)
    }

    private func receive(_ event: CameraCaptureGraphEvent) {
        readiness.receive(event)
        if event == .mediaServicesReset {
            if startRequested || isRecording {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .mediaServicesReset))
                )
            } else if isRebuilding || rebuildAttempts > 0 {
                Task { @MainActor [weak self] in
                    await self?.becomeCameraUnavailable()
                }
            } else {
                Task { @MainActor [weak self] in
                    do {
                        try await self?.rebuildOnce()
                    } catch {
                        // rebuildOnce owns the typed failure and cleanup transition.
                    }
                }
            }
        }
        if event == .interruptionBegan {
            runtimeEventHandler?(.interrupted)
        } else if event == .interruptionEnded {
            runtimeEventHandler?(.recovered)
        }
        if case let .systemPressure(level) = event {
            runtimeEventHandler?(.systemPressure(level))
            if level == .critical || level == .shutdown {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .runtimeError))
                )
            }
        }
        if case let .thermal(level) = event {
            runtimeEventHandler?(.thermal(level))
            if level == .critical || level == .shutdown {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .criticalThermal))
                )
            }
        }
        if event == .microphoneRouteLost {
            if startRequested || isRecording {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .microphoneLoss))
                )
            } else if isPreparedForRecording {
                Task { @MainActor [weak self] in
                    await self?.becomeCameraUnavailable()
                }
            }
        }
        if event == .captureFailed {
            if startRequested || isRecording {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .runtimeError))
                )
            } else {
                Task { @MainActor [weak self] in
                    await self?.becomeCameraUnavailable()
                }
            }
        }
        if case let .terminal(event) = event {
            runtimeEventHandler?(.terminal(event))
        }
        guard startRequested else {
            completeReadinessIfNeeded()
            return
        }
        switch event {
        case .videoTrackStarted:
            hasStartedVideoTrack = true
        case .audioTrackStarted:
            hasStartedAudioTrack = true
        case let .recordingStarted(commonHostTime):
            isRecording = true
            runtimeEventHandler?(.recordingStarted(commonHostTime))
        case .previewFrame, .microphoneWarm, .encoderReady:
            break
        case .mediaServicesReset:
            break
        case .interruptionBegan, .interruptionEnded:
            break
        case .systemPressure:
            break
        case .thermal:
            break
        case .microphoneRouteLost:
            break
        case .captureFailed:
            break
        case .terminal:
            break
        }
        completeReadinessIfNeeded()
    }

    private func completeReadinessIfNeeded() {
        guard graphOperationCompleted, readiness.isReady else { return }
        finishReadinessWait()
    }

    @discardableResult
    private func finishReadinessWait(throwing error: (any Error)? = nil) -> Bool {
        guard let continuation = readinessContinuation else { return false }
        readinessContinuation = nil
        readinessTimeoutTask?.cancel()
        readinessTimeoutTask = nil
        let operationTask = readinessOperationTask
        readinessOperationTask = nil
        if let error {
            operationTask?.cancel()
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
        return true
    }

    private func cancelReadinessWait(generation: Int) {
        guard generation == readinessOperationGeneration else { return }
        guard finishReadinessWait(throwing: CancellationError()) else { return }
        _ = startPreparationCleanup()
    }

    private func cleanUpPreparation() async {
        let cleanupTask = startPreparationCleanup()
        await cleanupTask.value
        readiness = CameraCaptureReadiness()
        isPreparedForRecording = false
        activeConfiguration = nil
        isRebuilding = false
    }

    private func becomeCameraUnavailable() async {
        if !cameraUnavailableWasReported {
            cameraUnavailableWasReported = true
            runtimeEventHandler?(.cameraUnavailable)
        }
        isRebuilding = false
        finishReadinessWait(throwing: CameraCaptureError.cameraUnavailable)
        await cleanUpPreparation()
    }

    private func startPreparationCleanup() -> Task<Void, Never> {
        if let preparationCleanupTask {
            return preparationCleanupTask
        }
        let cleanupTask = Task { @MainActor [graph] in
            await graph.cleanup()
        }
        preparationCleanupTask = cleanupTask
        return cleanupTask
    }

    private func releaseCameraReservationIfNeeded() {
        guard !cameraReservationWasReleased else { return }
        cameraReservationWasReleased = true
        releaseCameraReservation()
    }

    private func timeOutReadinessWait(generation: Int) {
        guard generation == readinessOperationGeneration else { return }
        finishReadinessWait(throwing: CameraCaptureError.cameraUnavailable)
    }
}
