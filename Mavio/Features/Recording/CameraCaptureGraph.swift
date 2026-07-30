@preconcurrency import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

enum CameraCaptureVideoDevice: Equatable, Sendable {
    case rearBuiltInWideAngle
}

enum CameraCaptureStabilization: Equatable, Sendable {
    case off
}

enum CameraCaptureColor: Equatable, Sendable {
    case rec709SDR8Bit
}

enum CameraCaptureContinuousMode: Equatable, Sendable {
    case continuous
}

struct CameraCaptureVideoConfiguration: Equatable, Sendable {
    let device: CameraCaptureVideoDevice
    let minimumFrameDuration: CMTime
    let maximumFrameDuration: CMTime
    let allowsAutomaticFrameRateSwitching: Bool
    let stabilization: CameraCaptureStabilization
    let color: CameraCaptureColor
    let deliversPhysicallyUprightLandscapeFrames: Bool
    let orientation: RecordingLandscapeOrientation
    let enablesDistortionCorrectionWhenSupported: Bool
    let enablesLowLightBoost: Bool
    let focusMode: CameraCaptureContinuousMode
    let exposureMode: CameraCaptureContinuousMode
    let whiteBalanceMode: CameraCaptureContinuousMode
    let pointOfInterest: CGPoint
    let exposureBias: Float
    let monitorsSubjectAreaChanges: Bool
    let prefersFarFocusRangeWhenSupported: Bool
    let enablesSmoothAutofocusWhenSupported: Bool
    let enablesFaceDrivenAutofocus: Bool
    let enablesFaceDrivenAutoexposure: Bool

    init(
        recording: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation
    ) {
        device = .rearBuiltInWideAngle
        minimumFrameDuration = recording.frameDuration
        maximumFrameDuration = recording.frameDuration
        allowsAutomaticFrameRateSwitching = false
        stabilization = .off
        color = .rec709SDR8Bit
        deliversPhysicallyUprightLandscapeFrames = true
        self.orientation = orientation
        enablesDistortionCorrectionWhenSupported = true
        enablesLowLightBoost = false
        focusMode = .continuous
        exposureMode = .continuous
        whiteBalanceMode = .continuous
        pointOfInterest = CGPoint(x: 0.5, y: 0.5)
        exposureBias = 0
        monitorsSubjectAreaChanges = true
        prefersFarFocusRangeWhenSupported = true
        enablesSmoothAutofocusWhenSupported = true
        enablesFaceDrivenAutofocus = false
        enablesFaceDrivenAutoexposure = false
    }
}

enum CameraCaptureAudioCategory: Equatable, Sendable {
    case record
}

enum CameraCaptureAudioMode: Equatable, Sendable {
    case measurement
}

enum CameraCaptureAudioInputPreference: Equatable, Sendable {
    case rearBuiltInThenDefaultBuiltIn
}

enum CameraCaptureAudioBitRateControl: Equatable, Sendable {
    case constant
}

struct CameraCaptureAudioConfiguration: Equatable, Sendable {
    let category: CameraCaptureAudioCategory = .record
    let mode: CameraCaptureAudioMode = .measurement
    let allowsMixing = false
    let allowsBluetooth = false
    let allowsBluetoothHFP = false
    let inputPreference: CameraCaptureAudioInputPreference = .rearBuiltInThenDefaultBuiltIn
    let enablesVoiceProcessing = false
    let sampleRate = 48_000.0
    let channelCount = 1
    let bitRate = 128_000
    let bitRateControl: CameraCaptureAudioBitRateControl = .constant
    let resamplesWhenRequired = true
    let notifiesOthersOnDeactivation = true
}

enum CameraMicrophoneOrientation: Equatable, Sendable {
    case back
    case front
    case unspecified
}

struct CameraMicrophoneCandidate: Equatable, Sendable {
    let id: String
    let isBuiltIn: Bool
    let isDefaultBuiltIn: Bool
    let orientation: CameraMicrophoneOrientation
}

enum CameraMicrophoneSelection {
    static func select(
        from candidates: [CameraMicrophoneCandidate]
    ) -> CameraMicrophoneCandidate? {
        candidates.first(where: { $0.isBuiltIn && $0.orientation == .back })
            ?? candidates.first(where: { $0.isBuiltIn && $0.isDefaultBuiltIn })
    }
}

enum CameraAudioRoutePolicy {
    static func hasLostBuiltInMicrophone(
        currentInputPortTypes: [AVAudioSession.Port]
    ) -> Bool {
        !currentInputPortTypes.contains(.builtInMic)
    }
}

struct CameraCaptureGraphConfiguration: Sendable {
    let recording: RecordingConfiguration
    let video: CameraCaptureVideoConfiguration
    let audio: CameraCaptureAudioConfiguration
    let orientation: RecordingLandscapeOrientation
    let zoom: CGFloat

    init(
        recording: RecordingConfiguration,
        orientation: RecordingLandscapeOrientation,
        zoom: CGFloat
    ) {
        self.recording = recording
        video = CameraCaptureVideoConfiguration(
            recording: recording,
            orientation: orientation
        )
        audio = CameraCaptureAudioConfiguration()
        self.orientation = orientation
        self.zoom = zoom
    }
}

enum CameraSystemPressureLevel: Equatable, Sendable {
    case serious
    case critical
    case shutdown
}

enum CameraThermalLevel: Equatable, Sendable {
    case serious
    case critical
    case shutdown
}

enum CameraCaptureGraphEvent: Equatable, Sendable {
    case previewFrame
    case microphoneWarm
    case encoderReady
    case videoTrackStarted
    case audioTrackStarted
    case recordingStarted(CMTime)
    case mediaServicesReset
    case interruptionBegan
    case interruptionEnded
    case systemPressure(CameraSystemPressureLevel)
    case thermal(CameraThermalLevel)
    case microphoneRouteLost
    case captureFailed
    case terminal(RecordingTerminalEvent)
}

struct CameraCaptureHostTimeConverter: Sendable {
    typealias Conversion = @Sendable (CMTime, CMClock?) -> CMTime

    private let conversion: Conversion

    init(_ conversion: @escaping Conversion) {
        self.conversion = conversion
    }

    func convert(_ sourceTime: CMTime, from sourceClock: CMClock?) -> CMTime {
        conversion(sourceTime, sourceClock)
    }

    static let live = CameraCaptureHostTimeConverter { sourceTime, sourceClock in
        guard let sourceClock else { return .invalid }
        return CMSyncConvertTime(
            sourceTime,
            from: sourceClock,
            to: CMClockGetHostTimeClock()
        )
    }

    static let identity = CameraCaptureHostTimeConverter { sourceTime, _ in sourceTime }
}

struct CameraCaptureEncoderWarmupRequest: Sendable {
    let width: Int32
    let height: Int32
    let codecType: CMVideoCodecType
    let imageBufferMediaSubtype: OSType
    let properties: [(VTCompressionProperty, VTCompressionPropertyValue)]

    init(configuration: RecordingConfiguration) {
        width = configuration.captureFormat.width
        height = configuration.captureFormat.height
        codecType = kCMVideoCodecType_HEVC
        imageBufferMediaSubtype = configuration.captureFormat.mediaSubtype
        properties = configuration.videoEncoderProperties
    }
}

struct CameraCaptureEncoderWarmup: Sendable {
    typealias SessionFactory = @Sendable (
        CameraCaptureEncoderWarmupRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?)

    private let sessionFactory: SessionFactory

    init() {
        sessionFactory = { request in Self.makeSystemSession(request) }
    }

    init(sessionFactory: @escaping SessionFactory) {
        self.sessionFactory = sessionFactory
    }

    func prepare(configuration: RecordingConfiguration) -> Bool {
        let request = CameraCaptureEncoderWarmupRequest(configuration: configuration)
        let creation = sessionFactory(request)
        guard creation.status == noErr, let session = creation.session else {
            return false
        }
        defer { session.invalidate() }

        for (property, value) in request.properties {
            guard session.setProperty(property, value: value) == noErr else {
                return false
            }
        }
        return session.prepareToEncodeFrames() == noErr
    }

