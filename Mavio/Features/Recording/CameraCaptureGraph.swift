@preconcurrency import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation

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

@MainActor
final class CameraAcceptedVideoFlush {
    struct Token: Equatable, Sendable {
        fileprivate let id: Int
        fileprivate let capturedHostTime: CMTime
    }

    private var nextID = 0
    private var pending: [Int: CMTime] = [:]
    private var boundary: CMTime?
    private var completion: (() -> Void)?

    func accept(capturedHostTime: CMTime) -> Token? {
        guard boundary == nil else { return nil }
        let token = Token(id: nextID, capturedHostTime: capturedHostTime)
        nextID += 1
        pending[token.id] = capturedHostTime
        return token
    }

    func shouldOffer(_ token: Token) -> Bool {
        guard pending[token.id] != nil else { return false }
        guard let boundary else { return true }
        return CMTimeCompare(token.capturedHostTime, boundary) <= 0
    }

    func finishOffering(_ token: Token) {
        pending[token.id] = nil
        completeIfFlushed()
    }

    func requestStop(boundary: CMTime, onComplete: @escaping () -> Void) {
        guard self.boundary == nil else { return }
        self.boundary = boundary
        completion = onComplete
        completeIfFlushed()
    }

    private func completeIfFlushed() {
        guard let boundary, let completion else { return }
        let hasPendingAcceptedSample = pending.values.contains {
            CMTimeCompare($0, boundary) <= 0
        }
        guard !hasPendingAcceptedSample else { return }
        self.completion = nil
        completion()
    }
}

@MainActor
protocol CameraCaptureGraphing: AnyObject {
    var eventHandler: ((CameraCaptureGraphEvent) -> Void)? { get set }

    func activate(configuration: CameraCaptureGraphConfiguration) async throws
    func startRecording(draft: RecordingDraft) throws
    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle
    func discard()
    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws
    func setZoom(_ zoom: CGFloat) throws
    func cleanup() async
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
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()

    private var configuration: CameraCaptureGraphConfiguration?
    private var videoDevice: AVCaptureDevice?
    private var writer: RecordingWriter<CMSampleBuffer>?
    private var outputURL: URL?
    private var flush = CameraAcceptedVideoFlush()
    private var notificationObservers: [NSObjectProtocol] = []
    private var pressureObservation: NSKeyValueObservation?
    private var hasPreviewFrame = false
    private var hasMicrophoneWarmup = false
    private var hasBegunWriterSession = false
    private var hasStartedVideoTrack = false
    private var hasStartedAudioTrack = false
    private var hasEmittedCaptureFailure = false

    init(
        outputURLForDraft: @escaping OutputURLForDraft,
        audioSession: AVAudioSession = .sharedInstance(),
        notificationCenter: NotificationCenter = .default
    ) {
        let captureSession = AVCaptureSession()
        self.captureSession = captureSession
        sessionRunner = CameraCaptureSessionRunner(session: captureSession)
        self.outputURLForDraft = outputURLForDraft
        self.audioSession = audioSession
        self.notificationCenter = notificationCenter
        super.init()
    }

    convenience init(recordingsDirectory: URL) {
        self.init { draft in
            recordingsDirectory.appendingPathComponent(draft.outputFileName)
        }
    }

