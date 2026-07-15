import AVFoundation
import CoreMedia
import CoreVideo
import VideoToolbox
import XCTest
@testable import Mavio

final class RecordingWriterTests: XCTestCase {
    func testClosingAdmissionRejectsNewSamplesAndFlushesAcceptedBFrameAtBoundary() {
        let video = WriterInputFake<Int>()
        let writer = makeWriter(video: video)
        writer.closeAdmission(at: writerTime(10))

        XCTAssertEqual(
            writer.appendVideo(sample(1, source: 1, host: 9.9)),
            .rejected
        )
        XCTAssertEqual(
            writer.flushAcceptedVideo(sample(2, source: 1.1, host: 10)),
            .appended
        )
        XCTAssertEqual(
            writer.flushAcceptedVideo(sample(3, source: 1.2, host: 10.001)),
            .rejected
        )
        XCTAssertEqual(video.appended, [2])
    }

    func testVideoDropsWhenInputIsNotReady() {
        let video = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(video: video)

        XCTAssertEqual(writer.appendVideo(sample(1, source: 1, host: 1)), .dropped)
        XCTAssertTrue(video.appended.isEmpty)
    }

    func testAudioBuffersForAtMostFiveHundredMillisecondsThenFlushesInOrder() {
        let audio = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(audio: audio)

        XCTAssertEqual(
            writer.appendAudio(sample(1, source: 1, host: 1, duration: 0.02)),
            .buffered
        )
        XCTAssertEqual(
            writer.appendAudio(sample(2, source: 1.48, host: 1.48, duration: 0.02)),
            .buffered
        )

        audio.isReady = true
        XCTAssertEqual(writer.flushAudioBuffer(), .appended)
        XCTAssertEqual(audio.appended, [1, 2])
    }

    func testAudioBufferOverflowIsTerminal() {
        let audio = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(audio: audio)

        XCTAssertEqual(
            writer.appendAudio(sample(1, source: 1, host: 1, duration: 0.02)),
            .buffered
        )
        XCTAssertEqual(
            writer.appendAudio(sample(2, source: 1.481, host: 1.481, duration: 0.02)),
            .terminal(.audioBufferOverflow)
        )
    }

    func testBufferedAudioFlushesBeforeNewAudioWhenReadinessReturns() {
        let audio = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(audio: audio)
        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)

        audio.isReady = true

