import AVFoundation
import CoreMedia
import Foundation

struct RecordingWriterSettings {
    let fileType: AVFileType
    let movieFragmentInterval: CMTime
    let metadata: [AVMetadataItem]
    let videoInputExpectsMediaDataInRealTime: Bool
    let audioInputExpectsMediaDataInRealTime: Bool
    let videoTransform: CGAffineTransform
    let videoTimeScale: CMTimeScale
    let audioTimeScale: CMTimeScale
    let videoOutputSettings: [String: Any]
    let audioOutputSettings: [String: Any]

    init(configuration: RecordingConfiguration) {
        fileType = configuration.fileType
        movieFragmentInterval = configuration.movieFragmentInterval
        metadata = []
        videoInputExpectsMediaDataInRealTime =
            configuration.videoInputExpectsMediaDataInRealTime
        audioInputExpectsMediaDataInRealTime =
            configuration.audioInputExpectsMediaDataInRealTime
        videoTransform = configuration.videoTransform
        videoTimeScale = configuration.videoTimeScale
        audioTimeScale = configuration.audioTimeScale
        videoOutputSettings = configuration.videoOutputSettings
        audioOutputSettings = configuration.audioOutputSettings
    }
}

struct RecordingWriterInput<Sample> {
    let isReadyForMoreMediaData: () -> Bool
    let append: (Sample) -> Bool
    let markAsFinished: () -> Void
    let whenReady: (@escaping () -> Void) -> Void

    init(
        isReadyForMoreMediaData: @escaping () -> Bool,
        append: @escaping (Sample) -> Bool,
        markAsFinished: @escaping () -> Void,
        whenReady: @escaping (@escaping () -> Void) -> Void = { $0() }
    ) {
        self.isReadyForMoreMediaData = isReadyForMoreMediaData
        self.append = append
        self.markAsFinished = markAsFinished
        self.whenReady = whenReady
    }
}

struct RecordingWriterSample<Payload> {
    let payload: Payload
    let sourceTime: CMTime
    let duration: CMTime
    let capturedHostTime: CMTime

    var endTime: CMTime {
        CMTimeAdd(sourceTime, duration)
    }
}

enum RecordingWriterFailure: Error, Equatable, Sendable {
    case videoAppendFailed
    case audioAppendFailed
    case audioBufferOverflow
}

enum RecordingWriterAppendResult: Equatable, Sendable {
    case appended
    case buffered
    case dropped
    case rejected
    case terminal(RecordingWriterFailure)
}

enum RecordingWriterFinalizationError: Error, Equatable, Sendable {
    case writerFailed
}

struct RecordingFinalizationOutcome: Equatable, Sendable {
    let boundary: CMTime
    let commonEndTime: CMTime?
}

struct RecordingAssetWriterAdapter: Sendable {
    let startSession: @Sendable (CMTime) -> Void
    let endSession: @Sendable (CMTime) -> Void
    let finishWriting: @Sendable (
        @escaping @Sendable (Result<Void, RecordingWriterFinalizationError>) -> Void
    ) -> Void

    static let immediateSuccess = RecordingAssetWriterAdapter(
        startSession: { _ in },
        endSession: { _ in },
        finishWriting: { $0(.success(())) }
    )
}

private final class RecordingFinalizationState: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    var isCompleted: Bool {
        lock.withLock { completed }
    }

    func markCompleted() {
        lock.withLock { completed = true }
    }
}

private final class RecordingFinalizationPreparation: @unchecked Sendable {
    typealias PreparationResult = Result<CMTime?, RecordingWriterFinalizationError>

    private let lock = NSLock()
    private var result: PreparationResult?
    private var continuation: CheckedContinuation<PreparationResult, Never>?

    func value() async -> PreparationResult {
        await withCheckedContinuation { continuation in
            let completed = lock.withLock { () -> PreparationResult? in
                if let result { return result }
                self.continuation = continuation
                return nil
            }
            if let completed {
                continuation.resume(returning: completed)
            }
        }
    }

    func complete(_ result: PreparationResult) {
        let continuation = lock.withLock { () -> CheckedContinuation<PreparationResult, Never>? in
            guard self.result == nil else { return nil }
            self.result = result
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(returning: result)
    }
}

struct RecordingFinalizationHandle: Sendable {
    private let task: Task<
        Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>,
        Never
    >
    private let state: RecordingFinalizationState

    fileprivate init(
        task: Task<Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>, Never>,
        state: RecordingFinalizationState
    ) {
        self.task = task
        self.state = state
    }

    var isCompleted: Bool {
        state.isCompleted
    }

    func value() async throws -> RecordingFinalizationOutcome {
        try await task.value.get()
    }
}

final class RecordingWriter<Sample> {
    private let videoInput: RecordingWriterInput<Sample>
    private let audioInput: RecordingWriterInput<Sample>
    private let assetWriter: RecordingAssetWriterAdapter
    private let prepareFirstVideoSample: (Sample) -> Void
    private var bufferedAudio: [RecordingWriterSample<Sample>] = []
    private var stopBoundary: RecordingStopBoundary?
    private var terminalFailure: RecordingWriterFailure?
    private var videoEndTime: CMTime?
    private var audioEndTime: CMTime?
    private var hasPreparedFirstVideoSample = false
    private var didPrepareFinalization = false
    private var finalizationHandle: RecordingFinalizationHandle?