    private static func makeSystemSession(
        _ request: CameraCaptureEncoderWarmupRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?) {
        let imageBufferAttributes = [
            kCVPixelBufferPixelFormatTypeKey as String: request.imageBufferMediaSubtype,
            kCVPixelBufferWidthKey as String: request.width,
            kCVPixelBufferHeightKey as String: request.height,
        ] as CFDictionary
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: request.width,
            height: request.height,
            codecType: request.codecType,
            encoderSpecification: nil,
            imageBufferAttributes: imageBufferAttributes,
            compressedDataAllocator: nil,
            outputCallback: cameraCaptureNoOpCompressionOutputCallback,
            refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { return (status, nil) }
        return (status, CameraCaptureVTCompressionSession(session: session))
    }
}

private let cameraCaptureNoOpCompressionOutputCallback: VTCompressionOutputCallback = {
    _, _, _, _, _ in
}

private final class CameraCaptureVTCompressionSession: VTCompressionSessionControlling {
    private let session: VTCompressionSession

    init(session: VTCompressionSession) {
        self.session = session
    }

    func setProperty(
        _ property: VTCompressionProperty,
        value: VTCompressionPropertyValue
    ) -> OSStatus {
        VTSessionSetProperty(session, key: property.key, value: value.cfValue)
    }

    func copyProperty(
        _ property: VTCompressionProperty,
        expectedValue: VTCompressionPropertyValue
    ) -> (status: OSStatus, value: VTCompressionPropertyValue?) {
        var value: Unmanaged<CFTypeRef>?
        let status = VTSessionCopyProperty(
            session,
            key: property.key,
            allocator: kCFAllocatorDefault,
            valueOut: &value
        )
        guard status == noErr, let value else { return (status, nil) }
        return (
            status,
            VTCompressionPropertyValue.read(
                value.takeRetainedValue(),
                as: expectedValue
            )
        )
    }

    func prepareToEncodeFrames() -> OSStatus {
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    func invalidate() {
        VTCompressionSessionInvalidate(session)
    }
}

struct CameraCaptureProcessedSample: @unchecked Sendable {
    let payload: CMSampleBuffer
    let sourceTime: CMTime
    let capturedHostTime: CMTime
    let appendResult: RecordingWriterAppendResult
}

private final class CameraCaptureStopBoundaryGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isRecording = false
    private var boundary: CMTime?
    private var writer: RecordingWriter<CMSampleBuffer>?

    var publishedBoundary: CMTime? {
        lock.withLock { boundary }
    }

    func beginRecording(writer: RecordingWriter<CMSampleBuffer>) {
        lock.withLock {
            isRecording = true
            boundary = nil
            self.writer = writer
        }
    }

    func publish(_ boundary: CMTime) -> Bool {
        lock.withLock {
            guard isRecording, self.boundary == nil else { return false }
            self.boundary = boundary
            writer?.closeAdmission(at: boundary)
            return true
        }
    }

    func finishRecording() {
        lock.withLock {
            isRecording = false
            writer = nil
        }
    }

    func reset() {
        lock.withLock {
            isRecording = false
            boundary = nil
            writer = nil
        }
    }
}

final class CameraCaptureSamplePipeline: @unchecked Sendable {
    typealias WriterFactory = @Sendable (
        URL,
        RecordingConfiguration
    ) throws -> RecordingWriter<CMSampleBuffer>

    let queue = DispatchQueue(label: "com.mavio.camera-capture-samples")

    private let queueKey = DispatchSpecificKey<Void>()
    private let hostTimeConverter: CameraCaptureHostTimeConverter
    private let writerFactory: WriterFactory
    private let beforeAppendAdmissionCheck: @Sendable () -> Void
    private let beforeWriterAppend: @Sendable () -> Void
    private let startupSleep: @Sendable (Duration) async throws -> Void
    private let stopBoundaryGate = CameraCaptureStopBoundaryGate()
    private let terminalEventArbiter = RecordingTerminalEventArbiter()
    private var eventHandler: (@MainActor @Sendable (CameraCaptureGraphEvent) -> Void)?
    private var masterClock: CMClock?
    private var writer: RecordingWriter<CMSampleBuffer>?
    private var outputURL: URL?
    private var timeline: RecordingTimeline?
    private var finalizationHandle: RecordingFinalizationHandle?
    private var requiresActivationReset = false
    private var finalizingDiscardURLs: Set<URL> = []
    private var hasPreviewFrame = false
    private var hasMicrophoneWarmup = false
    private var hasBegunWriterSession = false
    private var hasStartedVideoTrack = false
    private var hasStartedAudioTrack = false
    private var hasEmittedRecordingStarted = false
    private var hasEmittedCaptureFailure = false
    private var acceptsSamplesForActivation = false
    private var activationGeneration: UInt = 0
    private var startupDeadlineGeneration: UInt = 0
    private var startupDeadlineTask: Task<Void, Never>?

