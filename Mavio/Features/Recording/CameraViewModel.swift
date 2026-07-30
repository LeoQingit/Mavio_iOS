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
    let finalizationLease: RecordingFinalizationBackgroundLease?
    let reservation: AnalysisCameraReservation
    let terminalEvent: RecordingTerminalEvent
    let stopBoundary: CMTime
    let provisionalDuration: CMTime

    init(
        draftPaths: RecordingDraftPaths,
        finalizationHandle: RecordingFinalizationHandle,
        finalizationLease: RecordingFinalizationBackgroundLease? = nil,
        reservation: AnalysisCameraReservation,
        terminalEvent: RecordingTerminalEvent,
        stopBoundary: CMTime,
        provisionalDuration: CMTime
    ) {
        self.draftPaths = draftPaths
        self.finalizationHandle = finalizationHandle
        self.finalizationLease = finalizationLease
        self.reservation = reservation
        self.terminalEvent = terminalEvent
        self.stopBoundary = stopBoundary
        self.provisionalDuration = provisionalDuration
    }

    func withoutFinalizationLease() -> CameraUploadPreparation {
        CameraUploadPreparation(
            draftPaths: draftPaths,
            finalizationHandle: finalizationHandle,
            reservation: reservation,
            terminalEvent: terminalEvent,
            stopBoundary: stopBoundary,
            provisionalDuration: provisionalDuration
        )
    }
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
    let discardDraft: @MainActor @Sendable (
        RecordingDraftPaths,
        UserSessionIdentity
    ) async -> Bool

    init(
        beginReservation: @escaping @MainActor @Sendable () async -> AnalysisCameraReservation?,
        cancelReservation: @escaping @MainActor @Sendable (AnalysisCameraReservation) -> Void,
        createDraft: @escaping @MainActor @Sendable (
            Date,
            UserSessionIdentity
        ) async throws -> RecordingDraftPaths,
        removeDraft: @escaping @MainActor @Sendable (
            RecordingDraftPaths,
            UserSessionIdentity
        ) async -> Void,
        discardDraft: @escaping @MainActor @Sendable (
            RecordingDraftPaths,
            UserSessionIdentity
        ) async -> Bool
    ) {
        self.beginReservation = beginReservation
        self.cancelReservation = cancelReservation
        self.createDraft = createDraft
        self.removeDraft = removeDraft
        self.discardDraft = discardDraft
    }
}

@MainActor
protocol CameraCaptureControlling: AnyObject {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)? { get set }
    var previewSession: AVCaptureSession? { get }
    var isReady: Bool { get }
    var isRecording: Bool { get }
    var currentZoom: CGFloat { get }
    var recordingBoundaryState: RecordingCaptureBoundaryState { get }

    func prepare(
        configuration: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) async throws
    func startRecording(draft: RecordingDraft) throws -> Bool
    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent
    func resolveTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingCaptureBoundaryState
    func clearTerminalEvent(_ expected: RecordingTerminalEvent)
    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult
    func stop(boundary: CMTime) -> RecordingFinalizationHandle?
    func discard()
    func beginZoomGesture()
    func updateZoomGesture(scale: CGFloat) throws
    func endZoomGesture()
    func cleanup() async
}

extension CameraCaptureControlling {
    var recordingBoundaryState: RecordingCaptureBoundaryState {
        RecordingCaptureBoundaryState()
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        candidate
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        RecordingCaptureBoundaryState(terminalEvent: candidate)
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {}

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        let candidate = RecordingTerminalEvent(reason: .userStop)
        let state = resolveTerminalEvent(candidate)
        return RecordingCaptureUserStopResult(
            boundaryState: state,
            finalizationHandle: state.commonStartHostTime == nil ? nil : stop(boundary: boundary)
        )
    }
}

@MainActor
final class CameraCaptureController: CameraCaptureControlling {
    var runtimeEventHandler: ((CameraCaptureRuntimeEvent) -> Void)?

    var previewSession: AVCaptureSession? { graph.captureSession }
    var isReady: Bool { service.isReady }
    var isRecording: Bool { service.isRecording }
    var currentZoom: CGFloat { service.currentZoom }
    var recordingBoundaryState: RecordingCaptureBoundaryState {
        service.recordingBoundaryState
    }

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

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        service.acceptTerminalEvent(candidate)
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        service.resolveTerminalEvent(candidate)
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {
        service.clearTerminalEvent(expected)
    }

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        service.requestUserStop(boundary: boundary)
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
    private static let initializationDuration = Duration.seconds(5)