    init(
        videoInput: RecordingWriterInput<Sample>,
        audioInput: RecordingWriterInput<Sample>,
        assetWriter: RecordingAssetWriterAdapter = .immediateSuccess,
        prepareFirstVideoSample: @escaping (Sample) -> Void = { _ in }
    ) {
        self.videoInput = videoInput
        self.audioInput = audioInput
        self.assetWriter = assetWriter
        self.prepareFirstVideoSample = prepareFirstVideoSample
    }

    var commonEndTime: CMTime? {
        guard let videoEndTime, let audioEndTime else { return nil }
        return RecordingTimeline.commonEnd(videoEnd: videoEndTime, audioEnd: audioEndTime)
    }

    func closeAdmission(at hostTime: CMTime) {
        stopBoundary = stopBoundary ?? RecordingStopBoundary(hostTime: hostTime)
    }

    func beginSession(atSourceTime sourceTime: CMTime) {
        assetWriter.startSession(sourceTime)
    }

    func requestStop(boundary: CMTime) -> RecordingFinalizationHandle {
        if let finalizationHandle { return finalizationHandle }

        closeAdmission(at: boundary)
        let acceptedBoundary = stopBoundary?.hostTime ?? boundary
        let state = RecordingFinalizationState()
        let preparation = RecordingFinalizationPreparation()
        let assetWriter = assetWriter
        let task: Task<
            Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>,
            Never
        > = Task {
            let prepared = await preparation.value()
            guard case let .success(commonEndTime) = prepared else {
                state.markCompleted()
                return .failure(.writerFailed)
            }
            let outcome = RecordingFinalizationOutcome(
                boundary: acceptedBoundary,
                commonEndTime: commonEndTime
            )
            return await withCheckedContinuation { continuation in
                assetWriter.finishWriting { result in
                    state.markCompleted()
                    continuation.resume(returning: result.map { outcome })
                }
            }
        }
        let handle = RecordingFinalizationHandle(task: task, state: state)
        finalizationHandle = handle
        prepareFinalization(whenReady: preparation)
        return handle
    }

    func appendVideo(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        guard stopBoundary == nil else { return .rejected }
        return appendVideoPayload(sample)
    }

    func flushAcceptedVideo(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        guard let stopBoundary,
              stopBoundary.disposition(
                for: sample.capturedHostTime,
                wasAcceptedBeforeStop: true
              ) == .flush else {
            return .rejected
        }
        return appendVideoPayload(sample)
    }

    func appendAudio(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        if let terminalFailure { return .terminal(terminalFailure) }
        guard stopBoundary == nil else { return .rejected }
        guard audioInput.isReadyForMoreMediaData() else {
            bufferedAudio.append(sample)
            guard bufferedAudioDuration <= CMTime(seconds: 0.5, preferredTimescale: 48_000) else {
                terminalFailure = .audioBufferOverflow
                return .terminal(.audioBufferOverflow)
            }
            return .buffered
        }
        if !bufferedAudio.isEmpty {
            let flushResult = flushAudioBuffer()
            guard flushResult == .appended else { return flushResult }
        }
        return appendAudioPayload(sample)
    }

    func flushAudioBuffer() -> RecordingWriterAppendResult {
        if let terminalFailure { return .terminal(terminalFailure) }
        guard !bufferedAudio.isEmpty else { return .appended }
        guard audioInput.isReadyForMoreMediaData() else { return .buffered }

        for sample in bufferedAudio {
            guard audioInput.append(sample.payload) else {
                terminalFailure = .audioAppendFailed
                return .terminal(.audioAppendFailed)
            }
            updateEnd(&audioEndTime, with: sample.endTime)
        }
        bufferedAudio.removeAll(keepingCapacity: true)
        return .appended
    }

    private var bufferedAudioDuration: CMTime {
        guard let first = bufferedAudio.first, let last = bufferedAudio.last else { return .zero }
        return CMTimeSubtract(last.endTime, first.sourceTime)
    }

    private func appendVideoPayload(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        if let terminalFailure { return .terminal(terminalFailure) }
        guard videoInput.isReadyForMoreMediaData() else { return .dropped }
        if !hasPreparedFirstVideoSample {
            prepareFirstVideoSample(sample.payload)
            hasPreparedFirstVideoSample = true
        }
        guard videoInput.append(sample.payload) else {
            terminalFailure = .videoAppendFailed
            return .terminal(.videoAppendFailed)
        }
        updateEnd(&videoEndTime, with: sample.endTime)
        return .appended
    }

    private func appendAudioPayload(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        guard audioInput.append(sample.payload) else {
            terminalFailure = .audioAppendFailed
            return .terminal(.audioAppendFailed)
        }
        updateEnd(&audioEndTime, with: sample.endTime)
        return .appended
    }