    init(
        hostTimeConverter: CameraCaptureHostTimeConverter = .live,
        writerFactory: @escaping WriterFactory = { outputURL, configuration in
            try RecordingWriter.makeAVFoundationWriter(
                outputURL: outputURL,
                configuration: configuration
            )
        },
        beforeAppendAdmissionCheck: @escaping @Sendable () -> Void = {},
        beforeWriterAppend: @escaping @Sendable () -> Void = {},
        startupSleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        }
    ) {
        self.hostTimeConverter = hostTimeConverter
        self.writerFactory = writerFactory
        self.beforeAppendAdmissionCheck = beforeAppendAdmissionCheck
        self.beforeWriterAppend = beforeWriterAppend
        self.startupSleep = startupSleep
        queue.setSpecific(key: queueKey, value: ())
    }

    var publishedStopBoundary: CMTime? {
        stopBoundaryGate.publishedBoundary
    }

    var recordingBoundaryState: RecordingCaptureBoundaryState {
        terminalEventArbiter.state
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        terminalEventArbiter.acceptAndReturn(candidate)
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        terminalEventArbiter.resolve(candidate)
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {
        terminalEventArbiter.clear(expected)
    }

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        let candidate = RecordingTerminalEvent(reason: .userStop)
        let state = terminalEventArbiter.resolveUserStopAfterCommonStart(candidate)
        guard state.terminalEvent == candidate,
              stopBoundaryGate.publish(boundary) else {
            return RecordingCaptureUserStopResult(
                boundaryState: state,
                finalizationHandle: nil
            )
        }
        return RecordingCaptureUserStopResult(
            boundaryState: state,
            finalizationHandle: withQueue {
                requestStopOnQueue(boundary: boundary, boundaryWasPublished: true)
            }
        )
    }

    func invalidateReadinessGeneration() {
        withQueue {
            acceptsSamplesForActivation = false
            activationGeneration &+= 1
        }
    }

    func setEventHandler(
        _ eventHandler: @escaping @MainActor @Sendable (CameraCaptureGraphEvent) -> Void
    ) {
        withQueue { self.eventHandler = eventHandler }
    }

    func ensureCanResetForActivation() throws {
        try withQueue {
            if let finalizationHandle, !finalizationHandle.isCompleted {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
        }
    }

    func resetForActivation(masterClock: CMClock?) throws {
        try withQueue {
            if let finalizationHandle, !finalizationHandle.isCompleted {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            cancelStartupDeadline()
            activationGeneration &+= 1
            terminalEventArbiter.reset()
            self.masterClock = masterClock
            writer = nil
            outputURL = nil
            timeline = nil
            finalizationHandle = nil
            requiresActivationReset = false
            hasPreviewFrame = false
            hasMicrophoneWarmup = false
            hasBegunWriterSession = false
            hasStartedVideoTrack = false
            hasStartedAudioTrack = false
            hasEmittedRecordingStarted = false
            hasEmittedCaptureFailure = false
            acceptsSamplesForActivation = true
            stopBoundaryGate.reset()
        }
    }

    func startRecording(
        outputURL: URL,
        configuration: RecordingConfiguration,
        createdAt: Date
    ) throws {
        try withQueue {
            guard writer == nil,
                  finalizationHandle == nil,
                  !requiresActivationReset,
                  !finalizingDiscardURLs.contains(outputURL) else {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            let createdWriter: RecordingWriter<CMSampleBuffer>
            do {
                createdWriter = try writerFactory(outputURL, configuration)
            } catch {
                try? FileManager.default.removeItem(at: outputURL)
                throw error
            }
            writer = createdWriter
            self.outputURL = outputURL
            timeline = RecordingTimeline(createdAt: createdAt)
            hasBegunWriterSession = false
            hasStartedVideoTrack = false
            hasStartedAudioTrack = false
            hasEmittedRecordingStarted = false
            hasEmittedCaptureFailure = false
            terminalEventArbiter.reset()
            stopBoundaryGate.beginRecording(writer: createdWriter)
            scheduleStartupDeadline()
        }
    }

    @discardableResult
    func process(
        _ sampleBuffer: CMSampleBuffer,
        track: RecordingMediaTrack
    ) -> CameraCaptureProcessedSample? {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return processOnQueue(sampleBuffer, track: track)
        }
        let sampleBuffer = CameraCaptureSampleBuffer(value: sampleBuffer)
        return queue.sync {
            processOnQueue(sampleBuffer.value, track: track)
        }
    }

    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle? {
        guard stopBoundaryGate.publish(boundary) else { return nil }
        return withQueue { () -> RecordingFinalizationHandle? in
            requestStopOnQueue(boundary: boundary, boundaryWasPublished: true)
        }
    }

    private func requestStopOnQueue(
        boundary: CMTime,
        boundaryWasPublished: Bool = false
    ) -> RecordingFinalizationHandle? {
        dispatchPrecondition(condition: .onQueue(queue))
        guard boundaryWasPublished || stopBoundaryGate.publish(boundary) else { return nil }
        cancelStartupDeadline()
        guard let writer else {
            stopBoundaryGate.reset()
            return nil
        }
        let maximumSourceTime = timeline?.provisionalDuration(stoppingAt: boundary)
        let handle = writer.requestStop(
            boundary: boundary,
            maximumSourceTime: maximumSourceTime
        )
        writer.completeAcceptedVideoFlush()
        self.writer = nil
        timeline = nil
        finalizationHandle = handle
        requiresActivationReset = true
        stopBoundaryGate.finishRecording()
        return handle
    }

    func discard(boundary: CMTime) {
        guard stopBoundaryGate.publish(boundary) else { return }
        let discarded: (RecordingFinalizationHandle, URL)? = withQueue {
            cancelStartupDeadline()
            guard let writer, let outputURL else {
                stopBoundaryGate.reset()
                return nil
            }
            let maximumSourceTime = timeline?.provisionalDuration(stoppingAt: boundary)
            let handle = writer.requestStop(
                boundary: boundary,
                maximumSourceTime: maximumSourceTime
            )
            writer.completeAcceptedVideoFlush()
            self.writer = nil
            self.outputURL = nil
            timeline = nil
            finalizingDiscardURLs.insert(outputURL)
            stopBoundaryGate.finishRecording()
            return (handle, outputURL)
        }
        guard let discarded else { return }
        Task { [weak self] in
            _ = try? await discarded.0.value()
            try? FileManager.default.removeItem(at: discarded.1)
            self?.queue.async { [weak self] in
                self?.finalizingDiscardURLs.remove(discarded.1)
            }
        }
    }

    private func processOnQueue(
        _ sampleBuffer: CMSampleBuffer,
        track: RecordingMediaTrack
    ) -> CameraCaptureProcessedSample? {
        dispatchPrecondition(condition: .onQueue(queue))
        guard acceptsSamplesForActivation else { return nil }
        emitReadinessIfNeeded(for: track)
        guard let writer, var timeline else { return nil }

        let sourceTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard sourceTime.isValid else { return nil }
        let capturedHostTime = hostTimeConverter.convert(sourceTime, from: masterClock)
        guard capturedHostTime.isValid else {
            emitTerminalFailureIfNeeded(reason: .runtimeError)
            return nil
        }

        do {
            _ = try timeline.observeFirstSample(
                track: track,
                sourceTime: sourceTime,
                hostTime: capturedHostTime
            )
        } catch let error as RecordingTimelineError {
            self.timeline = timeline
            let reason: RecordingTerminalReason = error == .startupTimedOut
                ? .startupFailure
                : .runtimeError
            emitTerminalFailureIfNeeded(reason: reason)
            return nil
        } catch {
            self.timeline = timeline
            emitTerminalFailureIfNeeded(reason: .runtimeError)
            return nil
        }
        self.timeline = timeline

        guard let normalizedTime = timeline.normalizedTime(
            for: track,
            sourceTime: sourceTime
        ),
        let retimed = retime(sampleBuffer, track: track, timeline: timeline) else {
            return nil
        }

        beforeAppendAdmissionCheck()
        if let boundary = stopBoundaryGate.publishedBoundary,
           CMTimeCompare(capturedHostTime, boundary) > 0 {
            return nil
        }

        if !hasBegunWriterSession {
            hasBegunWriterSession = true
            writer.beginSession(atSourceTime: .zero)
        }
        let sample = RecordingWriterSample(
            payload: retimed,
            sourceTime: normalizedTime,
            duration: sampleDuration(retimed, fallback: nil),
            capturedHostTime: capturedHostTime
        )
        beforeWriterAppend()
        let result: RecordingWriterAppendResult
        switch track {
        case .video:
            result = writer.appendVideoRespectingAdmission(sample)
            if result == .appended, !hasStartedVideoTrack {
                hasStartedVideoTrack = true
                emit(.videoTrackStarted)
            }
        case .audio:
            result = writer.appendAudioRespectingAdmission(sample)
            if result == .appended, !hasStartedAudioTrack {
                hasStartedAudioTrack = true
                emit(.audioTrackStarted)
            }
        }
        if hasStartedVideoTrack,
           hasStartedAudioTrack,
           !hasEmittedRecordingStarted,
           let commonStart = timeline.start {
            if terminalEventArbiter.establishCommonStart(at: commonStart.hostTime) {
                hasEmittedRecordingStarted = true
                cancelStartupDeadline()
                emit(.recordingStarted(commonStart.hostTime))
            }
        }
        if case .terminal = result {
            emitTerminalFailureIfNeeded(reason: .writerFailure)
        }
        return CameraCaptureProcessedSample(
            payload: retimed,
            sourceTime: normalizedTime,
            capturedHostTime: capturedHostTime,
            appendResult: result
        )
    }

    private func retime(
        _ sampleBuffer: CMSampleBuffer,
        track: RecordingMediaTrack,
        timeline: RecordingTimeline
    ) -> CMSampleBuffer? {
        guard let start = timeline.start else { return nil }
        var timingCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(
            sampleBuffer,
            entryCount: 0,
            arrayToFill: nil,
            entriesNeededOut: &timingCount
        ) == noErr,
        timingCount > 0 else {
            return nil
        }
        var timing = Array(
            repeating: CMSampleTimingInfo(
                duration: .invalid,
                presentationTimeStamp: .invalid,
                decodeTimeStamp: .invalid
            ),
            count: timingCount
        )
        guard CMSampleBufferGetSampleTimingInfoArray(
            sampleBuffer,
            entryCount: timingCount,
            arrayToFill: &timing,
            entriesNeededOut: &timingCount
        ) == noErr else {
            return nil
        }

        let sourceOrigin = start.sourceTime(for: track)
        for index in timing.indices {
            guard let presentationTime = timeline.normalizedTime(
                for: track,
                sourceTime: timing[index].presentationTimeStamp
            ) else {
                return nil
            }
            timing[index].presentationTimeStamp = presentationTime
            if timing[index].decodeTimeStamp.isValid {
                timing[index].decodeTimeStamp = CMTimeConvertScale(
                    CMTimeSubtract(timing[index].decodeTimeStamp, sourceOrigin),
                    timescale: track.timescale,
                    method: .default
                )
            }
        }

        var retimed: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sampleBuffer,
            sampleTimingEntryCount: timing.count,
            sampleTimingArray: &timing,
            sampleBufferOut: &retimed
        ) == noErr else {
            return nil
        }
        return retimed
    }

    private func emitReadinessIfNeeded(for track: RecordingMediaTrack) {
        switch track {
        case .video where !hasPreviewFrame:
            hasPreviewFrame = true
            emit(.previewFrame)
        case .audio where !hasMicrophoneWarmup:
            hasMicrophoneWarmup = true
            emit(.microphoneWarm)
        default:
            break
        }
    }

    private func emitTerminalFailureIfNeeded(reason: RecordingTerminalReason) {
        guard !hasEmittedCaptureFailure else { return }
        hasEmittedCaptureFailure = true
        cancelStartupDeadline()
        let accepted = terminalEventArbiter.acceptAndReturn(
            RecordingTerminalEvent(reason: reason)
        )
        emit(.terminal(accepted))
    }

    private func emit(_ event: CameraCaptureGraphEvent) {
        guard let eventHandler else { return }
        let generation = activationGeneration
        Task { @MainActor [weak self] in
            guard self?.isCurrentActivationGeneration(generation) == true else { return }
            eventHandler(event)
        }
    }

    private func scheduleStartupDeadline() {
        cancelStartupDeadline()
        let generation = startupDeadlineGeneration
        startupDeadlineTask = Task { [weak self, startupSleep] in
            do {
                try await startupSleep(.seconds(3))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.queue.async { [weak self] in
                self?.expireStartup(generation: generation)
            }
        }
    }

    private func cancelStartupDeadline() {
        startupDeadlineGeneration &+= 1
        startupDeadlineTask?.cancel()
        startupDeadlineTask = nil
    }

    private func expireStartup(generation: UInt) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard generation == startupDeadlineGeneration,
              writer != nil,
              var timeline,
              timeline.expireStartup() else {
            return
        }
        self.timeline = timeline
        startupDeadlineTask = nil
        emitTerminalFailureIfNeeded(reason: .startupFailure)
    }

    private func isCurrentActivationGeneration(_ generation: UInt) -> Bool {
        withQueue { activationGeneration == generation }
    }

    private func sampleDuration(
        _ sampleBuffer: CMSampleBuffer,
        fallback: CMTime?
    ) -> CMTime {
        let duration = CMSampleBufferGetDuration(sampleBuffer)
        if duration.isValid,
           !duration.isIndefinite,
           CMTimeCompare(duration, .zero) > 0 {
            return duration
        }
        if let fallback { return fallback }
        if let format = CMSampleBufferGetFormatDescription(sampleBuffer),
           let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(format),
           streamDescription.pointee.mSampleRate > 0 {
            return CMTime(
                seconds: Double(CMSampleBufferGetNumSamples(sampleBuffer))
                    / streamDescription.pointee.mSampleRate,
                preferredTimescale: 48_000
            )
        }
        return .zero
    }

    private func withQueue<T>(_ operation: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return try operation()
        }
        return try queue.sync(execute: operation)
    }
}

