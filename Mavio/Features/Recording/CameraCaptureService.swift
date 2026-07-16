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
        case .videoTrackStarted, .audioTrackStarted, .mediaServicesReset,
             .interruptionBegan, .interruptionEnded, .systemPressure, .thermal,
             .microphoneRouteLost, .captureFailed:
            break
        }
    }
}

@MainActor
final class CameraCaptureService {
    private let graph: any CameraCaptureGraphing
    private let timing: CameraCaptureTiming
    private var readiness = CameraCaptureReadiness()
    private var readinessContinuation: CheckedContinuation<Void, any Error>?
    private var readinessTimeoutTask: Task<Void, Never>?
    private var activeConfiguration: CameraCaptureGraphConfiguration?
    private var preparationCleanupTask: Task<Void, Never>?
    private var rebuildAttempts = 0
    private var startRequested = false
    private var hasStartedVideoTrack = false
    private var hasStartedAudioTrack = false
    private var zoomGestureStart: CGFloat?

    private(set) var isRecording = false
    private(set) var currentZoom: CGFloat = 1
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?

    var isReady: Bool {
        readiness.isReady
    }

    init(
        graph: any CameraCaptureGraphing,
        timing: CameraCaptureTiming = .live
    ) {
        self.graph = graph
        self.timing = timing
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
        rebuildAttempts = 0
        let graphConfiguration = CameraCaptureGraphConfiguration(
            recording: configuration,
            orientation: orientation,
            zoom: 1
        )
        activeConfiguration = graphConfiguration

        do {
            try await withTaskCancellationHandler {
                try await graph.activate(configuration: graphConfiguration)
                try await waitUntilReady()
            } onCancel: {
                Task { @MainActor [weak self] in
                    await self?.cancelPreparation()
                }
            }
        } catch {
            await cleanUpPreparation()
            if error is CancellationError {
                throw error
            }
            throw (error as? CameraCaptureError) ?? .cameraUnavailable
        }
    }

    func startRecording(draft: RecordingDraft) throws {
        guard isReady, !startRequested, !isRecording else { return }
        startRequested = true
        do {
            try graph.startRecording(draft: draft)
        } catch {
            startRequested = false
            throw error
        }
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

    func stop(boundary: CMTime) -> RecordingFinalizationHandle {
        precondition(isRecording, "Camera stop requires both recording tracks")
        let handle = graph.requestStop(boundary: boundary)
        startRequested = false
        hasStartedVideoTrack = false
        hasStartedAudioTrack = false
        isRecording = false
        zoomGestureStart = nil
        return handle
    }

    func rebuildOnce() async throws {
        guard let activeConfiguration, isReady, !startRequested, !isRecording else {
            throw CameraCaptureError.cameraUnavailable
        }

        guard rebuildAttempts == 0 else {
            runtimeEventHandler?(.cameraUnavailable)
            await cleanUpPreparation()
            throw CameraCaptureError.cameraUnavailable
        }

        rebuildAttempts = 1
        runtimeEventHandler?(.rebuilding)
        let rebuildConfiguration = CameraCaptureGraphConfiguration(
            recording: activeConfiguration.recording,
            orientation: activeConfiguration.orientation,
            zoom: currentZoom
        )
        self.activeConfiguration = rebuildConfiguration
        do {
            try await graph.rebuild(configuration: rebuildConfiguration)
        } catch {
            runtimeEventHandler?(.cameraUnavailable)
            await cleanUpPreparation()
            throw CameraCaptureError.cameraUnavailable
        }
    }

    private func waitUntilReady() async throws {
        if readiness.isReady { return }
        try Task.checkCancellation()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if readiness.isReady {
                    continuation.resume()
                } else if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    readinessContinuation = continuation
                    readinessTimeoutTask = Task { [weak self, timing] in
                        do {
                            try await timing.sleep(.seconds(5))
                        } catch {
                            return
                        }
                        guard !Task.isCancelled else { return }
                        self?.timeOutReadinessWait()
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelReadinessWait()
            }
        }
    }

    private func receive(_ event: CameraCaptureGraphEvent) {
        readiness.receive(event)
        if event == .mediaServicesReset {
            if startRequested || isRecording {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .mediaServicesReset))
                )
            } else {
                Task { @MainActor [weak self] in
                    try? await self?.rebuildOnce()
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
        if event == .microphoneRouteLost, isRecording {
            runtimeEventHandler?(
                .terminal(RecordingTerminalEvent(reason: .microphoneLoss))
            )
        }
        if event == .captureFailed {
            if startRequested || isRecording {
                runtimeEventHandler?(
                    .terminal(RecordingTerminalEvent(reason: .runtimeError))
                )
            } else {
                runtimeEventHandler?(.cameraUnavailable)
                Task { @MainActor [weak self] in
                    await self?.cleanUpPreparation()
                }
            }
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
        }
        isRecording = hasStartedVideoTrack && hasStartedAudioTrack
        completeReadinessIfNeeded()
    }

    private func completeReadinessIfNeeded() {
        guard readiness.isReady, let continuation = readinessContinuation else { return }
        readinessContinuation = nil
        readinessTimeoutTask?.cancel()
        readinessTimeoutTask = nil
        continuation.resume()
    }

    private func cancelReadinessWait() {
        guard let continuation = readinessContinuation else { return }
        readinessContinuation = nil
        readinessTimeoutTask?.cancel()
        readinessTimeoutTask = nil
        continuation.resume(throwing: CancellationError())
    }

    private func cancelPreparation() async {
        cancelReadinessWait()
        await cleanUpPreparation()
    }

    private func cleanUpPreparation() async {
        let cleanupTask: Task<Void, Never>
        if let preparationCleanupTask {
            cleanupTask = preparationCleanupTask
        } else {
            cleanupTask = Task { @MainActor [graph] in
                await graph.cleanup()
            }
            preparationCleanupTask = cleanupTask
        }
        await cleanupTask.value
        readiness = CameraCaptureReadiness()
        activeConfiguration = nil
    }

    private func timeOutReadinessWait() {
        guard let continuation = readinessContinuation else { return }
        readinessContinuation = nil
        readinessTimeoutTask = nil
        continuation.resume(throwing: CameraCaptureError.cameraUnavailable)
    }
}
