import AVFoundation
import CoreMedia
import Foundation
import Observation
import UIKit

enum CameraState: Equatable, Sendable {
    case initializing
    case preview
    case starting
    case recording
    case exiting
    case terminal
}

enum CameraToast: String, Equatable, Sendable {
    case cameraUnavailable = "Camera Unavailable"
    case deviceTooHot = "Device Too Hot"
    case recordingFailed = "Recording Failed"
    case recordingStopped = "Recording Stopped"
    case recordingStoppedLowStorage = "Recording Stopped — Low Storage"
    case recordingStoppedDeviceTooHot = "Recording Stopped — Device Too Hot"
}

struct CameraUploadPreparation: Sendable {
    let draftPaths: RecordingDraftPaths
    let finalizationHandle: RecordingFinalizationHandle
    let reservation: AnalysisCameraReservation
    let terminalEvent: RecordingTerminalEvent
    let stopBoundary: CMTime
    let provisionalDuration: CMTime
}

enum CameraNavigationOutput {
    case home(toast: CameraToast?)
    case upload(CameraUploadPreparation, toast: CameraToast?)
}

struct CameraTiming: Sendable {
    let sleep: @Sendable (Duration) async throws -> Void

    init(_ sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.sleep = sleep
    }

    static let live = CameraTiming { duration in
        try await Task.sleep(for: duration)
    }
}

struct CameraClock: Sendable {
    let hostTime: @MainActor @Sendable () -> CMTime
    let date: @MainActor @Sendable () -> Date

    static let live = CameraClock(
        hostTime: { CMClockGetTime(CMClockGetHostTimeClock()) },
        date: { Date() }
    )
}

struct CameraHaptics: Sendable {
    let light: @MainActor @Sendable () -> Void

    static let live = CameraHaptics {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct CameraAnalysisOperations {
    let beginReservation: @MainActor @Sendable () async -> AnalysisCameraReservation?
    let cancelReservation: @MainActor @Sendable (AnalysisCameraReservation) -> Void
    let createDraft: @MainActor @Sendable (
        Date,
        UserSessionIdentity
    ) async throws -> RecordingDraftPaths
    let removeDraft: @MainActor @Sendable (
        RecordingDraftPaths,
        UserSessionIdentity
    ) async -> Void
}

@MainActor
protocol CameraCaptureControlling: AnyObject {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)? { get set }
    var previewSession: AVCaptureSession? { get }
    var isReady: Bool { get }
    var isRecording: Bool { get }
    var currentZoom: CGFloat { get }

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws
    func startRecording(draft: RecordingDraft) throws -> Bool
    func stop(boundary: CMTime) -> RecordingFinalizationHandle?
    func discard()
    func beginZoomGesture()
    func updateZoomGesture(scale: CGFloat) throws
    func endZoomGesture()
    func cleanup() async
}

@MainActor
final class CameraCaptureController: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?

    var previewSession: AVCaptureSession? { graph.captureSession }
    var isReady: Bool { service.isReady }
    var isRecording: Bool { service.isRecording }
    var currentZoom: CGFloat { service.currentZoom }

    private let graph: CameraCaptureGraph
    private let service: CameraCaptureService
    private var preparationInProgress = false
    private var prepared = false
    private var cleanupRequested = false
    private var cleaned = false

    init(graph: CameraCaptureGraph) {
        self.graph = graph
        service = CameraCaptureService(graph: graph)
        service.runtimeEventHandler = { [weak self] event in
            self?.receive(event)
        }
    }

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws {
        preparationInProgress = true
        defer { preparationInProgress = false }
        do {
            try await service.prepare(configuration: configuration, orientation: orientation)
            prepared = true
            if cleanupRequested {
                await cleanPreparedResources()
                throw CancellationError()
            }
        } catch {
            prepared = false
            throw error
        }
    }

    func startRecording(draft: RecordingDraft) throws -> Bool {
        try service.startRecording(draft: draft)
    }

    func stop(boundary: CMTime) -> RecordingFinalizationHandle? {
        return service.stop(boundary: boundary)
    }

    func discard() {
        service.discard()
    }

    func beginZoomGesture() {
        service.beginZoomGesture()
    }