        XCTAssertEqual(writer.appendAudio(sample(2, source: 1.1, host: 1.1)), .appended)
        XCTAssertEqual(audio.appended, [1, 2])
    }

    func testAudioAppendFailureIsTerminal() {
        let audio = WriterInputFake<Int>(appendResult: false)
        let writer = makeWriter(audio: audio)

        XCTAssertEqual(
            writer.appendAudio(sample(1, source: 1, host: 1)),
            .terminal(.audioAppendFailed)
        )
    }

    func testWriterReportsCommonEndpointFromSuccessfullyAppendedTracks() {
        let writer = makeWriter()

        XCTAssertEqual(writer.appendVideo(sample(1, source: 4, host: 4, duration: 0.4)), .appended)
        XCTAssertEqual(writer.appendAudio(sample(2, source: 4, host: 4, duration: 0.25)), .appended)

        XCTAssertEqual(writer.commonEndTime, writerTime(4.25, timescale: 48_000))
    }

    func testEveryTerminalReasonCanWinAndRetainsItsOutcomeIntents() {
        let cases: [RecordingTerminalEvent] = [
            RecordingTerminalEvent(
                reason: .userStop,
                persistence: .preserve,
                haptic: .light,
                navigation: .upload,
                toast: .none
            ),
            RecordingTerminalEvent(
                reason: .closeDiscard,
                persistence: .discard,
                haptic: .none,
                navigation: .home,
                toast: .none
            ),
            automaticEvent(reason: .background),
            automaticEvent(reason: .lock),
            RecordingTerminalEvent(
                reason: .lowStorage,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStoppedLowStorage
            ),
            RecordingTerminalEvent(
                reason: .criticalThermal,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStoppedDeviceTooHot
            ),
            conditionalFailureEvent(reason: .runtimeError),
            conditionalFailureEvent(reason: .mediaServicesReset),
            RecordingTerminalEvent(
                reason: .microphoneLoss,
                persistence: .preserve,
                haptic: .none,
                navigation: .upload,
                toast: .recordingStopped
            ),
            conditionalFailureEvent(reason: .writerFailure),
            RecordingTerminalEvent(
                reason: .startupFailure,
                persistence: .discard,
                haptic: .none,
                navigation: .home,
                toast: .recordingFailed
            )
        ]

        for expected in cases {
            let arbiter = RecordingTerminalEventArbiter()

            XCTAssertTrue(arbiter.accept(expected), "Expected \(expected.reason) to win")
            XCTAssertFalse(arbiter.accept(cases[0]))
            XCTAssertEqual(arbiter.acceptedEvent, expected)
        }
    }

    func testConcurrentTerminalRaceAcceptsExactlyOneCompleteEvent() async {
        let arbiter = RecordingTerminalEventArbiter()
        let events = RecordingTerminalReason.allCases.map(RecordingTerminalEvent.init(reason:))

        let acceptedCount = await withTaskGroup(of: Bool.self, returning: Int.self) { group in
            for event in events {
                group.addTask { arbiter.accept(event) }
            }
            var count = 0
            for await accepted in group where accepted {
                count += 1
            }
            return count
        }

        XCTAssertEqual(acceptedCount, 1)
        XCTAssertTrue(events.contains(try XCTUnwrap(arbiter.acceptedEvent)))
    }

    func testWriterSettingsReuseTaskThreeConfigurationWithoutMetadata() throws {
        let configuration = writerConfiguration()
        let settings = RecordingWriterSettings(configuration: configuration)
        let compression = try XCTUnwrap(
            settings.videoOutputSettings[AVVideoCompressionPropertiesKey] as? [String: Any]
        )

        XCTAssertEqual(settings.fileType, .mov)
        XCTAssertEqual(settings.movieFragmentInterval, CMTime(seconds: 5, preferredTimescale: 1))
        XCTAssertTrue(settings.metadata.isEmpty)
        XCTAssertTrue(settings.videoInputExpectsMediaDataInRealTime)
        XCTAssertTrue(settings.audioInputExpectsMediaDataInRealTime)
        XCTAssertEqual(settings.videoTransform, .identity)
        XCTAssertEqual(settings.videoTimeScale, 600)
        XCTAssertEqual(settings.audioTimeScale, 48_000)
        XCTAssertEqual(settings.videoOutputSettings[AVVideoCodecKey] as? AVVideoCodecType, .hevc)
        XCTAssertEqual(compression[AVVideoAllowFrameReorderingKey] as? Bool, true)
        XCTAssertEqual(compression[AVVideoMaxKeyFrameIntervalDurationKey] as? Int, 1)
        XCTAssertEqual(settings.audioOutputSettings[AVSampleRateKey] as? Double, 48_000)
    }

    func testWriterMarksOnlyFirstSuccessfullyAdmittedVideoSampleForIDR() {
        let video = WriterInputFake<Int>(isReady: false)
        var prepared: [Int] = []
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: WriterInputFake<Int>().adapter,
            prepareFirstVideoSample: { prepared.append($0) }
        )

        XCTAssertEqual(writer.appendVideo(sample(1, source: 1, host: 1)), .dropped)
        video.isReady = true
        XCTAssertEqual(writer.appendVideo(sample(2, source: 2, host: 2)), .appended)
        XCTAssertEqual(writer.appendVideo(sample(3, source: 3, host: 3)), .appended)

        XCTAssertEqual(prepared, [2])
    }

    func testRequestStopReturnsTransferableHandleBeforeFinalizationCompletes() async throws {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>()
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        writer.beginSession(atSourceTime: writerTime(0.75))
        _ = writer.appendVideo(sample(1, source: 1, host: 1, duration: 0.4))
        _ = writer.appendAudio(sample(2, source: 1, host: 1, duration: 0.25))

        let handle = writer.requestStop(boundary: writerTime(10))
        requireSendable(handle)

        XCTAssertEqual(writer.appendVideo(sample(3, source: 2, host: 2)), .rejected)
        XCTAssertEqual(video.markAsFinishedCount, 1)
        XCTAssertEqual(audio.markAsFinishedCount, 1)
        XCTAssertFalse(handle.isCompleted)

        await finalizer.waitUntilStarted()
        XCTAssertEqual(finalizer.startSessionTime, writerTime(0.75))
        XCTAssertEqual(finalizer.endSessionTime, writerTime(1.25))
        XCTAssertFalse(handle.isCompleted)

        finalizer.completeSuccessfully()
        let outcome = try await handle.value()
        XCTAssertEqual(outcome.boundary, writerTime(10))
        XCTAssertEqual(outcome.commonEndTime, writerTime(1.25))
        XCTAssertTrue(handle.isCompleted)
    }

    func testFinalizationHandleRetainsRecoverableWriterFailure() async {
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: WriterInputFake<Int>().adapter,
            assetWriter: finalizer.adapter
        )

        let handle = writer.requestStop(boundary: writerTime(20))
        await finalizer.waitUntilStarted()
        finalizer.fail()

        do {
            _ = try await handle.value()
            XCTFail("Expected writer failure")
        } catch {
            XCTAssertEqual(error as? RecordingWriterFinalizationError, .writerFailed)
        }
    }

    func testRequestStopOwnsPendingAudioFlushBeforeFinalization() async throws {
        let audio = WriterInputFake<Int>(isReady: false)
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)

        let handle = writer.requestStop(boundary: writerTime(30))

        XCTAssertFalse(handle.isCompleted)
        XCTAssertEqual(audio.markAsFinishedCount, 0)
        XCTAssertFalse(finalizer.hasStarted)

        audio.isReady = true
        await finalizer.waitUntilStarted()

        XCTAssertEqual(audio.appended, [1])
        XCTAssertEqual(audio.markAsFinishedCount, 1)
        finalizer.completeSuccessfully()
        _ = try await handle.value()
    }
}