    func activate(configuration: CameraCaptureGraphConfiguration) async throws {
        try Task.checkCancellation()
        self.configuration = configuration
        resetReadinessSignals()
        try configureAudioSession()
        try configureCaptureSession(configuration: configuration)
        installRuntimeObservers()
        try Task.checkCancellation()
        await sessionRunner.start()
        _ = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: configuration.recording.videoOutputSettings
        )
        eventHandler?(.encoderReady)
        try Task.checkCancellation()
    }

    func startRecording(draft: RecordingDraft) throws {
        guard writer == nil else {
            throw CameraCaptureGraphError.recordingAlreadyStarted
        }
        guard let configuration else {
            throw CameraCaptureGraphError.notPrepared
        }

        let outputURL = outputURLForDraft(draft)
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        do {
            writer = try RecordingWriter.makeAVFoundationWriter(
                outputURL: outputURL,
                configuration: configuration.recording
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
        self.outputURL = outputURL
        flush = CameraAcceptedVideoFlush()
        hasBegunWriterSession = false
        hasStartedVideoTrack = false
        hasStartedAudioTrack = false
        hasEmittedCaptureFailure = false
    }

    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle {
        guard let writer else {
            preconditionFailure("Camera stop requires an active writer")
        }
        let handle = writer.requestStop(boundary: boundary)
        flush.requestStop(boundary: boundary) {
            writer.completeAcceptedVideoFlush()
        }
        self.writer = nil
        outputURL = nil
        return handle
    }

    func discard() {
        guard let writer else {
            removeDraftOutputIfPresent()
            return
        }
        let boundary = CMClockGetTime(CMClockGetHostTimeClock())
        let handle = writer.requestStop(boundary: boundary)
        flush.requestStop(boundary: boundary) {
            writer.completeAcceptedVideoFlush()
        }
        let discardedOutputURL = outputURL
        self.writer = nil
        outputURL = nil
        Task { @MainActor in
            _ = try? await handle.value()
            if let discardedOutputURL {
                try? FileManager.default.removeItem(at: discardedOutputURL)
            }
        }
    }

    func rebuild(configuration: CameraCaptureGraphConfiguration) async throws {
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
        if writer != nil {
            discard()
        } else {
            removeDraftOutputIfPresent()
        }
        await tearDownCaptureSession(deactivateAudio: true)
        configuration = nil
    }

    private func configureAudioSession() throws {
        try audioSession.setCategory(.record, mode: .measurement, options: [])
        try audioSession.setPreferredSampleRate(48_000)
        try audioSession.setActive(true)

        guard let builtInMicrophone = audioSession.availableInputs?.first(
            where: { $0.portType == .builtInMic }
        ) else {
            throw CameraCaptureGraphError.builtInMicrophoneUnavailable
        }
        let rearDataSource = builtInMicrophone.dataSources?.first {
            $0.location?.rawValue == AVAudioSession.Orientation.back.rawValue
        }
        try builtInMicrophone.setPreferredDataSource(rearDataSource)
        try audioSession.setPreferredInput(builtInMicrophone)
        try audioSession.setPreferredInputNumberOfChannels(1)
    }

    private func configureCaptureSession(
        configuration: CameraCaptureGraphConfiguration
    ) throws {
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
        let exactFormat = try exactFormat(
            on: videoDevice,
            recording: configuration.recording
        )
        try configure(
            videoDevice,
            format: exactFormat,
            configuration: configuration
        )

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

        videoOutput.videoSettings = configuration.recording.videoPixelBufferAttributes
        videoOutput.alwaysDiscardsLateVideoFrames = false
        videoOutput.setSampleBufferDelegate(self, queue: .main)
        guard captureSession.canAddOutput(videoOutput) else {
            throw CameraCaptureGraphError.cannotAddOutput
        }
        captureSession.addOutput(videoOutput)

        audioOutput.setSampleBufferDelegate(self, queue: .main)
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

        self.videoDevice = videoDevice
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

    private func resetReadinessSignals() {
        hasPreviewFrame = false
        hasMicrophoneWarmup = false
        hasEmittedCaptureFailure = false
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
            try? audioSession.setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        }
    }

    private func removeDraftOutputIfPresent() {
        if let outputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        outputURL = nil
    }

    private func beginWriterSessionIfNeeded(
        _ writer: RecordingWriter<CMSampleBuffer>,
        at sourceTime: CMTime
    ) {
        guard !hasBegunWriterSession else { return }
        hasBegunWriterSession = true
        writer.beginSession(atSourceTime: sourceTime)
    }

    private func handleVideoSample(_ sampleBuffer: CMSampleBuffer) {
        if !hasPreviewFrame {
            hasPreviewFrame = true
            eventHandler?(.previewFrame)
        }
        guard let writer else { return }

        let sourceTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard sourceTime.isValid,
              let token = flush.accept(capturedHostTime: sourceTime) else {
            return
        }
        defer { flush.finishOffering(token) }
        guard flush.shouldOffer(token) else { return }

        beginWriterSessionIfNeeded(writer, at: sourceTime)
        let sample = RecordingWriterSample(
            payload: sampleBuffer,
            sourceTime: sourceTime,
            duration: sampleDuration(sampleBuffer, fallback: configuration?.recording.frameDuration),
            capturedHostTime: sourceTime
        )
        var result = writer.appendVideo(sample)
        if result == .rejected, flush.shouldOffer(token) {
            result = writer.flushAcceptedVideo(sample)
        }
        if result == .appended, !hasStartedVideoTrack {
            hasStartedVideoTrack = true
            eventHandler?(.videoTrackStarted)
        }
        handleWriterResult(result)
    }

    private func handleAudioSample(_ sampleBuffer: CMSampleBuffer) {
        if !hasMicrophoneWarmup {
            hasMicrophoneWarmup = true
            eventHandler?(.microphoneWarm)
        }
        guard let writer else { return }

        let sourceTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard sourceTime.isValid else { return }
        beginWriterSessionIfNeeded(writer, at: sourceTime)
        let sample = RecordingWriterSample(
            payload: sampleBuffer,
            sourceTime: sourceTime,
            duration: sampleDuration(sampleBuffer, fallback: nil),
            capturedHostTime: sourceTime
        )
        let result = writer.appendAudio(sample)
        if result == .appended, !hasStartedAudioTrack {
            hasStartedAudioTrack = true
            eventHandler?(.audioTrackStarted)
        }
        handleWriterResult(result)
    }

    private func handleWriterResult(_ result: RecordingWriterAppendResult) {
        guard case .terminal = result, !hasEmittedCaptureFailure else { return }
        hasEmittedCaptureFailure = true
        eventHandler?(.captureFailed)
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
}

extension CameraCaptureGraph: AVCaptureVideoDataOutputSampleBufferDelegate,
                              AVCaptureAudioDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        dispatchPrecondition(condition: .onQueue(.main))
        let sampleBuffer = CameraCaptureSampleBuffer(value: sampleBuffer)
        MainActor.assumeIsolated {
            if output === videoOutput {
                handleVideoSample(sampleBuffer.value)
            } else if output === audioOutput {
                handleAudioSample(sampleBuffer.value)
            }
        }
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