    func updateZoomGesture(scale: CGFloat) throws {
        try service.updateZoomGesture(scale: scale)
    }

    func endZoomGesture() {
        service.endZoomGesture()
    }

    func cleanup() async {
        guard !cleaned else { return }
        cleanupRequested = true
        guard !preparationInProgress else { return }
        await cleanPreparedResources()
    }

    private func cleanPreparedResources() async {
        guard !cleaned else { return }
        cleaned = true
        guard prepared else { return }
        prepared = false
        await graph.cleanup()
    }

    private func receive(_ event: CameraCaptureRuntimeEvent) {
        runtimeEventHandler?(event)
    }
}

@MainActor
@Observable
final class CameraViewModel {
    private enum ExitVisualDisposition {
        case hiddenControls
        case recordingStop
    }

    private static let exitDuration = Duration.milliseconds(200)
    private static let storageInterval = Duration.seconds(1)

    private let capture: any CameraCaptureControlling
    private let configuration: RecordingConfiguration
    private let orientation: RecordingLandscapeOrientation
    private let identity: UserSessionIdentity
    private let storage: any RecordingCapacityReading
    private let analysis: CameraAnalysisOperations
    private let timing: CameraTiming
    private let clock: CameraClock
    private let haptics: CameraHaptics
    private let releaseIdleTimer: @MainActor () -> Void

    private var hasEntered = false
    private var capturePreparationResolved = false
    private var captureIsPrepared = false
    private var reservationResolved = false
    private var reservation: AnalysisCameraReservation?
    private var shouldCancelLateReservation = false
    private var cancelledReservationTokens: Set<UUID> = []
    private var removedDraftIDs: Set<UUID> = []
    private var currentDraftPaths: RecordingDraftPaths?
    private var recordingStartedHostTime: CMTime?
    private var pinchIsActive = false
    private var startGeneration: UInt = 0
    private var terminalResourcesWereReleased = false
    private var sceneIsSuspended = false
    private var captureIsInterrupted = false
    private var rebuildIsInProgress = false
    private var exitVisualDisposition = ExitVisualDisposition.hiddenControls
    private var outputWasConsumed = false
    private var capturePreparationTask: Task<Void, Never>?
    private var reservationTask: Task<Void, Never>?
    private var draftTask: Task<Void, Never>?
    private var storageTask: Task<Void, Never>?
    private var exitTask: Task<Void, Never>?

    private(set) var state = CameraState.initializing
    private(set) var output: CameraNavigationOutput?

    var previewSession: AVCaptureSession? { capture.previewSession }
    var currentZoom: CGFloat { capture.currentZoom }
    var controlsEnabled: Bool { state != .exiting && state != .terminal }
    var visualState: CameraVisualState {
        switch state {
        case .initializing:
            CameraVisualState(
                previewOpacity: 0,
                guidanceOpacity: 0,
                showsInitializationSpinner: true,
                showsClose: true,
                recordControl: .hidden
            )
        case .preview:
            CameraVisualState(
                previewOpacity: 1,
                guidanceOpacity: 1,
                showsInitializationSpinner: false,
                showsClose: true,
                recordControl: .idle
            )
        case .starting, .recording:
            CameraVisualState(
                previewOpacity: 1,
                guidanceOpacity: 0,
                showsInitializationSpinner: false,
                showsClose: true,
                recordControl: .active
            )
        case .exiting:
            CameraVisualState(
                previewOpacity: 0,
                guidanceOpacity: 0,
                showsInitializationSpinner: false,
                showsClose: false,
                recordControl: exitVisualDisposition == .recordingStop
                    ? .stoppingSpinner
                    : .hidden
            )
        case .terminal:
            CameraVisualState(
                previewOpacity: 0,
                guidanceOpacity: 0,
                showsInitializationSpinner: false,
                showsClose: false,
                recordControl: .hidden
            )
        }
    }
    var showsPreview: Bool { visualState.previewOpacity > 0 }
    var showsGuidance: Bool { visualState.guidanceOpacity > 0 }
    var showsClose: Bool { visualState.showsClose }
    var showsRecordControl: Bool { visualState.recordControl != .hidden }
    var showsStoppingSpinner: Bool { visualState.recordControl == .stoppingSpinner }
    var recordControlIsActive: Bool { visualState.recordControl == .active }
    var recordControlIsEnabled: Bool { state == .preview || state == .recording }
    var hasConsumableOutput: Bool { output != nil && !outputWasConsumed }