private final class CameraCaptureOutputDelegate: NSObject,
                                                 AVCaptureVideoDataOutputSampleBufferDelegate,
                                                 AVCaptureAudioDataOutputSampleBufferDelegate,
                                                 @unchecked Sendable {
    private let track: RecordingMediaTrack
    private let pipeline: CameraCaptureSamplePipeline

    init(track: RecordingMediaTrack, pipeline: CameraCaptureSamplePipeline) {
        self.track = track
        self.pipeline = pipeline
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        dispatchPrecondition(condition: .onQueue(pipeline.queue))
        pipeline.process(sampleBuffer, track: track)
    }
}

@MainActor
protocol CameraCaptureGraphing: AnyObject {
    var eventHandler: ((CameraCaptureGraphEvent) -> Void)? { get set }
    var recordingBoundaryState: RecordingCaptureBoundaryState { get }

    func activate(configuration: CameraCaptureGraphConfiguration) async throws
    func startRecording(draft: RecordingDraft) throws
    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent
    func resolveTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingCaptureBoundaryState
    func clearTerminalEvent(_ expected: RecordingTerminalEvent)
    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult
    func invalidateReadinessGeneration()
    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle?
    func discard()
    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws
    func setZoom(_ zoom: CGFloat) throws
    func cleanup() async
}

extension CameraCaptureGraphing {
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
            finalizationHandle: state.commonStartHostTime == nil ? nil : requestStop(
                boundary: boundary
            )
        )
    }

    func invalidateReadinessGeneration() {}
}

@MainActor
protocol CameraCaptureHardwareConfiguring: AnyObject {
    func activateAudioSession(configuration: CameraCaptureAudioConfiguration) throws
    func availableMicrophones() -> [CameraMicrophoneCandidate]
    func selectMicrophone(
        _ microphone: CameraMicrophoneCandidate,
        channelCount: Int
    ) throws
    func configureCaptureSession(
        _ captureSession: AVCaptureSession,
        configuration: CameraCaptureGraphConfiguration,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) throws -> AVCaptureDevice?
    func deactivateAudioSession(notifyOthers: Bool) throws
}

struct CameraCaptureAudioDataSourceDescriptor: Equatable {
    let id: String
    let orientation: AVAudioSession.Orientation?
}

struct CameraCaptureAudioInputDescriptor: Equatable {
    let id: String
    let portType: AVAudioSession.Port
    let dataSources: [CameraCaptureAudioDataSourceDescriptor]
}

struct CameraCaptureFormatDescriptor {
    let id: String
    let width: Int32
    let height: Int32
    let mediaSubtype: OSType
    let frameRateRanges: [ClosedRange<Double>]
    let colorSpaces: [AVCaptureColorSpace]
    fileprivate let systemFormat: AVCaptureDevice.Format?

    init(
        id: String,
        width: Int32,
        height: Int32,
        mediaSubtype: OSType,
        frameRateRanges: [ClosedRange<Double>],
        colorSpaces: [AVCaptureColorSpace]
    ) {
        self.id = id
        self.width = width
        self.height = height
        self.mediaSubtype = mediaSubtype
        self.frameRateRanges = frameRateRanges
        self.colorSpaces = colorSpaces
        systemFormat = nil
    }

    fileprivate init(id: String, format: AVCaptureDevice.Format) {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        self.id = id
        width = dimensions.width
        height = dimensions.height
        mediaSubtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
        frameRateRanges = format.videoSupportedFrameRateRanges.map {
            $0.minFrameRate...$0.maxFrameRate
        }
        colorSpaces = format.supportedColorSpaces
        systemFormat = format
    }
}

struct CameraCaptureDeviceReference {
    let id: String
    fileprivate let systemDevice: AVCaptureDevice?

    init(id: String) {
        self.id = id
        systemDevice = nil
    }

    fileprivate init(device: AVCaptureDevice) {
        id = device.uniqueID
        systemDevice = device
    }
}

struct CameraCaptureInputReference {
    let id: String
    fileprivate let systemInput: AVCaptureInput?

    init(id: String) {
        self.id = id
        systemInput = nil
    }

    fileprivate init(device: CameraCaptureDeviceReference, input: AVCaptureInput) {
        id = "\(device.id)-input"
        systemInput = input
    }
}

enum CameraCaptureOutputKind: Equatable {
    case video
    case audio
}

@MainActor
protocol CameraCaptureAudioSessionEffecting: AnyObject {
    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws
    func setPreferredSampleRate(_ sampleRate: Double) throws
    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws
    func availableInputs() -> [CameraCaptureAudioInputDescriptor]
    func setPreferredDataSource(inputID: String, dataSourceID: String?) throws
    func setPreferredInput(_ inputID: String?) throws
    func setPreferredInputNumberOfChannels(_ channelCount: Int) throws
}

@MainActor
protocol CameraCaptureVideoDeviceEffecting: AnyObject {
    var reference: CameraCaptureDeviceReference { get }
    var formats: [CameraCaptureFormatDescriptor] { get }
    var maxAvailableVideoZoomFactor: CGFloat { get }
    var isGeometricDistortionCorrectionSupported: Bool { get }
    var isLowLightBoostSupported: Bool { get }
    var isFocusPointOfInterestSupported: Bool { get }
    var isExposurePointOfInterestSupported: Bool { get }
    var isAutoFocusRangeRestrictionSupported: Bool { get }
    var isSmoothAutoFocusSupported: Bool { get }

    func lockForConfiguration() throws
    func unlockForConfiguration()
    func setActiveFormat(_ format: CameraCaptureFormatDescriptor)
    func setAutoVideoFrameRateEnabled(_ enabled: Bool)
    func setFrameDurations(minimum: CMTime, maximum: CMTime)
    func setVideoHDR(automaticallyAdjusts: Bool, enabled: Bool)
    func setActiveColorSpace(_ colorSpace: AVCaptureColorSpace)
    func setGeometricDistortionCorrectionEnabled(_ enabled: Bool)
    func setLowLightBoostAutomaticallyEnabled(_ enabled: Bool)
    func supportsFocusMode(_ mode: AVCaptureDevice.FocusMode) -> Bool
    func supportsExposureMode(_ mode: AVCaptureDevice.ExposureMode) -> Bool
    func supportsWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode) -> Bool
    func setFocusPoint(_ point: CGPoint)
    func setFaceDrivenAutoFocus(automaticallyAdjusts: Bool, enabled: Bool)
    func setAutoFocusRangeRestriction(_ restriction: AVCaptureDevice.AutoFocusRangeRestriction)
    func setSmoothAutoFocusEnabled(_ enabled: Bool)
    func setFocusMode(_ mode: AVCaptureDevice.FocusMode)
    func setExposurePoint(_ point: CGPoint)
    func setFaceDrivenAutoExposure(automaticallyAdjusts: Bool, enabled: Bool)
    func setExposureTargetBias(_ bias: Float)
    func setExposureMode(_ mode: AVCaptureDevice.ExposureMode)
    func setWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode)
    func setSubjectAreaChangeMonitoringEnabled(_ enabled: Bool)
    func setZoom(_ zoom: CGFloat)
}

