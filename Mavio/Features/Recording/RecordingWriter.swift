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
        videoOutputSettings = configuration.videoOutputSettings
        audioOutputSettings = configuration.audioOutputSettings
    }
}

struct RecordingWriterInput<Sample> {
    let isReadyForMoreMediaData: () -> Bool
    let append: (Sample) -> Bool
    let markAsFinished: () -> Void
    let whenReady: (@escaping @Sendable () -> Void) -> Void

    init(
        isReadyForMoreMediaData: @escaping () -> Bool,
        append: @escaping (Sample) -> Bool,
        markAsFinished: @escaping () -> Void,
        whenReady: @escaping (@escaping @Sendable () -> Void) -> Void = { $0() }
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
    let whenFailedOrCancelled: @Sendable (@escaping @Sendable () -> Void) -> Void

    init(
        startSession: @escaping @Sendable (CMTime) -> Void,
        endSession: @escaping @Sendable (CMTime) -> Void,
        finishWriting: @escaping @Sendable (
            @escaping @Sendable (Result<Void, RecordingWriterFinalizationError>) -> Void
        ) -> Void,
        whenFailedOrCancelled: @escaping @Sendable (
            @escaping @Sendable () -> Void
        ) -> Void = { _ in }
    ) {
        self.startSession = startSession
        self.endSession = endSession
        self.finishWriting = finishWriting
        self.whenFailedOrCancelled = whenFailedOrCancelled
    }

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

private final class RecordingFinalizationCompletion: @unchecked Sendable {
    typealias FinalResult = Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>

    private let lock = NSLock()
    private var result: FinalResult?
    private var continuation: CheckedContinuation<FinalResult, Never>?

    func value() async -> FinalResult {
        await withCheckedContinuation { continuation in
            let completed = lock.withLock { () -> FinalResult? in
                if let result { return result }
                self.continuation = continuation
                return nil
            }
            if let completed {
                continuation.resume(returning: completed)
            }
        }
    }

    func complete(_ result: FinalResult) {
        let continuation = lock.withLock { () -> CheckedContinuation<FinalResult, Never>? in
            guard self.result == nil else { return nil }
            self.result = result
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(returning: result)
    }
}

private final class RecordingFinalizationWaiter: @unchecked Sendable {
    private typealias WaitResult = Result<RecordingFinalizationOutcome, any Error>

    private let lock = NSLock()
    private var result: WaitResult?
    private var continuation: CheckedContinuation<RecordingFinalizationOutcome, any Error>?

    func value(
        waitRegistration: @Sendable () -> Void = {}
    ) async throws -> RecordingFinalizationOutcome {
        try await withCheckedThrowingContinuation { continuation in
            var didRegister = false
            let completed = lock.withLock { () -> WaitResult? in
                if let result { return result }
                self.continuation = continuation
                didRegister = true
                return nil
            }
            if let completed {
                continuation.resume(with: completed)
            } else if didRegister {
                waitRegistration()
            }
        }
    }

    func complete(
        _ result: Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>
    ) {
        resolve(result.mapError { $0 as any Error })
    }

    func cancel() {
        resolve(.failure(CancellationError()))
    }

    private func resolve(_ result: WaitResult) {
        let continuation = lock.withLock {
            () -> CheckedContinuation<RecordingFinalizationOutcome, any Error>? in
            guard self.result == nil else { return nil }
            self.result = result
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume(with: result)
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

    func value(
        waitRegistration: @Sendable () -> Void = {}
    ) async throws -> RecordingFinalizationOutcome {
        try Task.checkCancellation()
        let waiter = RecordingFinalizationWaiter()
        Task {
            waiter.complete(await task.value)
        }
        return try await withTaskCancellationHandler {
            try await waiter.value(waitRegistration: waitRegistration)
        } onCancel: {
            waiter.cancel()
        }
    }
}

actor RecordingFinalizationRegistry {
    typealias WaitPreparation = @Sendable (UUID, String) async -> Void
    enum WaitObservationEvent: Equatable, Sendable {
        case handlesCaptured(Int)
        case handleWaitRegistered
        case completed
    }
    typealias WaitObservation = @Sendable (UUID, String, WaitObservationEvent) -> Void

    static let shared = RecordingFinalizationRegistry()

    private struct Key: Hashable, Sendable {
        let ownerUserID: String
        let userSessionGeneration: UInt64
        let sessionID: UUID
    }

    private struct Entry: Sendable {
        let id: UUID
        let handle: RecordingFinalizationHandle
    }

    private var entries: [Key: Entry] = [:]
    private let waitPreparation: WaitPreparation
    private let waitObservation: WaitObservation

    init(
        waitPreparation: @escaping WaitPreparation = { _, _ in },
        waitObservation: @escaping WaitObservation = { _, _, _ in }
    ) {
        self.waitPreparation = waitPreparation
        self.waitObservation = waitObservation
    }

    func register(
        _ handle: RecordingFinalizationHandle,
        sessionID: UUID,
        identity: UserSessionIdentity
    ) {
        guard !handle.isCompleted else { return }
        let key = Key(
            ownerUserID: identity.userID,
            userSessionGeneration: identity.generation,
            sessionID: sessionID
        )
        let entry = Entry(id: UUID(), handle: handle)
        entries[key] = entry
        Task {
            _ = try? await handle.value()
            release(key: key, entryID: entry.id)
        }
    }

    func handle(
        sessionID: UUID,
        recordingIdentity: UserSessionIdentity,
        requestingIdentity: UserSessionIdentity
    ) -> RecordingFinalizationHandle? {
        guard recordingIdentity.userID == requestingIdentity.userID else { return nil }
        return entries[
            Key(
                ownerUserID: recordingIdentity.userID,
                userSessionGeneration: recordingIdentity.generation,
                sessionID: sessionID
            )
        ]?.handle
    }

    func waitUntilSettled(sessionID: UUID, ownerUserID: String) async {
        await waitPreparation(sessionID, ownerUserID)
        let handles = entries.compactMap { key, entry in
            key.ownerUserID == ownerUserID && key.sessionID == sessionID
                ? entry.handle
                : nil
        }
        waitObservation(sessionID, ownerUserID, .handlesCaptured(handles.count))
        for handle in handles {
            _ = try? await handle.value {
                waitObservation(sessionID, ownerUserID, .handleWaitRegistered)
            }
        }
        waitObservation(sessionID, ownerUserID, .completed)
    }

    private func release(key: Key, entryID: UUID) {
        guard entries[key]?.id == entryID else { return }
        entries[key] = nil
    }
}

final class RecordingWriter<Sample>: @unchecked Sendable {
    private let videoInput: RecordingWriterInput<Sample>
    private let audioInput: RecordingWriterInput<Sample>
    private let assetWriter: RecordingAssetWriterAdapter
    private let prepareFirstVideoSample: (Sample) -> Void
    private let stateQueue = DispatchQueue(label: "com.mavio.recording-writer.state")
    private let stateQueueKey = DispatchSpecificKey<Void>()
    private var bufferedAudio: [RecordingWriterSample<Sample>] = []
    private var stopBoundary: RecordingStopBoundary?
    private var terminalFailure: RecordingWriterFailure?
    private var videoEndTime: CMTime?
    private var audioEndTime: CMTime?
    private var hasPreparedFirstVideoSample = false
    private var audioReadinessRegistered = false
    private var acceptedVideoFlushCompleted = false
    private var didFinishInputs = false
    private var finishWritingStarted = false
    private var assetWriterFailedOrCancelled = false
    private var finalizationResolved = false
    private var finalizationHandle: RecordingFinalizationHandle?
    private var finalizationCompletion: RecordingFinalizationCompletion?
    private var finalizationState: RecordingFinalizationState?
    private var finalizationBoundary: CMTime?
    private var maximumSourceTime: CMTime?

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
        stateQueue.setSpecific(key: stateQueueKey, value: ())
        assetWriter.whenFailedOrCancelled { [weak self] in
            self?.stateQueue.async { [weak self] in
                self?.assetWriterDidFailOrCancel()
            }
        }
    }

    var commonEndTime: CMTime? {
        withState { commonEndTimeOnStateQueue }
    }

    private var commonEndTimeOnStateQueue: CMTime? {
        guard let videoEndTime, let audioEndTime else { return nil }
        let commonEnd = RecordingTimeline.commonEnd(
            videoEnd: videoEndTime,
            audioEnd: audioEndTime
        )
        guard let maximumSourceTime else { return commonEnd }
        return CMTimeCompare(commonEnd, maximumSourceTime) <= 0
            ? commonEnd
            : maximumSourceTime
    }

    func closeAdmission(at hostTime: CMTime) {
        withState {
            stopBoundary = stopBoundary ?? RecordingStopBoundary(hostTime: hostTime)
            discardBufferedAudioAfterStopBoundary()
        }
    }

    func beginSession(atSourceTime sourceTime: CMTime) {
        withState {
            guard !didFinishInputs, !finalizationResolved else { return }
            assetWriter.startSession(sourceTime)
        }
    }

    func requestStop(
        boundary: CMTime,
        maximumSourceTime: CMTime? = nil
    ) -> RecordingFinalizationHandle {
        let handle = withState { () -> RecordingFinalizationHandle in
            if let finalizationHandle { return finalizationHandle }

            stopBoundary = stopBoundary ?? RecordingStopBoundary(hostTime: boundary)
            self.maximumSourceTime = maximumSourceTime
            discardBufferedAudioAfterStopBoundary()
            let completion = RecordingFinalizationCompletion()
            let state = RecordingFinalizationState()
            let task: Task<
                Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>,
                Never
            > = Task { [self] in
                let result = await completion.value()
                withExtendedLifetime(self) {}
                return result
            }
            let handle = RecordingFinalizationHandle(task: task, state: state)
            finalizationHandle = handle
            finalizationCompletion = completion
            finalizationState = state
            finalizationBoundary = stopBoundary?.hostTime ?? boundary
            return handle
        }
        advanceFinalizationAsync()
        return handle
    }

    func completeAcceptedVideoFlush() {
        let shouldAdvance = withState {
            guard stopBoundary != nil,
                  !acceptedVideoFlushCompleted,
                  !didFinishInputs,
                  !finalizationResolved else {
                return false
            }
            acceptedVideoFlushCompleted = true
            return true
        }
        if shouldAdvance { advanceFinalizationAsync() }
    }

    func appendVideo(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        withState {
            if let terminalFailure { return .terminal(terminalFailure) }
            guard stopBoundary == nil, !didFinishInputs, !finalizationResolved else {
                return .rejected
            }
            return appendVideoPayload(sample)
        }
    }

    func flushAcceptedVideo(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        withState {
            if let terminalFailure { return .terminal(terminalFailure) }
            guard !acceptedVideoFlushCompleted,
                  !didFinishInputs,
                  !finalizationResolved,
                  let stopBoundary,
                  stopBoundary.disposition(
                    for: sample.capturedHostTime,
                    wasAcceptedBeforeStop: true
                  ) == .flush else {
                return .rejected
            }
            return appendVideoPayload(sample)
        }
    }

    func appendVideoRespectingAdmission(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        withState {
            if let terminalFailure { return .terminal(terminalFailure) }
            guard !didFinishInputs, !finalizationResolved else { return .rejected }
            if let stopBoundary {
                guard !acceptedVideoFlushCompleted,
                      stopBoundary.disposition(
                        for: sample.capturedHostTime,
                        wasAcceptedBeforeStop: true
                      ) == .flush else {
                    return .rejected
                }
            }
            return appendVideoPayload(sample)
        }
    }

    func appendAudio(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        withState {
            if let terminalFailure { return .terminal(terminalFailure) }
            guard stopBoundary == nil, !didFinishInputs, !finalizationResolved else {
                return .rejected
            }

            return appendOrBufferAudio(sample)
        }
    }

    func appendAudioRespectingAdmission(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        withState {
            if let terminalFailure { return .terminal(terminalFailure) }
            guard !didFinishInputs, !finalizationResolved else { return .rejected }
            if let stopBoundary,
               stopBoundary.disposition(
                for: sample.capturedHostTime,
                wasAcceptedBeforeStop: true
               ) != .flush {
                return .rejected
            }
            return appendOrBufferAudio(sample)
        }
    }

    func flushAudioBuffer() -> RecordingWriterAppendResult {
        withState { drainAudioBuffer() }
    }

    private func drainAudioBuffer() -> RecordingWriterAppendResult {
        if let terminalFailure { return .terminal(terminalFailure) }
        guard !didFinishInputs, !finalizationResolved else { return .rejected }
        guard !bufferedAudio.isEmpty else { return .appended }

        while let sample = bufferedAudio.first {
            if let stopBoundary,
               stopBoundary.disposition(
                for: sample.capturedHostTime,
                wasAcceptedBeforeStop: true
               ) != .flush {
                bufferedAudio.removeFirst()
                continue
            }
            guard audioInput.isReadyForMoreMediaData() else {
                armAudioReadiness()
                return .buffered
            }
            guard audioInput.append(sample.payload) else {
                return recordTerminalFailure(.audioAppendFailed)
            }
            bufferedAudio.removeFirst()
            updateEnd(&audioEndTime, with: sample.endTime)
        }
        return .appended
    }

    private func appendOrBufferAudio(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        if bufferedAudio.isEmpty, audioInput.isReadyForMoreMediaData() {
            return appendAudioPayload(sample)
        }
        bufferedAudio.append(sample)
        guard bufferedAudioDuration <= CMTime(seconds: 0.5, preferredTimescale: 48_000) else {
            return recordTerminalFailure(.audioBufferOverflow)
        }
        return drainAudioBuffer()
    }

    private func discardBufferedAudioAfterStopBoundary() {
        guard let stopBoundary else { return }
        bufferedAudio.removeAll { sample in
            stopBoundary.disposition(
                for: sample.capturedHostTime,
                wasAcceptedBeforeStop: true
            ) != .flush
        }
    }

    private var bufferedAudioDuration: CMTime {
        guard let first = bufferedAudio.first, let last = bufferedAudio.last else { return .zero }
        return CMTimeSubtract(last.endTime, first.sourceTime)
    }

    private func appendVideoPayload(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        guard videoInput.isReadyForMoreMediaData() else { return .dropped }
        if !hasPreparedFirstVideoSample {
            prepareFirstVideoSample(sample.payload)
            hasPreparedFirstVideoSample = true
        }
        guard videoInput.append(sample.payload) else {
            return recordTerminalFailure(.videoAppendFailed)
        }
        updateEnd(&videoEndTime, with: sample.endTime)
        return .appended
    }

    private func appendAudioPayload(
        _ sample: RecordingWriterSample<Sample>
    ) -> RecordingWriterAppendResult {
        guard audioInput.append(sample.payload) else {
            return recordTerminalFailure(.audioAppendFailed)
        }
        updateEnd(&audioEndTime, with: sample.endTime)
        return .appended
    }

    private func armAudioReadiness() {
        guard !audioReadinessRegistered,
              !bufferedAudio.isEmpty,
              !didFinishInputs,
              !finalizationResolved else {
            return
        }
        audioReadinessRegistered = true
        audioInput.whenReady { [weak self] in
            guard let self else { return }
            self.stateQueue.async { [weak self] in
                guard let self else { return }
                guard !self.didFinishInputs, !self.finalizationResolved else { return }
                _ = self.drainAudioBuffer()
                self.advanceFinalization()
            }
        }
    }

    private func recordTerminalFailure(
        _ failure: RecordingWriterFailure
    ) -> RecordingWriterAppendResult {
        terminalFailure = terminalFailure ?? failure
        if finalizationCompletion != nil {
            resolveFinalization(.failure(.writerFailed))
        }
        return .terminal(terminalFailure ?? failure)
    }

    private func assetWriterDidFailOrCancel() {
        guard !assetWriterFailedOrCancelled, !finalizationResolved else { return }
        assetWriterFailedOrCancelled = true
        if finalizationCompletion != nil {
            resolveFinalization(.failure(.writerFailed))
        }
    }

    private func advanceFinalizationAsync() {
        stateQueue.async { [weak self] in
            self?.advanceFinalization()
        }
    }

    private func advanceFinalization() {
        guard finalizationCompletion != nil,
              !finalizationResolved,
              !finishWritingStarted else {
            return
        }
        if terminalFailure != nil || assetWriterFailedOrCancelled {
            resolveFinalization(.failure(.writerFailed))
            return
        }
        guard acceptedVideoFlushCompleted else { return }

        let audioResult = drainAudioBuffer()
        if case .terminal = audioResult {
            resolveFinalization(.failure(.writerFailed))
            return
        }
        guard bufferedAudio.isEmpty else { return }

        didFinishInputs = true
        videoInput.markAsFinished()
        audioInput.markAsFinished()
        let commonEndTime = commonEndTimeOnStateQueue
        if let commonEndTime {
            assetWriter.endSession(commonEndTime)
        }
        guard let boundary = finalizationBoundary else {
            resolveFinalization(.failure(.writerFailed))
            return
        }
        let outcome = RecordingFinalizationOutcome(
            boundary: boundary,
            commonEndTime: commonEndTime
        )
        finishWritingStarted = true
        assetWriter.finishWriting { [weak self] result in
            guard let self else { return }
            self.stateQueue.async { [weak self] in
                self?.finishWritingCompleted(result, outcome: outcome)
            }
        }
    }

    private func finishWritingCompleted(
        _ result: Result<Void, RecordingWriterFinalizationError>,
        outcome: RecordingFinalizationOutcome
    ) {
        guard finishWritingStarted, !finalizationResolved else { return }
        resolveFinalization(result.map { outcome })
    }

    private func resolveFinalization(
        _ result: Result<RecordingFinalizationOutcome, RecordingWriterFinalizationError>
    ) {
        guard !finalizationResolved,
              let completion = finalizationCompletion,
              let state = finalizationState else {
            return
        }
        finalizationResolved = true
        state.markCompleted()
        completion.complete(result)
    }

    private func withState<T>(_ body: () -> T) -> T {
        if DispatchQueue.getSpecific(key: stateQueueKey) != nil {
            return body()
        }
        return stateQueue.sync(execute: body)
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
                input.requestMediaDataWhenReady(on: readinessQueue) { [self] in
                    if input.isReadyForMoreMediaData {
                        callback()
                    }
                }
            }
        )
    }
}

private final class AVRecordingAssetWriterBox: @unchecked Sendable {
    private let writer: AVAssetWriter
    private var statusObservation: NSKeyValueObservation?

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
            },
            whenFailedOrCancelled: { [self] callback in
                statusObservation = writer.observe(\.status, options: [.initial, .new]) {
                    writer,
                    _ in
                    guard writer.status == .failed || writer.status == .cancelled else { return }
                    callback()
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