    init(
        capture: any CameraCaptureControlling,
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation,
        identity: UserSessionIdentity,
        storage: any RecordingCapacityReading,
        analysis: CameraAnalysisOperations,
        timing: CameraTiming = .live,
        clock: CameraClock = .live,
        haptics: CameraHaptics = .live,
        releaseIdleTimer: @escaping @MainActor () -> Void
    ) {
        self.capture = capture
        self.configuration = configuration
        self.orientation = orientation
        self.identity = identity
        self.storage = storage
        self.analysis = analysis
        self.timing = timing
        self.clock = clock
        self.haptics = haptics
        self.releaseIdleTimer = releaseIdleTimer
        capture.runtimeEventHandler = { [weak self] event in
            self?.receiveCaptureEvent(event)
        }
    }

    func enter() {
        guard !hasEntered, state == .initializing else { return }
        hasEntered = true

        reservationTask = Task { @MainActor [self, analysis] in
            let reservation = await analysis.beginReservation()
            receiveReservation(reservation)
            reservationTask = nil
        }
        capturePreparationTask = Task { @MainActor [weak self, capture, configuration, orientation] in
            do {
                try await capture.prepare(
                    configuration: configuration,
                    orientation: orientation
                )
                self?.receiveCapturePreparation(.success(()))
            } catch {
                self?.receiveCapturePreparation(.failure(error))
            }
        }
    }

    func close() {
        switch state {
        case .initializing, .preview:
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .starting:
            capture.discard()
            invalidateStart()
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .recording:
            capture.discard()
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .exiting, .terminal:
            break
        }
    }

    func recordButtonTapped() {
        switch state {
        case .preview:
            beginRecordingStart()
        case .recording:
            stopRecording(RecordingTerminalEvent(reason: .userStop))
        case .initializing, .starting, .exiting, .terminal:
            break
        }
    }

    func beginPinch() {
        guard state == .preview, !pinchIsActive else { return }
        pinchIsActive = true
        capture.beginZoomGesture()
    }

    func updatePinch(scale: CGFloat) {
        guard state == .preview, pinchIsActive else { return }
        try? capture.updateZoomGesture(scale: scale)
    }

    func endPinch() {
        guard state == .preview, pinchIsActive else { return }
        pinchIsActive = false
        capture.endZoomGesture()
    }

    func sceneDidEnterBackground() {
        switch state {
        case .initializing, .preview, .starting:
            suspendBeforeTrueStart(scene: true)
        case .recording:
            stopRecording(RecordingTerminalEvent(reason: .background))
        case .exiting, .terminal:
            break
        }
    }

    func deviceDidLock() {
        switch state {
        case .initializing, .preview, .starting:
            suspendBeforeTrueStart(scene: true)
        case .recording:
            stopRecording(RecordingTerminalEvent(reason: .lock))
        case .exiting, .terminal:
            break
        }
    }

    func sceneDidBecomeActive() {
        sceneIsSuspended = false
        enterPreviewIfReady()
    }

    func hostDidDisappear() {
        guard !outputWasConsumed else { return }
        switch state {
        case .initializing, .preview:
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .starting:
            cancelPendingStart()
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .recording:
            capture.discard()
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .exiting, .terminal:
            break
        }
    }

    func consumeOutputOnce() -> CameraNavigationOutput? {
        guard !outputWasConsumed, let output else { return nil }
        outputWasConsumed = true
        return output
    }

    private func receiveReservation(_ reservation: AnalysisCameraReservation?) {
        reservationResolved = true
        guard let reservation else {
            if state == .initializing {
                beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
            }
            return
        }
        self.reservation = reservation
        if shouldCancelLateReservation || state == .terminal || state == .exiting {
            cancelReservationIfNeeded(reservation)
            return
        }
        enterPreviewIfReady()
    }

    private func receiveCapturePreparation(_ result: Result<Void, any Error>) {
        capturePreparationResolved = true
        switch result {
        case .success:
            captureIsPrepared = true
            enterPreviewIfReady()
        case let .failure(error):
            captureIsPrepared = false
            guard state == .initializing, !(error is CancellationError) else { return }
            beginExit(output: .home(toast: .cameraUnavailable), preservingDraft: false)
        }
    }