@MainActor
protocol CameraCaptureVideoConnectionEffecting: AnyObject {
    func setPreferredVideoStabilizationMode(_ mode: AVCaptureVideoStabilizationMode)
    func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool
    func setVideoRotationAngle(_ angle: CGFloat)
}

@MainActor
protocol CameraCaptureSessionEffecting: AnyObject {
    func beginConfiguration(
        _ session: AVCaptureSession,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    )
    func commitConfiguration()
    func removeAllInputs()
    func removeAllOutputs()
    func setSessionPreset(_ preset: AVCaptureSession.Preset)
    func setAutomaticallyConfiguresCaptureDeviceForWideColor(_ enabled: Bool)
    func rearWideVideoDevice() -> (any CameraCaptureVideoDeviceEffecting)?
    func defaultAudioDevice() -> CameraCaptureDeviceReference?
    func makeInput(for device: CameraCaptureDeviceReference) throws -> CameraCaptureInputReference
    func canAddInput(_ input: CameraCaptureInputReference) -> Bool
    func addInput(_ input: CameraCaptureInputReference)
    func removeInput(_ input: CameraCaptureInputReference)
    func setVideoSettings(_ settings: [String: Any], on output: AVCaptureVideoDataOutput)
    func canAddOutput(_ kind: CameraCaptureOutputKind) -> Bool
    func addOutput(_ kind: CameraCaptureOutputKind)
    func removeOutput(_ kind: CameraCaptureOutputKind)
    func videoConnection(
        for output: AVCaptureVideoDataOutput
    ) -> (any CameraCaptureVideoConnectionEffecting)?
}

@MainActor
private final class CameraCaptureAVAudioSessionEffects: CameraCaptureAudioSessionEffecting {
    private let session: AVAudioSession

    init(session: AVAudioSession) {
        self.session = session
    }

    func setCategory(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) throws {
        try session.setCategory(category, mode: mode, options: options)
    }

    func setPreferredSampleRate(_ sampleRate: Double) throws {
        try session.setPreferredSampleRate(sampleRate)
    }

    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws {
        try session.setActive(active, options: options)
    }

    func availableInputs() -> [CameraCaptureAudioInputDescriptor] {
        (session.availableInputs ?? []).map { input in
            CameraCaptureAudioInputDescriptor(
                id: input.uid,
                portType: input.portType,
                dataSources: (input.dataSources ?? []).map { source in
                    CameraCaptureAudioDataSourceDescriptor(
                        id: String(describing: source.dataSourceID),
                        orientation: source.orientation
                    )
                }
            )
        }
    }

    func setPreferredDataSource(inputID: String, dataSourceID: String?) throws {
        guard let input = session.availableInputs?.first(where: { $0.uid == inputID }) else {
            throw CameraCaptureGraphError.builtInMicrophoneUnavailable
        }
        let source = input.dataSources?.first {
            String(describing: $0.dataSourceID) == dataSourceID
        }
        try input.setPreferredDataSource(source)
    }

    func setPreferredInput(_ inputID: String?) throws {
        let input = inputID.flatMap { id in
            session.availableInputs?.first(where: { $0.uid == id })
        }
        try session.setPreferredInput(input)
    }

    func setPreferredInputNumberOfChannels(_ channelCount: Int) throws {
        try session.setPreferredInputNumberOfChannels(channelCount)
    }
}

@MainActor
private final class CameraCaptureAVVideoDeviceEffects: CameraCaptureVideoDeviceEffecting {
    private let device: AVCaptureDevice

    init(device: AVCaptureDevice) {
        self.device = device
    }

    var reference: CameraCaptureDeviceReference { CameraCaptureDeviceReference(device: device) }
    var formats: [CameraCaptureFormatDescriptor] {
        device.formats.enumerated().map {
            CameraCaptureFormatDescriptor(id: String($0.offset), format: $0.element)
        }
    }
    var maxAvailableVideoZoomFactor: CGFloat { device.maxAvailableVideoZoomFactor }
    var isGeometricDistortionCorrectionSupported: Bool {
        device.isGeometricDistortionCorrectionSupported
    }
    var isLowLightBoostSupported: Bool { device.isLowLightBoostSupported }
    var isFocusPointOfInterestSupported: Bool { device.isFocusPointOfInterestSupported }
    var isExposurePointOfInterestSupported: Bool { device.isExposurePointOfInterestSupported }
    var isAutoFocusRangeRestrictionSupported: Bool {
        device.isAutoFocusRangeRestrictionSupported
    }
    var isSmoothAutoFocusSupported: Bool { device.isSmoothAutoFocusSupported }

    func lockForConfiguration() throws { try device.lockForConfiguration() }
    func unlockForConfiguration() { device.unlockForConfiguration() }
    func setActiveFormat(_ format: CameraCaptureFormatDescriptor) {
        if let systemFormat = format.systemFormat { device.activeFormat = systemFormat }
    }
    func setAutoVideoFrameRateEnabled(_ enabled: Bool) {
        if #available(iOS 18.0, *) { device.isAutoVideoFrameRateEnabled = enabled }
    }
    func setFrameDurations(minimum: CMTime, maximum: CMTime) {
        device.activeVideoMinFrameDuration = minimum
        device.activeVideoMaxFrameDuration = maximum
    }
    func setVideoHDR(automaticallyAdjusts: Bool, enabled: Bool) {
        device.automaticallyAdjustsVideoHDREnabled = automaticallyAdjusts
        device.isVideoHDREnabled = enabled
    }
    func setActiveColorSpace(_ colorSpace: AVCaptureColorSpace) {
        device.activeColorSpace = colorSpace
    }
    func setGeometricDistortionCorrectionEnabled(_ enabled: Bool) {
        device.isGeometricDistortionCorrectionEnabled = enabled
    }
    func setLowLightBoostAutomaticallyEnabled(_ enabled: Bool) {
        device.automaticallyEnablesLowLightBoostWhenAvailable = enabled
    }
    func supportsFocusMode(_ mode: AVCaptureDevice.FocusMode) -> Bool {
        device.isFocusModeSupported(mode)
    }
    func supportsExposureMode(_ mode: AVCaptureDevice.ExposureMode) -> Bool {
        device.isExposureModeSupported(mode)
    }
    func supportsWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode) -> Bool {
        device.isWhiteBalanceModeSupported(mode)
    }
    func setFocusPoint(_ point: CGPoint) { device.focusPointOfInterest = point }
    func setFaceDrivenAutoFocus(automaticallyAdjusts: Bool, enabled: Bool) {
        device.automaticallyAdjustsFaceDrivenAutoFocusEnabled = automaticallyAdjusts
        device.isFaceDrivenAutoFocusEnabled = enabled
    }
    func setAutoFocusRangeRestriction(_ restriction: AVCaptureDevice.AutoFocusRangeRestriction) {
        device.autoFocusRangeRestriction = restriction
    }
    func setSmoothAutoFocusEnabled(_ enabled: Bool) { device.isSmoothAutoFocusEnabled = enabled }
    func setFocusMode(_ mode: AVCaptureDevice.FocusMode) { device.focusMode = mode }
    func setExposurePoint(_ point: CGPoint) { device.exposurePointOfInterest = point }
    func setFaceDrivenAutoExposure(automaticallyAdjusts: Bool, enabled: Bool) {
        device.automaticallyAdjustsFaceDrivenAutoExposureEnabled = automaticallyAdjusts
        device.isFaceDrivenAutoExposureEnabled = enabled
    }
    func setExposureTargetBias(_ bias: Float) { device.setExposureTargetBias(bias) }
    func setExposureMode(_ mode: AVCaptureDevice.ExposureMode) { device.exposureMode = mode }
    func setWhiteBalanceMode(_ mode: AVCaptureDevice.WhiteBalanceMode) {
        device.whiteBalanceMode = mode
    }
    func setSubjectAreaChangeMonitoringEnabled(_ enabled: Bool) {
        device.isSubjectAreaChangeMonitoringEnabled = enabled
    }
    func setZoom(_ zoom: CGFloat) { device.videoZoomFactor = zoom }
}