    private let capture: any CameraCaptureControlling
    private let configuration: RecordingConfiguration
    private let orientation: RecordingLandscapeOrientation
    private let identity: UserSessionIdentity
    private let storage: any RecordingCapacityReading
    private let analysis: CameraAnalysisOperations
    private let timing: CameraTiming
    private let clock: CameraClock
    private let haptics: CameraHaptics
    private let finalizationBackgroundTasks: RecordingFinalizationBackgroundTasks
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
    private var initializationGeneration: UInt = 0
    private var initializationDeadlineTask: Task<Void, Never>?
    private var capturePreparationTask: Task<Void, Never>?
    private var reservationTask: Task<Void, Never>?
    private var draftTask: Task<Void, Never>?
    private var discardTask: Task<Void, Never>?
    private var storageTask: Task<Void, Never>?
    private var exitTask: Task<Void, Never>?

    private(set) var state = CameraState.initializing
    private(set) var output: CameraNavigationOutput?

    var previewSession: AVCaptureSession? { capture.previewSession }
    var previewOrientation: RecordingLandscapeOrientation { orientation }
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
    var recordControlIsEnabled: Bool {
        state == .preview || state == .starting || state == .recording
    }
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
        finalizationBackgroundTasks: RecordingFinalizationBackgroundTasks = .live,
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
        self.finalizationBackgroundTasks = finalizationBackgroundTasks
        self.releaseIdleTimer = releaseIdleTimer
        capture.runtimeEventHandler = { [weak self] event in
            self?.receiveCaptureEvent(event)
        }
    }

    func enter() {
        guard !hasEntered, state == .initializing else { return }
        hasEntered = true
        initializationGeneration &+= 1
        let generation = initializationGeneration

        initializationDeadlineTask = Task { @MainActor [weak self, timing] in
            do {
                try await timing.sleep(Self.initializationDuration)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.initializationTimedOut(generation: generation)
        }

        reservationTask = Task { @MainActor [weak self, analysis] in
            let reservation = await analysis.beginReservation()
            guard let self else {
                if let reservation { analysis.cancelReservation(reservation) }
                return
            }
            self.receiveReservation(reservation, generation: generation)
            self.reservationTask = nil
        }
        capturePreparationTask = Task { @MainActor [weak self, capture, configuration, orientation] in
            do {
                try await capture.prepare(
                    configuration: configuration,
                    orientation: orientation
                )
                self?.receiveCapturePreparation(.success(()), generation: generation)
            } catch {
                self?.receiveCapturePreparation(.failure(error), generation: generation)
            }
        }
    }

    func close() {
        switch state {
        case .initializing, .preview:
            beginExit(output: .home(toast: nil), preservingDraft: false)
        case .starting, .recording:
            handleTerminalAtBoundary(RecordingTerminalEvent(reason: .closeDiscard)) {
                self.beginDurableDiscard()
            }
        case .exiting, .terminal:
            break
        }
    }

    func recordButtonTapped() {
        switch state {
        case .preview:
            beginRecordingStart()
        case .starting, .recording:
            stopForUser(boundary: clock.hostTime())
        case .initializing, .exiting, .terminal:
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
        case .initializing, .preview:
            suspendBeforeTrueStart(scene: true)
        case .starting, .recording:
            handleTerminalAtBoundary(RecordingTerminalEvent(reason: .background)) {
                self.suspendBeforeTrueStart(scene: true)
            }
        case .exiting, .terminal:
            break
        }
    }

    func deviceDidLock() {
        switch state {
        case .initializing, .preview:
            suspendBeforeTrueStart(scene: true)
        case .starting, .recording:
            handleTerminalAtBoundary(RecordingTerminalEvent(reason: .lock)) {
                self.suspendBeforeTrueStart(scene: true)
            }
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
        case .starting, .recording:
            handleTerminalAtBoundary(RecordingTerminalEvent(reason: .closeDiscard)) {
                self.beginDurableDiscard()
            }
        case .exiting, .terminal:
            break
        }
    }

    func consumeOutputOnce() -> CameraNavigationOutput? {
        guard !outputWasConsumed, let output else { return nil }
        outputWasConsumed = true
        return output
    }

    private func receiveReservation(
        _ reservation: AnalysisCameraReservation?,
        generation: UInt
    ) {
        guard generation == initializationGeneration else {
            if let reservation { cancelReservationIfNeeded(reservation) }
            return
        }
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

    private func receiveCapturePreparation(
        _ result: Result<Void, any Error>,
        generation: UInt
    ) {
        guard generation == initializationGeneration else { return }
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

    private func initializationTimedOut(generation: UInt) {
        guard generation == initializationGeneration, state == .initializing else { return }
        beginExit(output: .home(toast: .cameraUnavailable), preservingDraft: false)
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
        initializationDeadlineTask?.cancel()
        initializationDeadlineTask = nil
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
            if state == .recording || state == .starting {
                handleTerminalAtBoundary(RecordingTerminalEvent(reason: .background)) {
                    self.suspendBeforeTrueStart(interruption: true)
                }
            } else {
                suspendBeforeTrueStart(interruption: true)
            }
        case .systemPressure(.critical), .systemPressure(.shutdown):
            if state == .recording || state == .starting {
                handleTerminalAtBoundary(RecordingTerminalEvent(reason: .runtimeError)) {
                    self.beginExit(
                        output: .home(toast: .deviceTooHot),
                        preservingDraft: false
                    )
                }
            } else {
                beginExit(output: .home(toast: .deviceTooHot), preservingDraft: false)
            }
        case .thermal(.critical), .thermal(.shutdown):
            if state == .recording || state == .starting {
                handleTerminalAtBoundary(RecordingTerminalEvent(reason: .criticalThermal)) {
                    self.beginExit(
                        output: .home(toast: .deviceTooHot),
                        preservingDraft: false
                    )
                }
            } else {
                beginExit(output: .home(toast: .deviceTooHot), preservingDraft: false)
            }
        case let .terminal(event):
            if state == .recording || state == .starting {
                handleTerminalAtBoundary(event) {
                    self.capture.discard()
                    self.beginExit(
                        output: .home(toast: .recordingFailed),
                        preservingDraft: false
                    )
                }
            }
        case .systemPressure(.serious), .thermal(.serious):
            break
        }
    }

    private func stopRecording(_ event: RecordingTerminalEvent) {
        guard state == .recording else { return }
        guard let event = capture.resolveTerminalEvent(event).terminalEvent else { return }
        let boundary = clock.hostTime()
        let handle = capture.stop(boundary: boundary)
        finishRecordingStop(event, boundary: boundary, handle: handle)
    }

    private func stopForUser(boundary: CMTime) {
        let result = capture.requestUserStop(boundary: boundary)
        if state == .starting,
           let commonStartHostTime = result.boundaryState.commonStartHostTime {
            recordingDidStart(at: commonStartHostTime)
        }
        let candidate = RecordingTerminalEvent(reason: .userStop)
        guard state == .recording,
              result.boundaryState.terminalEvent == candidate else { return }
        finishRecordingStop(
            candidate,
            boundary: boundary,
            handle: result.finalizationHandle
        )
    }

    private func finishRecordingStop(
        _ event: RecordingTerminalEvent,
        boundary: CMTime,
        handle: RecordingFinalizationHandle?
    ) {
        if event.haptic == .light { haptics.light() }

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

        let finalizationLease = handle.isCompleted ? nil : RecordingFinalizationBackgroundLease(
            handle: handle,
            backgroundTasks: finalizationBackgroundTasks
        )
        let duration = provisionalDuration(stoppingAt: boundary)
        let preparation = CameraUploadPreparation(
            draftPaths: draftPaths,
            finalizationHandle: handle,
            finalizationLease: finalizationLease,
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

    private func handleTerminalAtBoundary(
        _ candidate: RecordingTerminalEvent,
        beforeTrueStart: () -> Void
    ) {
        let boundary = capture.resolveTerminalEvent(candidate)
        if state == .starting, let commonStartHostTime = boundary.commonStartHostTime {
            recordingDidStart(at: commonStartHostTime)
        }
        guard let accepted = boundary.terminalEvent else { return }
        if state == .recording {
            if accepted.reason == .closeDiscard {
                beginDurableDiscard()
            } else {
                stopRecording(accepted)
            }
        } else if state == .starting {
            if accepted == candidate {
                beforeTrueStart()
            } else {
                capture.discard()
                beginExit(output: .home(toast: .recordingFailed), preservingDraft: false)
            }
        }
    }

    private func beginDurableDiscard() {
        guard discardTask == nil else { return }
        guard let paths = currentDraftPaths else {
            cancelPendingStart()
            beginExit(output: .home(toast: nil), preservingDraft: false)
            return
        }
        let previousState = state
        endActivePinch()
        exitVisualDisposition = .hiddenControls
        state = .exiting
        storageTask?.cancel()
        storageTask = nil
        invalidateStart()
        discardTask = Task { @MainActor [self, analysis, identity] in
            guard await analysis.discardDraft(paths, identity) else {
                capture.clearTerminalEvent(RecordingTerminalEvent(reason: .closeDiscard))
                state = previousState
                if previousState == .recording { startStoragePolling() }
                discardTask = nil
                return
            }
            guard state == .exiting else { return }
            capture.discard()
            currentDraftPaths = nil
            state = previousState
            beginExit(output: .home(toast: nil), preservingDraft: false)
            discardTask = nil
        }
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
            nil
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
        initializationGeneration &+= 1
        initializationDeadlineTask?.cancel()
        initializationDeadlineTask = nil
        capturePreparationTask?.cancel()
        reservationTask?.cancel()
        reservationTask = nil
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