    private func enterPreviewIfReady() {
        guard state == .initializing,
              capturePreparationResolved,
              captureIsPrepared,
              reservationResolved,
              reservation != nil,
              !sceneIsSuspended,
              !captureIsInterrupted,
              !rebuildIsInProgress else {
            return
        }
        state = .preview
    }

    private func beginRecordingStart() {
        endActivePinch()
        haptics.light()
        state = .starting
        startGeneration &+= 1
        let generation = startGeneration
        let startedAt = clock.date()
        draftTask = Task { @MainActor [self, analysis, identity] in
            do {
                let paths = try await analysis.createDraft(startedAt, identity)
                receiveDraft(paths, generation: generation)
            } catch {
                receiveDraftFailure(generation: generation)
            }
            draftTask = nil
        }
    }

    private func receiveDraft(_ paths: RecordingDraftPaths, generation: UInt) {
        guard state == .starting, generation == startGeneration else {
            removeDraftIfNeeded(paths)
            return
        }
        currentDraftPaths = paths
        do {
            guard try capture.startRecording(draft: paths.draft) else {
                beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
                return
            }
        } catch {
            beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
        }
    }

    private func receiveDraftFailure(generation: UInt) {
        guard state == .starting, generation == startGeneration else { return }
        beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
    }

    private func recordingDidStart(at commonHostTime: CMTime) {
        guard state == .starting, currentDraftPaths != nil else { return }
        recordingStartedHostTime = commonHostTime
        state = .recording
        startStoragePolling()
    }

    private func cancelPendingStart() {
        guard state == .starting else { return }
        invalidateStart()
        capture.discard()
        if let currentDraftPaths {
            removeDraftIfNeeded(currentDraftPaths)
            self.currentDraftPaths = nil
        }
        recordingStartedHostTime = nil
    }

    private func invalidateStart() {
        startGeneration &+= 1
        draftTask?.cancel()
        draftTask = nil
    }

    private func suspendBeforeTrueStart(
        scene: Bool = false,
        interruption: Bool = false,
        rebuild: Bool = false
    ) {
        guard state == .initializing || state == .preview || state == .starting else { return }
        if scene { sceneIsSuspended = true }
        if interruption { captureIsInterrupted = true }
        if rebuild {
            rebuildIsInProgress = true
            captureIsPrepared = false
        }
        endActivePinch()
        cancelPendingStart()
        state = .initializing
    }

    private func startStoragePolling() {
        storageTask?.cancel()
        storageTask = Task { @MainActor [weak self, timing, storage] in
            while let self, state == .recording {
                do {
                    try await timing.sleep(Self.storageInterval)
                } catch {
                    return
                }
                guard state == .recording else { return }
                do {
                    let available = try await storage.availableCapacityForImportantUsage()
                    guard state == .recording else { return }
                    if let available,
                       available <= RecordingEntryGate.minimumAvailableCapacityBytes {
                        stopRecording(RecordingTerminalEvent(reason: .lowStorage))
                        return
                    }
                } catch is CancellationError {
                    return
                } catch {
                    continue
                }
            }
        }
    }

    private func receiveCaptureEvent(_ event: CameraCaptureRuntimeEvent) {
        guard state != .exiting, state != .terminal else { return }
        switch event {
        case .rebuilding:
            suspendBeforeTrueStart(rebuild: true)
        case .recovered:
            captureIsInterrupted = false
            rebuildIsInProgress = false
            if capture.isReady {
                captureIsPrepared = true
            }
            enterPreviewIfReady()
        case let .recordingStarted(commonHostTime):
            recordingDidStart(at: commonHostTime)
        case .cameraUnavailable:
            beginExit(output: .home(toast: .cameraUnavailable), preservingDraft: false)
        case .interrupted:
            if state == .recording {
                stopRecording(RecordingTerminalEvent(reason: .background))
            } else {
                suspendBeforeTrueStart(interruption: true)
            }
        case .systemPressure(.critical), .systemPressure(.shutdown):
            if state == .recording {
                stopRecording(RecordingTerminalEvent(reason: .runtimeError))
            } else {
                beginExit(output: .home(toast: .deviceTooHot), preservingDraft: false)
            }
        case .thermal(.critical), .thermal(.shutdown):
            if state == .recording {
                stopRecording(RecordingTerminalEvent(reason: .criticalThermal))
            } else {
                beginExit(output: .home(toast: .deviceTooHot), preservingDraft: false)
            }
        case let .terminal(event):
            if state == .recording {
                stopRecording(event)
            } else if state == .starting {
                capture.discard()
                beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
            }
        case .systemPressure(.serious), .thermal(.serious):
            break
        }
    }