@MainActor
private final class CameraCaptureAVVideoConnectionEffects: CameraCaptureVideoConnectionEffecting {
    private let connection: AVCaptureConnection

    init(connection: AVCaptureConnection) {
        self.connection = connection
    }

    func setPreferredVideoStabilizationMode(_ mode: AVCaptureVideoStabilizationMode) {
        connection.preferredVideoStabilizationMode = mode
    }
    func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool {
        connection.isVideoRotationAngleSupported(angle)
    }
    func setVideoRotationAngle(_ angle: CGFloat) { connection.videoRotationAngle = angle }
}

@MainActor
private final class CameraCaptureAVSessionEffects: CameraCaptureSessionEffecting {
    private var session: AVCaptureSession?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var audioOutput: AVCaptureAudioDataOutput?

    func beginConfiguration(
        _ session: AVCaptureSession,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) {
        self.session = session
        self.videoOutput = videoOutput
        self.audioOutput = audioOutput
        session.beginConfiguration()
    }

    func commitConfiguration() {
        session?.commitConfiguration()
        session = nil
        videoOutput = nil
        audioOutput = nil
    }
    func removeAllInputs() { session?.inputs.forEach { session?.removeInput($0) } }
    func removeAllOutputs() { session?.outputs.forEach { session?.removeOutput($0) } }
    func setSessionPreset(_ preset: AVCaptureSession.Preset) { session?.sessionPreset = preset }
    func setAutomaticallyConfiguresCaptureDeviceForWideColor(_ enabled: Bool) {
        session?.automaticallyConfiguresCaptureDeviceForWideColor = enabled
    }
    func rearWideVideoDevice() -> (any CameraCaptureVideoDeviceEffecting)? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            .map(CameraCaptureAVVideoDeviceEffects.init)
    }
    func defaultAudioDevice() -> CameraCaptureDeviceReference? {
        AVCaptureDevice.default(for: .audio).map(CameraCaptureDeviceReference.init)
    }
    func makeInput(for device: CameraCaptureDeviceReference) throws -> CameraCaptureInputReference {
        guard let systemDevice = device.systemDevice else {
            throw CameraCaptureGraphError.cannotAddInput
        }
        return CameraCaptureInputReference(
            device: device,
            input: try AVCaptureDeviceInput(device: systemDevice)
        )
    }
    func canAddInput(_ input: CameraCaptureInputReference) -> Bool {
        guard let systemInput = input.systemInput else { return false }
        return session?.canAddInput(systemInput) == true
    }
    func addInput(_ input: CameraCaptureInputReference) {
        if let systemInput = input.systemInput { session?.addInput(systemInput) }
    }
    func removeInput(_ input: CameraCaptureInputReference) {
        if let systemInput = input.systemInput { session?.removeInput(systemInput) }
    }
    func setVideoSettings(_ settings: [String: Any], on output: AVCaptureVideoDataOutput) {
        output.videoSettings = settings
    }
    func canAddOutput(_ kind: CameraCaptureOutputKind) -> Bool {
        guard let output = output(for: kind) else { return false }
        return session?.canAddOutput(output) == true
    }
    func addOutput(_ kind: CameraCaptureOutputKind) {
        if let output = output(for: kind) { session?.addOutput(output) }
    }
    func removeOutput(_ kind: CameraCaptureOutputKind) {
        if let output = output(for: kind) { session?.removeOutput(output) }
    }
    func videoConnection(
        for output: AVCaptureVideoDataOutput
    ) -> (any CameraCaptureVideoConnectionEffecting)? {
        output.connection(with: .video).map(CameraCaptureAVVideoConnectionEffects.init)
    }

    private func output(for kind: CameraCaptureOutputKind) -> AVCaptureOutput? {
        switch kind {
        case .video: videoOutput
        case .audio: audioOutput
        }
    }
}

@MainActor
final class CameraCaptureSystemHardware: CameraCaptureHardwareConfiguring {
    private struct MicrophoneRoute {
        let candidate: CameraMicrophoneCandidate
        let inputID: String
        let dataSourceID: String?
    }

    private let audioEffects: any CameraCaptureAudioSessionEffecting
    private let captureEffects: any CameraCaptureSessionEffecting

    init(
        audioEffects: any CameraCaptureAudioSessionEffecting,
        captureEffects: any CameraCaptureSessionEffecting
    ) {
        self.audioEffects = audioEffects
        self.captureEffects = captureEffects
    }

    convenience init(audioSession: AVAudioSession) {
        self.init(
            audioEffects: CameraCaptureAVAudioSessionEffects(session: audioSession),
            captureEffects: CameraCaptureAVSessionEffects()
        )
    }

    func activateAudioSession(configuration: CameraCaptureAudioConfiguration) throws {
        do {
            try audioEffects.setCategory(.record, mode: .measurement, options: [])
            try audioEffects.setPreferredSampleRate(configuration.sampleRate)
            try audioEffects.setActive(true, options: [])
        } catch {
            try? audioEffects.setActive(
                false,
                options: configuration.notifiesOthersOnDeactivation
                    ? .notifyOthersOnDeactivation
                    : []
            )
            throw error
        }
    }

    func availableMicrophones() -> [CameraMicrophoneCandidate] {
        microphoneRoutes().map(\.candidate)
    }

    func selectMicrophone(
        _ microphone: CameraMicrophoneCandidate,
        channelCount: Int
    ) throws {
        guard let route = microphoneRoutes().first(where: {
            $0.candidate.id == microphone.id
        }) else {
            throw CameraCaptureGraphError.builtInMicrophoneUnavailable
        }
        try audioEffects.setPreferredDataSource(
            inputID: route.inputID,
            dataSourceID: route.dataSourceID
        )
        try audioEffects.setPreferredInput(route.inputID)
        try audioEffects.setPreferredInputNumberOfChannels(channelCount)
    }

    func configureCaptureSession(
        _ captureSession: AVCaptureSession,
        configuration: CameraCaptureGraphConfiguration,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) throws -> AVCaptureDevice? {
        captureEffects.beginConfiguration(
            captureSession,
            videoOutput: videoOutput,
            audioOutput: audioOutput
        )
        var addedInputs: [CameraCaptureInputReference] = []
        var addedOutputs: [CameraCaptureOutputKind] = []
        defer { captureEffects.commitConfiguration() }

        do {
            captureEffects.removeAllInputs()
            captureEffects.removeAllOutputs()
            captureEffects.setSessionPreset(.inputPriority)
            captureEffects.setAutomaticallyConfiguresCaptureDeviceForWideColor(false)

            guard let videoDevice = captureEffects.rearWideVideoDevice() else {
                throw CameraCaptureGraphError.rearWideCameraUnavailable
            }
            let format = try exactFormat(
                on: videoDevice,
                recording: configuration.recording
            )
            try configure(videoDevice, format: format, configuration: configuration)

            let videoInput = try captureEffects.makeInput(for: videoDevice.reference)
            guard captureEffects.canAddInput(videoInput) else {
                throw CameraCaptureGraphError.cannotAddInput
            }
            captureEffects.addInput(videoInput)
            addedInputs.append(videoInput)

            guard let audioDevice = captureEffects.defaultAudioDevice() else {
                throw CameraCaptureGraphError.builtInMicrophoneUnavailable
            }
            let audioInput = try captureEffects.makeInput(for: audioDevice)
            guard captureEffects.canAddInput(audioInput) else {
                throw CameraCaptureGraphError.cannotAddInput
            }
            captureEffects.addInput(audioInput)
            addedInputs.append(audioInput)

            captureEffects.setVideoSettings(
                configuration.recording.videoPixelBufferAttributes,
                on: videoOutput
            )
            guard captureEffects.canAddOutput(.video) else {
                throw CameraCaptureGraphError.cannotAddOutput
            }
            captureEffects.addOutput(.video)
            addedOutputs.append(.video)
            guard captureEffects.canAddOutput(.audio) else {
                throw CameraCaptureGraphError.cannotAddOutput
            }
            captureEffects.addOutput(.audio)
            addedOutputs.append(.audio)

            guard let videoConnection = captureEffects.videoConnection(for: videoOutput) else {
                throw CameraCaptureGraphError.cannotAddOutput
            }
            videoConnection.setPreferredVideoStabilizationMode(.off)
            let rotationAngle: CGFloat = configuration.orientation == .landscapeRight ? 0 : 180
            guard videoConnection.isVideoRotationAngleSupported(rotationAngle) else {
                throw CameraCaptureGraphError.unsupportedLandscapeRotation
            }
            videoConnection.setVideoRotationAngle(rotationAngle)
            return videoDevice.reference.systemDevice
        } catch {
            addedOutputs.reversed().forEach(captureEffects.removeOutput)
            addedInputs.reversed().forEach(captureEffects.removeInput)
            throw error
        }
    }

