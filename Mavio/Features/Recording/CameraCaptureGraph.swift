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
    case mediaServicesReset
    case interruptionBegan
    case interruptionEnded
    case systemPressure(CameraSystemPressureLevel)
    case thermal(CameraThermalLevel)
    case microphoneRouteLost
    case captureFailed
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

    var publishedBoundary: CMTime? {
        lock.withLock { boundary }
    }

    func beginRecording() {
        lock.withLock {
            isRecording = true
            boundary = nil
        }
    }

    func publish(_ boundary: CMTime) -> Bool {
        lock.withLock {
            guard isRecording, self.boundary == nil else { return false }
            self.boundary = boundary
            return true
        }
    }

    func finishRecording() {
        lock.withLock { isRecording = false }
    }

    func reset() {
        lock.withLock {
            isRecording = false
            boundary = nil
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
    private let stopBoundaryGate = CameraCaptureStopBoundaryGate()
    private var eventHandler: (@MainActor @Sendable (CameraCaptureGraphEvent) -> Void)?
    private var masterClock: CMClock?
    private var writer: RecordingWriter<CMSampleBuffer>?
    private var outputURL: URL?
    private var timeline: RecordingTimeline?
    private var finalizationHandle: RecordingFinalizationHandle?
    private var requiresActivationReset = false
    private var discardFinalizationPending = false
    private var hasPreviewFrame = false
    private var hasMicrophoneWarmup = false
    private var hasBegunWriterSession = false
    private var hasStartedVideoTrack = false
    private var hasStartedAudioTrack = false
    private var hasEmittedCaptureFailure = false

    init(
        hostTimeConverter: CameraCaptureHostTimeConverter = .live,
        writerFactory: @escaping WriterFactory = { outputURL, configuration in
            try RecordingWriter.makeAVFoundationWriter(
                outputURL: outputURL,
                configuration: configuration
            )
        },
        beforeAppendAdmissionCheck: @escaping @Sendable () -> Void = {}
    ) {
        self.hostTimeConverter = hostTimeConverter
        self.writerFactory = writerFactory
        self.beforeAppendAdmissionCheck = beforeAppendAdmissionCheck
        queue.setSpecific(key: queueKey, value: ())
    }

    var publishedStopBoundary: CMTime? {
        stopBoundaryGate.publishedBoundary
    }

    func setEventHandler(
        _ eventHandler: @escaping @MainActor @Sendable (CameraCaptureGraphEvent) -> Void
    ) {
        withQueue { self.eventHandler = eventHandler }
    }

    func ensureCanResetForActivation() throws {
        try withQueue {
            guard !discardFinalizationPending else {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            if let finalizationHandle, !finalizationHandle.isCompleted {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
        }
    }

    func resetForActivation(masterClock: CMClock?) throws {
        try withQueue {
            guard !discardFinalizationPending else {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            if let finalizationHandle, !finalizationHandle.isCompleted {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            self.masterClock = masterClock
            writer = nil
            outputURL = nil
            timeline = nil
            finalizationHandle = nil
            requiresActivationReset = false
            discardFinalizationPending = false
            hasPreviewFrame = false
            hasMicrophoneWarmup = false
            hasBegunWriterSession = false
            hasStartedVideoTrack = false
            hasStartedAudioTrack = false
            hasEmittedCaptureFailure = false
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
                  !discardFinalizationPending else {
                throw CameraCaptureGraphError.recordingAlreadyStarted
            }
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            do {
                writer = try writerFactory(outputURL, configuration)
            } catch {
                try? FileManager.default.removeItem(at: outputURL)
                throw error
            }
            self.outputURL = outputURL
            timeline = RecordingTimeline(createdAt: createdAt)
            hasBegunWriterSession = false
            hasStartedVideoTrack = false
            hasStartedAudioTrack = false
            hasEmittedCaptureFailure = false
            stopBoundaryGate.beginRecording()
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
            guard let writer else {
                stopBoundaryGate.reset()
                return nil
            }
            let handle = writer.requestStop(boundary: boundary)
            writer.completeAcceptedVideoFlush()
            self.writer = nil
            timeline = nil
            finalizationHandle = handle
            requiresActivationReset = true
            discardFinalizationPending = false
            stopBoundaryGate.finishRecording()
            return handle
        }
    }

    func discard(boundary: CMTime) {
        guard stopBoundaryGate.publish(boundary) else { return }
        let discarded: (RecordingFinalizationHandle, URL)? = withQueue {
            guard let writer, let outputURL else {
                stopBoundaryGate.reset()
                return nil
            }
            let handle = writer.requestStop(boundary: boundary)
            writer.completeAcceptedVideoFlush()
            self.writer = nil
            timeline = nil
            finalizationHandle = handle
            requiresActivationReset = true
            discardFinalizationPending = true
            stopBoundaryGate.finishRecording()
            return (handle, outputURL)
        }
        guard let discarded else { return }
        Task { [weak self] in
            _ = try? await discarded.0.value()
            try? FileManager.default.removeItem(at: discarded.1)
            self?.queue.async { [weak self] in
                if self?.outputURL == discarded.1 {
                    self?.outputURL = nil
                }
                self?.finalizationHandle = nil
                self?.requiresActivationReset = false
                self?.discardFinalizationPending = false
            }
        }
    }

    private func processOnQueue(
        _ sampleBuffer: CMSampleBuffer,
        track: RecordingMediaTrack
    ) -> CameraCaptureProcessedSample? {
        dispatchPrecondition(condition: .onQueue(queue))
        emitReadinessIfNeeded(for: track)
        guard let writer, var timeline else { return nil }

        let sourceTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard sourceTime.isValid else { return nil }
        let capturedHostTime = hostTimeConverter.convert(sourceTime, from: masterClock)
        guard capturedHostTime.isValid else {
            emitCaptureFailureIfNeeded()
            return nil
        }

        do {
            _ = try timeline.observeFirstSample(
                track: track,
                sourceTime: sourceTime,
                hostTime: capturedHostTime
            )
        } catch {
            self.timeline = timeline
            emitCaptureFailureIfNeeded()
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
        let result: RecordingWriterAppendResult
        switch track {
        case .video:
            result = writer.appendVideo(sample)
            if result == .appended, !hasStartedVideoTrack {
                hasStartedVideoTrack = true
                emit(.videoTrackStarted)
            }
        case .audio:
            result = writer.appendAudio(sample)
            if result == .appended, !hasStartedAudioTrack {
                hasStartedAudioTrack = true
                emit(.audioTrackStarted)
            }
        }
        if case .terminal = result {
            emitCaptureFailureIfNeeded()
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

    private func emitCaptureFailureIfNeeded() {
        guard !hasEmittedCaptureFailure else { return }
        hasEmittedCaptureFailure = true
        emit(.captureFailed)
    }

    private func emit(_ event: CameraCaptureGraphEvent) {
        guard let eventHandler else { return }
        Task { @MainActor in eventHandler(event) }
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

    func activate(configuration: CameraCaptureGraphConfiguration) async throws
    func startRecording(draft: RecordingDraft) throws
    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle?
    func discard()
    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws
    func setZoom(_ zoom: CGFloat) throws
    func cleanup() async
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

@MainActor
private final class CameraCaptureSystemHardware: CameraCaptureHardwareConfiguring {
    private struct MicrophoneRoute {
        let candidate: CameraMicrophoneCandidate
        let port: AVAudioSessionPortDescription
        let dataSource: AVAudioSessionDataSourceDescription?
    }

    private let audioSession: AVAudioSession

    init(audioSession: AVAudioSession) {
        self.audioSession = audioSession
    }

    func activateAudioSession(configuration: CameraCaptureAudioConfiguration) throws {
        try audioSession.setCategory(.record, mode: .measurement, options: [])
        try audioSession.setPreferredSampleRate(configuration.sampleRate)
        try audioSession.setActive(true)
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
        try route.port.setPreferredDataSource(route.dataSource)
        try audioSession.setPreferredInput(route.port)
        try audioSession.setPreferredInputNumberOfChannels(channelCount)
    }

    func configureCaptureSession(
        _ captureSession: AVCaptureSession,
        configuration: CameraCaptureGraphConfiguration,
        videoOutput: AVCaptureVideoDataOutput,
        audioOutput: AVCaptureAudioDataOutput
    ) throws -> AVCaptureDevice? {
        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        captureSession.inputs.forEach(captureSession.removeInput)
        captureSession.outputs.forEach(captureSession.removeOutput)
        captureSession.sessionPreset = .inputPriority
        captureSession.automaticallyConfiguresCaptureDeviceForWideColor = false

        guard let videoDevice = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            throw CameraCaptureGraphError.rearWideCameraUnavailable
        }
        let format = try exactFormat(
            on: videoDevice,
            recording: configuration.recording
        )
        try configure(videoDevice, format: format, configuration: configuration)

        let videoInput = try AVCaptureDeviceInput(device: videoDevice)
        guard captureSession.canAddInput(videoInput) else {
            throw CameraCaptureGraphError.cannotAddInput
        }
        captureSession.addInput(videoInput)

        guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
            throw CameraCaptureGraphError.builtInMicrophoneUnavailable
        }
        let audioInput = try AVCaptureDeviceInput(device: audioDevice)
        guard captureSession.canAddInput(audioInput) else {
            throw CameraCaptureGraphError.cannotAddInput
        }
        captureSession.addInput(audioInput)

        guard captureSession.canAddOutput(videoOutput) else {
            throw CameraCaptureGraphError.cannotAddOutput
        }
        captureSession.addOutput(videoOutput)
        guard captureSession.canAddOutput(audioOutput) else {
            throw CameraCaptureGraphError.cannotAddOutput
        }
        captureSession.addOutput(audioOutput)

        guard let videoConnection = videoOutput.connection(with: .video) else {
            throw CameraCaptureGraphError.cannotAddOutput
        }
        videoConnection.preferredVideoStabilizationMode = .off
        let rotationAngle: CGFloat = configuration.orientation == .landscapeRight ? 0 : 180
        guard videoConnection.isVideoRotationAngleSupported(rotationAngle) else {
            throw CameraCaptureGraphError.unsupportedLandscapeRotation
        }
        videoConnection.videoRotationAngle = rotationAngle
        return videoDevice
    }

    func deactivateAudioSession(notifyOthers: Bool) throws {
        try audioSession.setActive(
            false,
            options: notifyOthers ? .notifyOthersOnDeactivation : []
        )
    }

    private func microphoneRoutes() -> [MicrophoneRoute] {
        let inputs = audioSession.availableInputs ?? []
        var routes: [MicrophoneRoute] = inputs
            .filter { $0.portType != .builtInMic }
            .map { port in
                MicrophoneRoute(
                    candidate: CameraMicrophoneCandidate(
                        id: port.uid,
                        isBuiltIn: false,
                        isDefaultBuiltIn: false,
                        orientation: .unspecified
                    ),
                    port: port,
                    dataSource: nil
                )
            }
        guard let builtIn = inputs.first(where: { $0.portType == .builtInMic }) else {
            return routes
        }
        for dataSource in builtIn.dataSources ?? [] where
            dataSource.location?.rawValue == AVAudioSession.Orientation.back.rawValue {
            routes.append(
                MicrophoneRoute(
                    candidate: CameraMicrophoneCandidate(
                        id: "\(builtIn.uid):\(dataSource.dataSourceID)",
                        isBuiltIn: true,
                        isDefaultBuiltIn: false,
                        orientation: .back
                    ),
                    port: builtIn,
                    dataSource: dataSource
                )
            )
        }
        routes.append(
            MicrophoneRoute(
                candidate: CameraMicrophoneCandidate(
                    id: "\(builtIn.uid):default",
                    isBuiltIn: true,
                    isDefaultBuiltIn: true,
                    orientation: .unspecified
                ),
                port: builtIn,
                dataSource: nil
            )
        )
        return routes
    }

    private func exactFormat(
        on device: AVCaptureDevice,
        recording: RecordingConfiguration
    ) throws -> AVCaptureDevice.Format {
        let criteria = recording.captureFormat
        let frameRate = Double(criteria.frameRate)
        guard let format = device.formats.first(where: { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let mediaSubtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            let supportsFrameRate = format.videoSupportedFrameRateRanges.contains { range in
                range.minFrameRate <= frameRate && range.maxFrameRate >= frameRate
            }
            return dimensions.width == criteria.width
                && dimensions.height == criteria.height
                && mediaSubtype == criteria.mediaSubtype
                && supportsFrameRate
                && format.supportedColorSpaces.contains(criteria.activeColorSpace)
        }) else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        return format
    }

    private func configure(
        _ device: AVCaptureDevice,
        format: AVCaptureDevice.Format,
        configuration: CameraCaptureGraphConfiguration
    ) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        let recording = configuration.recording
        device.activeFormat = format
        if #available(iOS 18.0, *) {
            device.isAutoVideoFrameRateEnabled = false
        }
        device.activeVideoMinFrameDuration = recording.frameDuration
        device.activeVideoMaxFrameDuration = recording.frameDuration
        device.automaticallyAdjustsVideoHDREnabled = false
        device.isVideoHDREnabled = false
        device.activeColorSpace = recording.activeColorSpace
        if device.isGeometricDistortionCorrectionSupported {
            device.isGeometricDistortionCorrectionEnabled = true
        }
        if device.isLowLightBoostSupported {
            device.automaticallyEnablesLowLightBoostWhenAvailable = false
        }
        guard device.isFocusModeSupported(.continuousAutoFocus),
              device.isExposureModeSupported(.continuousAutoExposure),
              device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        if device.isFocusPointOfInterestSupported {
            device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
        }
        device.automaticallyAdjustsFaceDrivenAutoFocusEnabled = false
        device.isFaceDrivenAutoFocusEnabled = false
        if device.isAutoFocusRangeRestrictionSupported {
            device.autoFocusRangeRestriction = .far
        }
        if device.isSmoothAutoFocusSupported {
            device.isSmoothAutoFocusEnabled = true
        }
        device.focusMode = .continuousAutoFocus
        if device.isExposurePointOfInterestSupported {
            device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
        }
        device.automaticallyAdjustsFaceDrivenAutoExposureEnabled = false
        device.isFaceDrivenAutoExposureEnabled = false
        device.setExposureTargetBias(0)
        device.exposureMode = .continuousAutoExposure
        device.whiteBalanceMode = .continuousAutoWhiteBalance
        device.isSubjectAreaChangeMonitoringEnabled = true

        let zoom = min(max(configuration.zoom, 1), 3)
        guard zoom <= device.maxAvailableVideoZoomFactor else {
            throw CameraCaptureGraphError.exactVideoFormatUnavailable
        }
        device.videoZoomFactor = zoom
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
        videoOutput.videoSettings = configuration.recording.videoPixelBufferAttributes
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
        let retainsBuiltInMicrophone = audioSession.currentRoute.inputs.contains {
            $0.portType == .builtInMic
        }
        if !retainsBuiltInMicrophone {
            eventHandler?(.microphoneRouteLost)
        }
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