    private func stopRecording(_ event: RecordingTerminalEvent) {
        guard state == .recording else { return }
        if event.haptic == .light { haptics.light() }
        let boundary = clock.hostTime()
        let handle = capture.stop(boundary: boundary)

        guard let handle,
              let draftPaths = currentDraftPaths,
              let reservation else {
            capture.discard()
            let toast: CameraToast? = switch event.reason {
            case .background, .lock: nil
            default: .recordingFailed
            }
            beginExit(output: .home(toast: toast), preservingDraft: false)
            return
        }

        let duration = provisionalDuration(stoppingAt: boundary)
        let preparation = CameraUploadPreparation(
            draftPaths: draftPaths,
            finalizationHandle: handle,
            reservation: reservation,
            terminalEvent: event,
            stopBoundary: boundary,
            provisionalDuration: duration
        )
        beginExit(
            output: .upload(preparation, toast: uploadToast(for: event)),
            preservingDraft: true
        )
    }

    private func provisionalDuration(stoppingAt boundary: CMTime) -> CMTime {
        guard let recordingStartedHostTime else { return .zero }
        let duration = CMTimeSubtract(boundary, recordingStartedHostTime)
        return CMTimeCompare(duration, .zero) < 0 ? .zero : duration
    }

    private func uploadToast(for event: RecordingTerminalEvent) -> CameraToast? {
        switch event.toast {
        case .none:
            nil
        case .recordingStopped:
            .recordingStopped
        case .recordingStoppedLowStorage:
            .recordingStoppedLowStorage
        case .recordingStoppedDeviceTooHot:
            .recordingStoppedDeviceTooHot
        case .recordingFailed:
            .recordingFailed
        case .recordingStoppedIfValidOtherwiseRecordingFailed:
            .recordingStopped
        }
    }

    private func beginExit(
        output: CameraNavigationOutput,
        preservingDraft: Bool
    ) {
        guard state != .exiting, state != .terminal else { return }
        let previousState = state
        endActivePinch()
        exitVisualDisposition = previousState == .recording && preservingDraft
            ? .recordingStop
            : .hiddenControls
        state = .exiting
        capturePreparationTask?.cancel()
        storageTask?.cancel()
        storageTask = nil
        invalidateStart()

        if !preservingDraft, let currentDraftPaths {
            removeDraftIfNeeded(currentDraftPaths)
            self.currentDraftPaths = nil
        }
        if !preservingDraft {
            shouldCancelLateReservation = true
            if let reservation { cancelReservationIfNeeded(reservation) }
        }
        releaseTerminalResources()

        exitTask = Task { @MainActor [weak self, timing] in
            try? await timing.sleep(Self.exitDuration)
            guard let self, state == .exiting else { return }
            self.output = output
            state = .terminal
        }
    }

    private func releaseTerminalResources() {
        guard !terminalResourcesWereReleased else { return }
        terminalResourcesWereReleased = true
        releaseIdleTimer()
        Task { @MainActor [capture] in
            await capture.cleanup()
        }
    }

    private func cancelReservationIfNeeded(_ reservation: AnalysisCameraReservation) {
        guard cancelledReservationTokens.insert(reservation.token).inserted else { return }
        analysis.cancelReservation(reservation)
    }

    private func removeDraftIfNeeded(_ paths: RecordingDraftPaths) {
        guard removedDraftIDs.insert(paths.draft.sessionID).inserted else { return }
        Task { @MainActor [analysis, identity] in
            await analysis.removeDraft(paths, identity)
        }
    }

    private func endActivePinch() {
        guard pinchIsActive else { return }
        pinchIsActive = false
        capture.endZoomGesture()
    }
}