    func deactivateAudioSession(notifyOthers: Bool) throws {
        try audioEffects.setActive(
            false,
            options: notifyOthers ? .notifyOthersOnDeactivation : []
        )
    }

    private func microphoneRoutes() -> [MicrophoneRoute] {
        let inputs = audioEffects.availableInputs()
        var routes: [MicrophoneRoute] = inputs
            .filter { $0.portType != .builtInMic }
            .map { input in
                MicrophoneRoute(
                    candidate: CameraMicrophoneCandidate(
                        id: input.id,
                        isBuiltIn: false,
                        isDefaultBuiltIn: false,
                        orientation: .unspecified
                    ),
                    inputID: input.id,
                    dataSourceID: nil
                )
            }
        guard let builtIn = inputs.first(where: { $0.portType == .builtInMic }) else {
            return routes
        }
        for dataSource in builtIn.dataSources where dataSource.orientation == .back {
            routes.append(
                MicrophoneRoute(
                    candidate: CameraMicrophoneCandidate(
                        id: "\(builtIn.id):\(dataSource.id)",
                        isBuiltIn: true,
                        isDefaultBuiltIn: false,
                        orientation: .back
                    ),
                    inputID: builtIn.id,
                    dataSourceID: dataSource.id
                )
            )
        }
        routes.append(
            MicrophoneRoute(
                candidate: CameraMicrophoneCandidate(
                    id: "\(builtIn.id):default",
                    isBuiltIn: true,
                    isDefaultBuiltIn: true,
                    orientation: .unspecified
                ),
                inputID: builtIn.id,
                dataSourceID: nil
            )
        )
        return routes
    }

    private func exactFormat(
        on device: any CameraCaptureVideoDeviceEffecting,
        recording: RecordingConfiguration
    ) throws -> CameraCaptureFormatDescriptor {
        let criteria = recording.captureFormat
        let frameRate = Double(criteria.frameRate)
        guard let format = device.formats.first(where: { format in
            let supportsFrameRate = format.frameRateRanges.contains { range in
                range.lowerBound <= frameRate && range.upperBound >= frameRate
            }
            return format.width == criteria.width
                && format.height == criteria.height
                && format.mediaSubtype == criteria.mediaSubtype
                && supportsFrameRate
                && format.colorSpaces.contains(criteria.activeColorSpace)
        }) else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        return format
    }

    private func configure(
        _ device: any CameraCaptureVideoDeviceEffecting,
        format: CameraCaptureFormatDescriptor,
        configuration: CameraCaptureGraphConfiguration
    ) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        let recording = configuration.recording
        device.setActiveFormat(format)
        device.setAutoVideoFrameRateEnabled(false)
        device.setFrameDurations(
            minimum: recording.frameDuration,
            maximum: recording.frameDuration
        )
        device.setVideoHDR(automaticallyAdjusts: false, enabled: false)
        device.setActiveColorSpace(recording.activeColorSpace)
        if device.isGeometricDistortionCorrectionSupported {
            device.setGeometricDistortionCorrectionEnabled(true)
        }
        if device.isLowLightBoostSupported {
            device.setLowLightBoostAutomaticallyEnabled(false)
        }
        if device.isFocusPointOfInterestSupported {
            device.setFocusPoint(CGPoint(x: 0.5, y: 0.5))
        }
        device.setFaceDrivenAutoFocus(automaticallyAdjusts: false, enabled: false)
        if device.isAutoFocusRangeRestrictionSupported {
            device.setAutoFocusRangeRestriction(.far)
        }
        if device.isSmoothAutoFocusSupported {
            device.setSmoothAutoFocusEnabled(true)
        }
        if device.supportsFocusMode(.continuousAutoFocus) {
            device.setFocusMode(.continuousAutoFocus)
        }
        if device.isExposurePointOfInterestSupported {
            device.setExposurePoint(CGPoint(x: 0.5, y: 0.5))
        }
        device.setFaceDrivenAutoExposure(automaticallyAdjusts: false, enabled: false)
        device.setExposureTargetBias(0)
        if device.supportsExposureMode(.continuousAutoExposure) {
            device.setExposureMode(.continuousAutoExposure)
        }
        if device.supportsWhiteBalanceMode(.continuousAutoWhiteBalance) {
            device.setWhiteBalanceMode(.continuousAutoWhiteBalance)
        }
        device.setSubjectAreaChangeMonitoringEnabled(true)

        let zoom = min(max(configuration.zoom, 1), 3)
        guard zoom <= device.maxAvailableVideoZoomFactor else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        device.setZoom(zoom)
    }
}

enum CameraCaptureGraphError: Error {
    case rearWideCameraUnavailable
    case exactVideoFormatUnavailable
    case builtInMicrophoneUnavailable
    case cannotAddInput
    case cannotAddOutput
    case unsupportedLandscapeRotation
    case notPrepared
    case recordingAlreadyStarted
    case encoderWarmupFailed
}

@MainActor
final class CameraCaptureGraph: NSObject, CameraCaptureGraphing {
    typealias OutputURLForDraft = @MainActor (RecordingDraft) -> URL

    let captureSession: AVCaptureSession
    var eventHandler: ((CameraCaptureGraphEvent) -> Void)?

    private let outputURLForDraft: OutputURLForDraft
    private let audioSession: AVAudioSession
    private let notificationCenter: NotificationCenter
    private let sessionRunner: CameraCaptureSessionRunner
    private let samplePipeline: CameraCaptureSamplePipeline
    private let encoderWarmup: CameraCaptureEncoderWarmup
    private let hardware: any CameraCaptureHardwareConfiguring
    private let videoSampleDelegate: CameraCaptureOutputDelegate
    private let audioSampleDelegate: CameraCaptureOutputDelegate
    let videoOutput = AVCaptureVideoDataOutput()
    let audioOutput = AVCaptureAudioDataOutput()

    private var configuration: CameraCaptureGraphConfiguration?
    private var videoDevice: AVCaptureDevice?
    private var notificationObservers: [NSObjectProtocol] = []
    private var pressureObservation: NSKeyValueObservation?

    var recordingBoundaryState: RecordingCaptureBoundaryState {
        samplePipeline.recordingBoundaryState
    }

    init(
        outputURLForDraft: @escaping OutputURLForDraft,
        audioSession: AVAudioSession = .sharedInstance(),
        notificationCenter: NotificationCenter = .default,
        samplePipeline: CameraCaptureSamplePipeline = CameraCaptureSamplePipeline(),
        encoderWarmup: CameraCaptureEncoderWarmup = CameraCaptureEncoderWarmup(),
        hardware: (any CameraCaptureHardwareConfiguring)? = nil
    ) {
        let captureSession = AVCaptureSession()
        self.captureSession = captureSession
        sessionRunner = CameraCaptureSessionRunner(session: captureSession)
        self.outputURLForDraft = outputURLForDraft
        self.audioSession = audioSession
        self.notificationCenter = notificationCenter
        self.samplePipeline = samplePipeline
        self.encoderWarmup = encoderWarmup
        self.hardware = hardware ?? CameraCaptureSystemHardware(audioSession: audioSession)
        videoSampleDelegate = CameraCaptureOutputDelegate(
            track: .video,
            pipeline: samplePipeline
        )
        audioSampleDelegate = CameraCaptureOutputDelegate(
            track: .audio,
            pipeline: samplePipeline
        )
        super.init()
        samplePipeline.setEventHandler { [weak self] event in
            self?.eventHandler?(event)
        }
        configureSampleDelegates()
    }

    convenience init(recordingsDirectory: URL) {
        self.init { draft in
            recordingsDirectory.appendingPathComponent(draft.outputFileName)
        }
    }