private func automaticEvent(reason: RecordingTerminalReason) -> RecordingTerminalEvent {
    RecordingTerminalEvent(
        reason: reason,
        persistence: .preserveIfValid,
        haptic: .none,
        navigation: .uploadIfValidOtherwiseHome,
        toast: .none
    )
}

private func conditionalFailureEvent(reason: RecordingTerminalReason) -> RecordingTerminalEvent {
    RecordingTerminalEvent(
        reason: reason,
        persistence: .preserveIfValid,
        haptic: .none,
        navigation: .uploadIfValidOtherwiseHome,
        toast: .recordingStoppedIfValidOtherwiseRecordingFailed
    )
}

private final class WriterInputFake<Sample> {
    var isReady: Bool {
        didSet {
            guard isReady else { return }
            let callbacks = readinessCallbacks
            readinessCallbacks.removeAll()
            callbacks.forEach { $0() }
        }
    }
    var appendResult: Bool
    private(set) var appended: [Sample] = []
    private(set) var markAsFinishedCount = 0
    private var readinessCallbacks: [() -> Void] = []

    init(isReady: Bool = true, appendResult: Bool = true) {
        self.isReady = isReady
        self.appendResult = appendResult
    }

    var adapter: RecordingWriterInput<Sample> {
        RecordingWriterInput(
            isReadyForMoreMediaData: { self.isReady },
            append: {
                self.appended.append($0)
                return self.appendResult
            },
            markAsFinished: { self.markAsFinishedCount += 1 },
            whenReady: {
                if self.isReady {
                    $0()
                } else {
                    self.readinessCallbacks.append($0)
                }
            }
        )
    }
}

private final class RecordingAssetWriterFake: @unchecked Sendable {
    private let lock = NSLock()
    private let startedStream: AsyncStream<Void>
    private let startedContinuation: AsyncStream<Void>.Continuation
    private var completion: (@Sendable (Result<Void, RecordingWriterFinalizationError>) -> Void)?
    private var storedStartSessionTime: CMTime?
    private var storedEndSessionTime: CMTime?

    init() {
        (startedStream, startedContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    var adapter: RecordingAssetWriterAdapter {
        RecordingAssetWriterAdapter(
            startSession: { [self] time in
                lock.withLock { storedStartSessionTime = time }
            },
            endSession: { [self] time in
                lock.withLock { storedEndSessionTime = time }
            },
            finishWriting: { [self] completion in
                lock.withLock { self.completion = completion }
                startedContinuation.yield()
            }
        )
    }

    var endSessionTime: CMTime? {
        lock.withLock { storedEndSessionTime }
    }

    var startSessionTime: CMTime? {
        lock.withLock { storedStartSessionTime }
    }

    var hasStarted: Bool {
        lock.withLock { completion != nil }
    }

    func waitUntilStarted() async {
        var iterator = startedStream.makeAsyncIterator()
        _ = await iterator.next()
    }

    func completeSuccessfully() {
        let callback = lock.withLock { completion }
        callback?(.success(()))
    }

    func fail() {
        let callback = lock.withLock { completion }
        callback?(.failure(.writerFailed))
    }
}

private func makeWriter(
    video: WriterInputFake<Int> = WriterInputFake(),
    audio: WriterInputFake<Int> = WriterInputFake()
) -> RecordingWriter<Int> {
    RecordingWriter(videoInput: video.adapter, audioInput: audio.adapter)
}

private func sample(
    _ payload: Int,
    source: Double,
    host: Double,
    duration: Double = 0.01
) -> RecordingWriterSample<Int> {
    RecordingWriterSample(
        payload: payload,
        sourceTime: writerTime(source),
        duration: writerTime(duration),
        capturedHostTime: writerTime(host)
    )
}

private func writerTime(
    _ seconds: Double,
    timescale: CMTimeScale = 1_000
) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: timescale)
}

private func writerConfiguration() -> RecordingConfiguration {
    RecordingConfiguration(
        videoMode: .hevc1080p60CBR,
        captureFormat: RecordingCaptureFormatCriteria(
            width: 1_920,
            height: 1_080,
            mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            automaticallyAdjustsVideoHDREnabled: false,
            videoHDREnabled: false,
            automaticallyConfiguresCaptureDeviceForWideColor: false,
            activeColorSpace: .sRGB,
            frameRate: 60
        )
    )
}

private func requireSendable<T: Sendable>(_: T) {}