    private func prepareFinalization(
        whenReady preparation: RecordingFinalizationPreparation
    ) {
        guard !didPrepareFinalization else { return }
        if !bufferedAudio.isEmpty, !audioInput.isReadyForMoreMediaData() {
            audioInput.whenReady { [self] in
                prepareFinalization(whenReady: preparation)
            }
            return
        }
        if !bufferedAudio.isEmpty, flushAudioBuffer() != .appended {
            preparation.complete(.failure(.writerFailed))
            return
        }

        didPrepareFinalization = true
        videoInput.markAsFinished()
        audioInput.markAsFinished()
        let commonEndTime = commonEndTime
        if let commonEndTime {
            assetWriter.endSession(commonEndTime)
        }
        preparation.complete(.success(commonEndTime))
    }
}

enum RecordingWriterCreationError: Error {
    case cannotAddVideoInput
    case cannotAddAudioInput
    case couldNotStartWriting
}

extension RecordingWriter where Sample == CMSampleBuffer {
    static func makeAVFoundationWriter(
        outputURL: URL,
        configuration: RecordingConfiguration
    ) throws -> RecordingWriter<CMSampleBuffer> {
        let settings = RecordingWriterSettings(configuration: configuration)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: settings.fileType)
        writer.movieFragmentInterval = settings.movieFragmentInterval
        writer.metadata = settings.metadata

        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: settings.videoOutputSettings
        )
        videoInput.expectsMediaDataInRealTime = settings.videoInputExpectsMediaDataInRealTime
        videoInput.transform = settings.videoTransform
        videoInput.mediaTimeScale = settings.videoTimeScale

        let audioInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: settings.audioOutputSettings
        )
        audioInput.expectsMediaDataInRealTime = settings.audioInputExpectsMediaDataInRealTime
        audioInput.mediaTimeScale = settings.audioTimeScale

        guard writer.canAdd(videoInput) else {
            throw RecordingWriterCreationError.cannotAddVideoInput
        }
        writer.add(videoInput)
        guard writer.canAdd(audioInput) else {
            throw RecordingWriterCreationError.cannotAddAudioInput
        }
        writer.add(audioInput)
        guard writer.startWriting() else {
            throw RecordingWriterCreationError.couldNotStartWriting
        }

        let writerBox = AVRecordingAssetWriterBox(writer: writer)
        let videoInputBox = AVRecordingWriterInputBox(input: videoInput, label: "video")
        let audioInputBox = AVRecordingWriterInputBox(input: audioInput, label: "audio")
        return RecordingWriter<CMSampleBuffer>(
            videoInput: videoInputBox.adapter,
            audioInput: audioInputBox.adapter,
            assetWriter: writerBox.adapter,
            prepareFirstVideoSample: configuration.markFirstVideoSampleForKeyFrame
        )
    }
}

private final class AVRecordingWriterInputBox: @unchecked Sendable {
    private let input: AVAssetWriterInput
    private let readinessQueue: DispatchQueue

    init(input: AVAssetWriterInput, label: String) {
        self.input = input
        readinessQueue = DispatchQueue(label: "com.mavio.recording-writer.\(label)")
    }

    var adapter: RecordingWriterInput<CMSampleBuffer> {
        RecordingWriterInput(
            isReadyForMoreMediaData: { [self] in input.isReadyForMoreMediaData },
            append: { [self] in input.append($0) },
            markAsFinished: { [self] in input.markAsFinished() },
            whenReady: { [self] callback in
                guard !input.isReadyForMoreMediaData else {
                    callback()
                    return
                }
                let callback = RecordingOneShotCallback(callback)
                input.requestMediaDataWhenReady(on: readinessQueue) { [self, callback] in
                    if input.isReadyForMoreMediaData {
                        callback.call()
                    }
                }
            }
        )
    }
}

private final class RecordingOneShotCallback: @unchecked Sendable {
    private let lock = NSLock()
    private let callback: () -> Void
    private var called = false

    init(_ callback: @escaping () -> Void) {
        self.callback = callback
    }

    func call() {
        let shouldCall = lock.withLock {
            guard !called else { return false }
            called = true
            return true
        }
        if shouldCall { callback() }
    }
}

private final class AVRecordingAssetWriterBox: @unchecked Sendable {
    private let writer: AVAssetWriter

    init(writer: AVAssetWriter) {
        self.writer = writer
    }

    var adapter: RecordingAssetWriterAdapter {
        RecordingAssetWriterAdapter(
            startSession: { [self] in writer.startSession(atSourceTime: $0) },
            endSession: { [self] in writer.endSession(atSourceTime: $0) },
            finishWriting: { [self] completion in
                writer.finishWriting { [self] in
                    if self.writer.status == .completed {
                        completion(.success(()))
                    } else {
                        completion(.failure(.writerFailed))
                    }
                }
            }
        )
    }
}

private func updateEnd(_ current: inout CMTime?, with candidate: CMTime) {
    guard let existing = current else {
        current = candidate
        return
    }
    if CMTimeCompare(candidate, existing) > 0 {
        current = candidate
    }
}