    func activate(configuration: CameraCaptureGraphConfiguration) async throws {
        try Task.checkCancellation()
        try samplePipeline.ensureCanResetForActivation()
        self.configuration = configuration
        try hardware.activateAudioSession(configuration: configuration.audio)
        guard let microphone = CameraMicrophoneSelection.select(
            from: hardware.availableMicrophones()
        ) else {
            throw CameraCaptureGraphError.builtInMicrophoneUnavailable
        }
        try hardware.selectMicrophone(
            microphone,
            channelCount: configuration.audio.channelCount
        )
        configureSampleDelegates()
        videoDevice = try hardware.configureCaptureSession(
            captureSession,
            configuration: configuration,
            videoOutput: videoOutput,
            audioOutput: audioOutput
        )
        try samplePipeline.resetForActivation(masterClock: captureSession.synchronizationClock)
        installRuntimeObservers()
        try Task.checkCancellation()
        await sessionRunner.start()
        try prepareEncoder(configuration: configuration.recording)
        try Task.checkCancellation()
    }

    func prepareEncoder(configuration: RecordingConfiguration) throws {
        guard encoderWarmup.prepare(configuration: configuration) else {
            throw CameraCaptureGraphError.encoderWarmupFailed
        }
        eventHandler?(.encoderReady)
    }

    func startRecording(draft: RecordingDraft) throws {
        guard let configuration else {
            throw CameraCaptureGraphError.notPrepared
        }
        try samplePipeline.startRecording(
            outputURL: outputURLForDraft(draft),
            configuration: configuration.recording,
            createdAt: draft.startedAt
        )
    }

    func acceptTerminalEvent(_ candidate: RecordingTerminalEvent) -> RecordingTerminalEvent {
        samplePipeline.acceptTerminalEvent(candidate)
    }

    func resolveTerminalEvent(
        _ candidate: RecordingTerminalEvent
    ) -> RecordingCaptureBoundaryState {
        samplePipeline.resolveTerminalEvent(candidate)
    }

    func clearTerminalEvent(_ expected: RecordingTerminalEvent) {
        samplePipeline.clearTerminalEvent(expected)
    }

    func requestUserStop(boundary: CMTime) -> RecordingCaptureUserStopResult {
        samplePipeline.requestUserStop(boundary: boundary)
    }

    func invalidateReadinessGeneration() {
        samplePipeline.invalidateReadinessGeneration()
    }

    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle? {
        samplePipeline.requestStop(boundary: boundary)
    }

    func discard() {
        let boundary = CMClockGetTime(CMClockGetHostTimeClock())
        samplePipeline.discard(boundary: boundary)
    }

    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws {
        try samplePipeline.ensureCanResetForActivation()
        await tearDownCaptureSession(deactivateAudio: true)
        try await activate(configuration: configuration)
    }

    func setZoom(_ zoom: CGFloat) throws {
        guard let videoDevice else {
            throw CameraCaptureGraphError.notPrepared
        }
        let clampedZoom = min(max(zoom, 1), 3)
        guard clampedZoom <= videoDevice.maxAvailableVideoZoomFactor else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        try videoDevice.lockForConfiguration()
        videoDevice.videoZoomFactor = clampedZoom
        videoDevice.unlockForConfiguration()
    }

    func cleanup() async {
        discard()
        await tearDownCaptureSession(deactivateAudio: true)
        configuration = nil
    }

    private func installRuntimeObservers() {
        removeRuntimeObservers()
        notificationObservers.append(
            notificationCenter.addObserver(
                forName: AVCaptureSession.runtimeErrorNotification,
                object: captureSession,
                queue: .main
            ) { [weak self] notification in
                let isMediaServicesReset =
                    (notification.userInfo?[AVCaptureSessionErrorKey] as? AVError)?.code
                        == .mediaServicesWereReset
                MainActor.assumeIsolated {
                    self?.handleRuntimeError(isMediaServicesReset: isMediaServicesReset)
                }
            }
        )
        notificationObservers.append(
            notificationCenter.addObserver(
                forName: AVCaptureSession.wasInterruptedNotification,
                object: captureSession,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.eventHandler?(.interruptionBegan)
                }
            }
        )
        notificationObservers.append(
            notificationCenter.addObserver(
                forName: AVCaptureSession.interruptionEndedNotification,
                object: captureSession,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.eventHandler?(.interruptionEnded)
                }
            }
        )
        notificationObservers.append(
            notificationCenter.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: audioSession,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleAudioRouteChange()
                }
            }
        )
        notificationObservers.append(
            notificationCenter.addObserver(
                forName: ProcessInfo.thermalStateDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleThermalStateChange()
                }
            }
        )

        pressureObservation = videoDevice?.observe(
            \.systemPressureState,
            options: [.new]
        ) { [weak self] device, _ in
            let pressureLevel: CameraSystemPressureLevel?
            switch device.systemPressureState.level {
            case .serious:
                pressureLevel = .serious
            case .critical:
                pressureLevel = .critical
            case .shutdown:
                pressureLevel = .shutdown
            default:
                pressureLevel = nil
            }
            guard let pressureLevel else { return }
            Task { @MainActor [weak self] in
                self?.eventHandler?(.systemPressure(pressureLevel))
            }
        }
    }

    private func removeRuntimeObservers() {
        notificationObservers.forEach(notificationCenter.removeObserver)
        notificationObservers.removeAll()
        pressureObservation?.invalidate()
        pressureObservation = nil
    }

    private func handleRuntimeError(isMediaServicesReset: Bool) {
        if isMediaServicesReset {
            eventHandler?(.mediaServicesReset)
        } else {
            eventHandler?(.captureFailed)
        }
    }

    private func handleAudioRouteChange() {
        guard let configuration else { return }
        guard let microphone = CameraMicrophoneSelection.select(
            from: hardware.availableMicrophones()
        ) else {
            reportMicrophoneRouteLossIfRequired()
            return
        }
        do {
            try hardware.selectMicrophone(
                microphone,
                channelCount: configuration.audio.channelCount
            )
        } catch {
            reportMicrophoneRouteLossIfRequired()
        }
    }

    private func reportMicrophoneRouteLossIfRequired() {
        guard CameraAudioRoutePolicy.hasLostBuiltInMicrophone(
            currentInputPortTypes: audioSession.currentRoute.inputs.map(\.portType)
        ) else { return }
        eventHandler?(.microphoneRouteLost)
    }

    private func handleThermalStateChange() {
        switch ProcessInfo.processInfo.thermalState {
        case .serious:
            eventHandler?(.thermal(.serious))
        case .critical:
            eventHandler?(.thermal(.critical))
        default:
            break
        }
    }

    private func tearDownCaptureSession(deactivateAudio: Bool) async {
        removeRuntimeObservers()
        videoOutput.setSampleBufferDelegate(nil, queue: nil)
        audioOutput.setSampleBufferDelegate(nil, queue: nil)
        await sessionRunner.stop()
        captureSession.beginConfiguration()
        captureSession.inputs.forEach(captureSession.removeInput)
        captureSession.outputs.forEach(captureSession.removeOutput)
        captureSession.commitConfiguration()
        videoDevice = nil
        if deactivateAudio {
            try? hardware.deactivateAudioSession(
                notifyOthers: configuration?.audio.notifiesOthersOnDeactivation ?? true
            )
        }
    }

    private func configureSampleDelegates() {
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(
            videoSampleDelegate,
            queue: samplePipeline.queue
        )
        audioOutput.setSampleBufferDelegate(
            audioSampleDelegate,
            queue: samplePipeline.queue
        )
    }
}

private struct CameraCaptureSampleBuffer: @unchecked Sendable {
    let value: CMSampleBuffer
}

private final class CameraCaptureSessionRunner: @unchecked Sendable {
    private let session: AVCaptureSession
    private let queue = DispatchQueue(label: "com.mavio.camera-capture-session")

    init(session: AVCaptureSession) {
        self.session = session
    }

    func start() async {
        await withCheckedContinuation { continuation in
            queue.async { [session] in
                if !session.isRunning {
                    session.startRunning()
                }
                continuation.resume()
            }
        }
    }

    func stop() async {
        await withCheckedContinuation { continuation in
            queue.async { [session] in
                if session.isRunning {
                    session.stopRunning()
                }
                continuation.resume()
            }
        }
    }
}
