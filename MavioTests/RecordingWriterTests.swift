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

    func testPipelineAppendOperationsRecheckClosedAdmissionForVideoAndAudio() {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>()
        let writer = makeWriter(video: video, audio: audio)

        XCTAssertEqual(
            writer.appendVideoRespectingAdmission(sample(1, source: 1, host: 9.9)),
            .appended
        )
        XCTAssertEqual(
            writer.appendAudioRespectingAdmission(sample(2, source: 1, host: 9.9)),
            .appended
        )
        writer.closeAdmission(at: writerTime(10))

        XCTAssertEqual(
            writer.appendVideoRespectingAdmission(sample(3, source: 2, host: 10)),
            .appended
        )
        XCTAssertEqual(
            writer.appendAudioRespectingAdmission(sample(4, source: 2, host: 10)),
            .appended
        )
        XCTAssertEqual(
            writer.appendVideoRespectingAdmission(sample(5, source: 3, host: 10.001)),
            .rejected
        )
        XCTAssertEqual(
            writer.appendAudioRespectingAdmission(sample(6, source: 3, host: 10.001)),
            .rejected
        )
        XCTAssertEqual(video.appended, [1, 3])
        XCTAssertEqual(audio.appended, [2, 4])
    }

    func testClosingAdmissionDropsBufferedPostBoundaryAudioAndDrainsAcceptedAudio() async throws {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>(isReady: false)
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        _ = writer.appendVideoRespectingAdmission(
            sample(1, source: 1, host: 9, duration: 0.25)
        )
        XCTAssertEqual(
            writer.appendAudioRespectingAdmission(
                sample(2, source: 1, host: 9, duration: 0.1)
            ),
            .buffered
        )
        XCTAssertEqual(
            writer.appendAudioRespectingAdmission(
                sample(3, source: 1.1, host: 11, duration: 0.1)
            ),
            .buffered
        )

        writer.closeAdmission(at: writerTime(10))
        let handle = writer.requestStop(boundary: writerTime(10))
        writer.completeAcceptedVideoFlush()
        audio.isReady = true
        await finalizer.waitUntilStarted()

        XCTAssertEqual(audio.appended, [2])
        finalizer.completeSuccessfully()
        _ = try await handle.value()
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

    func testAudioDrainRechecksReadinessAndRetainsNewSampleInFIFO() {
        let audio = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(audio: audio)
        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)
        XCTAssertEqual(writer.appendAudio(sample(2, source: 1.1, host: 1.1)), .buffered)
        audio.onAppend { _, count in
            if count == 1 { audio.isReady = false }
        }

        audio.isReady = true
        XCTAssertEqual(
            writer.appendAudio(sample(3, source: 1.2, host: 1.2)),
            .buffered
        )
        XCTAssertEqual(audio.appended, [1])

        audio.onAppend(nil)
        audio.isReady = true
        XCTAssertEqual(writer.flushAudioBuffer(), .appended)
        XCTAssertEqual(audio.appended, [1, 2, 3])
    }

    func testAudioReadinessRegistersOnceAcrossBackpressureCycles() async {
        let audio = WriterInputFake<Int>(isReady: false)
        let writer = makeWriter(audio: audio)
        let firstDrain = expectation(description: "first audio cycle drained")
        let secondDrain = expectation(description: "second audio cycle drained")
        audio.onAppend { _, count in
            if count == 1 { firstDrain.fulfill() }
            if count == 2 { secondDrain.fulfill() }
        }

        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)
        XCTAssertEqual(audio.whenReadyRegistrationCount, 1)
        audio.isReady = true
        await fulfillment(of: [firstDrain], timeout: 1)
        XCTAssertEqual(audio.appended, [1])

        audio.isReady = false
        XCTAssertEqual(writer.appendAudio(sample(2, source: 1.1, host: 1.1)), .buffered)
        XCTAssertEqual(audio.whenReadyRegistrationCount, 1)
        audio.isReady = true
        await fulfillment(of: [secondDrain], timeout: 1)
        XCTAssertEqual(audio.appended, [1, 2])
        XCTAssertEqual(audio.whenReadyRegistrationCount, 1)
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

    func testEveryTerminalReasonMapsAndRetainsItsOutcomeIntents() {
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
            XCTAssertEqual(
                RecordingTerminalEvent(reason: expected.reason),
                expected,
                "Expected direct mapping for \(expected.reason)"
            )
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
        XCTAssertEqual(settings.videoOutputSettings[AVVideoCodecKey] as? AVVideoCodecType, .hevc)
        XCTAssertEqual(compression[AVVideoAllowFrameReorderingKey] as? Bool, true)
        XCTAssertEqual(compression[AVVideoMaxKeyFrameIntervalDurationKey] as? Int, 1)
        XCTAssertEqual(settings.audioOutputSettings[AVSampleRateKey] as? Double, 48_000)
    }

    func testAVFoundationWriterDoesNotSetMediaTimeScaleOnAudioInput() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let sourceURL = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/Features/Recording/RecordingWriter.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertFalse(source.contains("audioInput.mediaTimeScale"))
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

    func testRequestStopWaitsForDelayedAcceptedVideoBeforeFinalization() async throws {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>()
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        writer.beginSession(atSourceTime: writerTime(0.75))
        _ = writer.appendVideo(sample(1, source: 1, host: 1, duration: 0.2))
        _ = writer.appendAudio(sample(2, source: 1, host: 1, duration: 1))

        let handle = writer.requestStop(boundary: writerTime(10))
        requireSendable(handle)

        XCTAssertEqual(writer.appendVideo(sample(3, source: 2, host: 2)), .rejected)
        XCTAssertEqual(video.markAsFinishedCount, 0)
        XCTAssertEqual(audio.markAsFinishedCount, 0)
        XCTAssertFalse(finalizer.hasStarted)
        XCTAssertEqual(
            writer.flushAcceptedVideo(sample(4, source: 1.4, host: 10, duration: 0.2)),
            .appended
        )
        XCTAssertFalse(finalizer.hasStarted)
        XCTAssertFalse(handle.isCompleted)

        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()
        XCTAssertEqual(finalizer.startSessionTime, writerTime(0.75))
        XCTAssertEqual(finalizer.endSessionTime, writerTime(1.6))
        XCTAssertEqual(video.markAsFinishedCount, 1)
        XCTAssertEqual(audio.markAsFinishedCount, 1)
        XCTAssertFalse(handle.isCompleted)

        finalizer.completeSuccessfully()
        let outcome = try await handle.value()
        XCTAssertEqual(outcome.boundary, writerTime(10))
        XCTAssertEqual(outcome.commonEndTime, writerTime(1.6))
        XCTAssertTrue(handle.isCompleted)
    }

    func testRequestStopClampsCommonEndAndEndSessionToMaximumSourceTime() async throws {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>()
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        _ = writer.appendVideo(sample(1, source: 1, host: 1, duration: 4))
        _ = writer.appendAudio(sample(2, source: 1, host: 1, duration: 4))

        let handle = writer.requestStop(
            boundary: writerTime(10),
            maximumSourceTime: writerTime(2)
        )
        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()

        XCTAssertEqual(finalizer.endSessionTime, writerTime(2))
        finalizer.completeSuccessfully()
        let outcome = try await handle.value()
        XCTAssertEqual(outcome.commonEndTime, writerTime(2))
    }

    func testConcurrentRequestStopCallsShareOneFinalization() async throws {
        let video = WriterInputFake<Int>()
        let audio = WriterInputFake<Int>()
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        _ = writer.appendVideo(sample(1, source: 1, host: 1, duration: 0.5))
        _ = writer.appendAudio(sample(2, source: 1, host: 1, duration: 0.5))

        let handles = await withTaskGroup(
            of: RecordingFinalizationHandle.self,
            returning: [RecordingFinalizationHandle].self
        ) { group in
            group.addTask { writer.requestStop(boundary: writerTime(10)) }
            group.addTask { writer.requestStop(boundary: writerTime(20)) }
            var handles: [RecordingFinalizationHandle] = []
            for await handle in group { handles.append(handle) }
            return handles
        }

        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()
        XCTAssertEqual(finalizer.finishWritingCallCount, 1)
        XCTAssertEqual(video.markAsFinishedCount, 1)
        XCTAssertEqual(audio.markAsFinishedCount, 1)

        finalizer.completeSuccessfully()
        let first = try await handles[0].value()
        let second = try await handles[1].value()
        XCTAssertEqual(first, second)
        XCTAssertTrue([writerTime(10), writerTime(20)].contains(first.boundary))
    }

    func testTerminalFailureBeforeStopFailsFinalizationImmediately() async {
        let cases: [
            (
                failure: RecordingWriterFailure,
                make: () -> (
                    writer: RecordingWriter<Int>,
                    finalizer: RecordingAssetWriterFake,
                    result: RecordingWriterAppendResult
                )
            )
        ] = [
            (.videoAppendFailed, {
                let finalizer = RecordingAssetWriterFake()
                let writer = RecordingWriter(
                    videoInput: WriterInputFake<Int>(appendResult: false).adapter,
                    audioInput: WriterInputFake<Int>().adapter,
                    assetWriter: finalizer.adapter
                )
                return (
                    writer,
                    finalizer,
                    writer.appendVideo(sample(1, source: 1, host: 1))
                )
            }),
            (.audioAppendFailed, {
                let finalizer = RecordingAssetWriterFake()
                let writer = RecordingWriter(
                    videoInput: WriterInputFake<Int>().adapter,
                    audioInput: WriterInputFake<Int>(appendResult: false).adapter,
                    assetWriter: finalizer.adapter
                )
                return (
                    writer,
                    finalizer,
                    writer.appendAudio(sample(1, source: 1, host: 1))
                )
            }),
            (.audioBufferOverflow, {
                let audio = WriterInputFake<Int>(isReady: false)
                let finalizer = RecordingAssetWriterFake()
                let writer = RecordingWriter(
                    videoInput: WriterInputFake<Int>().adapter,
                    audioInput: audio.adapter,
                    assetWriter: finalizer.adapter
                )
                _ = writer.appendAudio(sample(1, source: 1, host: 1, duration: 0.02))
                return (
                    writer,
                    finalizer,
                    writer.appendAudio(sample(2, source: 1.481, host: 1.481, duration: 0.02))
                )
            })
        ]

        for testCase in cases {
            let value = testCase.make()
            XCTAssertEqual(value.result, .terminal(testCase.failure))
            let handle = value.writer.requestStop(boundary: writerTime(30))

            do {
                _ = try await handle.value()
                XCTFail("Expected \(testCase.failure) to fail finalization")
            } catch {
                XCTAssertEqual(error as? RecordingWriterFinalizationError, .writerFailed)
            }
            XCTAssertFalse(value.finalizer.hasStarted)
        }
    }

    func testFinalizationHandleRetainsRecoverableWriterFailure() async {
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: WriterInputFake<Int>().adapter,
            assetWriter: finalizer.adapter
        )

        let handle = writer.requestStop(boundary: writerTime(20))
        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()
        finalizer.fail()

        do {
            _ = try await handle.value()
            XCTFail("Expected writer failure")
        } catch {
            XCTAssertEqual(error as? RecordingWriterFinalizationError, .writerFailed)
        }
    }

    func testDuplicateFinishCallbacksRetainFirstResult() async throws {
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: WriterInputFake<Int>().adapter,
            assetWriter: finalizer.adapter
        )
        let handle = writer.requestStop(boundary: writerTime(25))
        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()

        finalizer.completeSuccessfully()
        await Task.detached { finalizer.fail() }.value

        let outcome = try await handle.value()
        XCTAssertEqual(outcome.boundary, writerTime(25))
        XCTAssertEqual(finalizer.finishWritingCallCount, 1)
        XCTAssertTrue(handle.isCompleted)
    }

    func testPendingBufferedAudioFinalizationFailsWhenAssetWriterFailsAsynchronously() async {
        let audio = WriterInputFake<Int>(isReady: false)
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)
        let handle = writer.requestStop(boundary: writerTime(25))
        writer.completeAcceptedVideoFlush()

        XCTAssertFalse(handle.isCompleted)
        XCTAssertFalse(finalizer.hasStarted)
        await Task.detached { finalizer.reportTerminalFailure() }.value

        do {
            _ = try await handle.value()
            XCTFail("Expected asynchronous writer failure")
        } catch {
            XCTAssertEqual(error as? RecordingWriterFinalizationError, .writerFailed)
        }
        XCTAssertTrue(handle.isCompleted)
        XCTAssertFalse(finalizer.hasStarted)
        XCTAssertEqual(audio.markAsFinishedCount, 0)
    }

    func testLateDuplicateTerminalStatusCannotOverrideCompletedFinalization() async throws {
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: WriterInputFake<Int>().adapter,
            assetWriter: finalizer.adapter
        )
        let handle = writer.requestStop(boundary: writerTime(25))
        writer.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()
        finalizer.completeSuccessfully()
        let outcome = try await handle.value()

        await Task.detached {
            finalizer.reportTerminalFailure()
            finalizer.reportTerminalFailure()
        }.value
        _ = writer.commonEndTime

        let retainedOutcome = try await handle.value()
        XCTAssertEqual(retainedOutcome, outcome)
        XCTAssertTrue(handle.isCompleted)
        XCTAssertEqual(finalizer.finishWritingCallCount, 1)
    }

    func testFinalizationHandleRetainsWriterOnlyUntilCompletion() async throws {
        let finalizer = RecordingAssetWriterFake()
        var writer: RecordingWriter<Int>? = RecordingWriter(
            videoInput: WriterInputFake<Int>().adapter,
            audioInput: WriterInputFake<Int>().adapter,
            assetWriter: finalizer.adapter
        )
        let retainedWriter = WeakBox(writer)
        let handle = try XCTUnwrap(writer).requestStop(boundary: writerTime(26))
        writer?.completeAcceptedVideoFlush()
        await finalizer.waitUntilStarted()

        writer = nil
        guard retainedWriter.value != nil else {
            XCTFail("Finalization handle released the writer before finishWriting completed")
            return
        }

        finalizer.completeSuccessfully()
        _ = try await handle.value()
        XCTAssertNil(retainedWriter.value)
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
        writer.completeAcceptedVideoFlush()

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

    func testReadinessCallbackRacingStopDrainsBeforeInputsFinish() async throws {
        let audio = WriterInputFake<Int>(isReady: false)
        let video = WriterInputFake<Int>()
        let finalizer = RecordingAssetWriterFake()
        let writer = RecordingWriter(
            videoInput: video.adapter,
            audioInput: audio.adapter,
            assetWriter: finalizer.adapter
        )
        XCTAssertEqual(writer.appendAudio(sample(1, source: 1, host: 1)), .buffered)
        let handle = writer.requestStop(boundary: writerTime(40))

        await withTaskGroup(of: Void.self) { group in
            group.addTask { writer.completeAcceptedVideoFlush() }
            group.addTask { audio.isReady = true }
            await group.waitForAll()
        }

        await finalizer.waitUntilStarted()
        XCTAssertEqual(audio.appended, [1])
        XCTAssertEqual(audio.markAsFinishedCount, 1)
        XCTAssertEqual(video.markAsFinishedCount, 1)
        XCTAssertEqual(finalizer.finishWritingCallCount, 1)
        XCTAssertEqual(
            writer.flushAcceptedVideo(sample(2, source: 2, host: 39)),
            .rejected
        )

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

private final class WriterInputFake<Sample>: @unchecked Sendable {
    private let lock = NSLock()
    private var storedIsReady: Bool
    private var storedAppendResult: Bool
    private var storedAppended: [Sample] = []
    private var storedMarkAsFinishedCount = 0
    private var storedWhenReadyRegistrationCount = 0
    private var readinessCallbacks: [@Sendable () -> Void] = []
    private var appendHook: ((Sample, Int) -> Void)?

    var isReady: Bool {
        get { lock.withLock { storedIsReady } }
        set {
            let callbacks = lock.withLock { () -> [@Sendable () -> Void] in
                storedIsReady = newValue
                guard newValue else { return [] }
                return readinessCallbacks
            }
            callbacks.forEach { $0() }
        }
    }

    var appendResult: Bool {
        get { lock.withLock { storedAppendResult } }
        set { lock.withLock { storedAppendResult = newValue } }
    }

    var appended: [Sample] {
        lock.withLock { storedAppended }
    }

    var markAsFinishedCount: Int {
        lock.withLock { storedMarkAsFinishedCount }
    }

    var whenReadyRegistrationCount: Int {
        lock.withLock { storedWhenReadyRegistrationCount }
    }

    init(isReady: Bool = true, appendResult: Bool = true) {
        storedIsReady = isReady
        storedAppendResult = appendResult
    }

    func onAppend(_ hook: ((Sample, Int) -> Void)?) {
        lock.withLock { appendHook = hook }
    }

    var adapter: RecordingWriterInput<Sample> {
        RecordingWriterInput(
            isReadyForMoreMediaData: { self.isReady },
            append: { sample in
                let (result, hook, count) = self.lock.withLock {
                    self.storedAppended.append(sample)
                    return (
                        self.storedAppendResult,
                        self.appendHook,
                        self.storedAppended.count
                    )
                }
                hook?(sample, count)
                return result
            },
            markAsFinished: {
                self.lock.withLock { self.storedMarkAsFinishedCount += 1 }
            },
            whenReady: { callback in
                let callNow = self.lock.withLock {
                    self.storedWhenReadyRegistrationCount += 1
                    self.readinessCallbacks.append(callback)
                    return self.storedIsReady
                }
                if callNow { callback() }
            }
        )
    }
}

private final class RecordingAssetWriterFake: @unchecked Sendable {
    private let lock = NSLock()
    private let startedStream: AsyncStream<Void>
    private let startedContinuation: AsyncStream<Void>.Continuation
    private var completion: (@Sendable (Result<Void, RecordingWriterFinalizationError>) -> Void)?
    private var terminalStatusCallback: (@Sendable () -> Void)?
    private var storedStartSessionTime: CMTime?
    private var storedEndSessionTime: CMTime?
    private var storedFinishWritingCallCount = 0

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
                lock.withLock {
                    self.completion = completion
                    storedFinishWritingCallCount += 1
                }
                startedContinuation.yield()
            },
            whenFailedOrCancelled: { [self] callback in
                lock.withLock { terminalStatusCallback = callback }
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

    var finishWritingCallCount: Int {
        lock.withLock { storedFinishWritingCallCount }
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

    func reportTerminalFailure() {
        let callback = lock.withLock { terminalStatusCallback }
        callback?()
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

private final class WeakBox<Value: AnyObject> {
    weak var value: Value?

    init(_ value: Value?) {
        self.value = value
    }
}
