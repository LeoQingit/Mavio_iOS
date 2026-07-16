import AVFoundation
import CoreMedia
import Foundation
import XCTest
@testable import Mavio

final class RecordedSourcePreparationServiceTests: XCTestCase {
    func testPreparationWaitsForWriterFlushBeforeInspectingOutput() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(9))
        let inspector = RecordedSourceInspectionProbe(
            result: .success(inspection(videoEnd: 12, audioEnd: 10))
        )
        let service = RecordedSourcePreparationService(
            inspectSource: { url in try inspector.inspect(url) }
        )
        let task = Task {
            try await service.prepare(
                outputURL: output,
                finalizationHandle: finalization.handle
            )
        }

        await Task.yield()

        XCTAssertEqual(inspector.invocationCount, 0)
        XCTAssertFalse(finalization.handle.isCompleted)

        await finalization.succeed()
        let prepared = try await task.value

        XCTAssertEqual(inspector.invocationCount, 1)
        XCTAssertEqual(prepared.sourceURL, output)
    }

    func testCancelledPreparationWaitReleasesCallerWithoutCancellingFinalization() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        let inspector = RecordedSourceInspectionProbe(
            result: .success(inspection(videoEnd: 3, audioEnd: 3))
        )
        let completion = PreparationCancellationProbe()
        let service = RecordedSourcePreparationService(
            inspectSource: { url in try inspector.inspect(url) }
        )
        let preparation = Task {
            do {
                _ = try await service.prepare(
                    outputURL: output,
                    finalizationHandle: finalization.handle
                )
                XCTFail("Cancelled waiter must not prepare the pending file")
            } catch is CancellationError {
                await completion.complete()
            } catch {
                XCTFail("Expected cancellation, got \(error)")
            }
        }

        preparation.cancel()
        for _ in 0..<200 {
            if await completion.isCompleted { break }
            try await Task.sleep(for: .milliseconds(10))
        }

        let cancelledBeforeSettlement = await completion.isCompleted
        XCTAssertTrue(cancelledBeforeSettlement)
        XCTAssertEqual(inspector.invocationCount, 0)
        XCTAssertFalse(finalization.handle.isCompleted)

        await finalization.succeed()
        _ = try await finalization.handle.value()
        await preparation.value
    }

    func testPreparationUsesWriterAndTrackCommonEndWithoutCodecRevalidation() async throws {
        let output = try makeOutput(bytes: Data([1, 2, 3, 4]))
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let modificationDate = Date(timeIntervalSince1970: 4_000)
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(9))
        let service = RecordedSourcePreparationService(inspectSource: { _ in
            RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(12))],
                audioTimeRanges: [CMTimeRange(start: recordedTime(1), duration: recordedTime(9))],
                byteCount: 4,
                modificationDate: modificationDate
            )
        })

        await finalization.succeed()
        let prepared = try await service.prepare(
            outputURL: output,
            finalizationHandle: finalization.handle
        )

        XCTAssertEqual(prepared.duration, recordedTime(8))
        XCTAssertEqual(prepared.byteCount, 4)
        XCTAssertEqual(prepared.modificationDate, modificationDate)
        XCTAssertEqual(prepared.thumbnailTime, recordedTime(1))
    }

    func testPreparationRejectsMissingVideoAndAudioTracks() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }

        let cases: [(RecordedSourceInspection, RecordedSourcePreparationError)] = [
            (
                RecordedSourceInspection(
                    videoTimeRanges: [],
                    audioTimeRanges: [range(duration: 2)],
                    byteCount: 1,
                    modificationDate: Date()
                ),
                RecordedSourcePreparationError.noVideoTrack
            ),
            (
                RecordedSourceInspection(
                    videoTimeRanges: [range(duration: 2)],
                    audioTimeRanges: [],
                    byteCount: 1,
                    modificationDate: Date()
                ),
                RecordedSourcePreparationError.noAudioTrack
            )
        ]
        for (inspection, expected) in cases {
            let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(2))
            let service = RecordedSourcePreparationService(inspectSource: { _ in inspection })
            await finalization.succeed()

            await assertPreparationError(expected) {
                _ = try await service.prepare(
                    outputURL: output,
                    finalizationHandle: finalization.handle
                )
            }
        }
    }

    func testPreparationRejectsNilWriterCommonEndAndNonpositiveTrackIntersection() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }

        let noCommonEnd = RecordingFinalizationTestDriver(commonEnd: nil)
        let validInspector = RecordedSourceInspectionProbe(
            result: .success(inspection(videoEnd: 2, audioEnd: 2))
        )
        await noCommonEnd.succeed()
        await assertPreparationError(.invalidDuration) {
            _ = try await RecordedSourcePreparationService(
                inspectSource: { url in try validInspector.inspect(url) }
            ).prepare(outputURL: output, finalizationHandle: noCommonEnd.handle)
        }
        XCTAssertEqual(validInspector.invocationCount, 0)

        let noIntersection = RecordingFinalizationTestDriver(commonEnd: recordedTime(3))
        await noIntersection.succeed()
        await assertPreparationError(.invalidDuration) {
            _ = try await RecordedSourcePreparationService(inspectSource: { _ in
                RecordedSourceInspection(
                    videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(1))],
                    audioTimeRanges: [CMTimeRange(start: recordedTime(2), duration: recordedTime(1))],
                    byteCount: 1,
                    modificationDate: Date()
                )
            }).prepare(outputURL: output, finalizationHandle: noIntersection.handle)
        }
    }

    func testWriterFailureIsRecoverableAndDoesNotInspectPossiblyIncompleteOutput() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(2))
        let inspector = RecordedSourceInspectionProbe(
            result: .success(inspection(videoEnd: 2, audioEnd: 2))
        )
        let service = RecordedSourcePreparationService(
            inspectSource: { url in try inspector.inspect(url) }
        )

        await finalization.fail()

        await assertPreparationError(.writerFinalizationFailed) {
            _ = try await service.prepare(
                outputURL: output,
                finalizationHandle: finalization.handle
            )
        }
        XCTAssertEqual(inspector.invocationCount, 0)
        XCTAssertTrue(RecordedSourcePreparationError.writerFinalizationFailed.isRecoverable)
        XCTAssertFalse(RecordedSourcePreparationError.unreadableSource.isRecoverable)
    }

    func testInspectionFailureMapsToUnrecoverableCorruption() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(2))
        let service = RecordedSourcePreparationService(inspectSource: { _ in
            throw RecordedSourceInspectionFailure.unreadableSource
        })
        await finalization.succeed()

        await assertPreparationError(.unreadableSource) {
            _ = try await service.prepare(
                outputURL: output,
                finalizationHandle: finalization.handle
            )
        }
    }

    func testTransientInspectionAndMetadataFailuresRemainRecoverable() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }

        for service in [
            RecordedSourcePreparationService(inspectSource: { _ in
                throw RecordedSourceInspectionFailure.temporarilyUnavailable
            }),
            RecordedSourcePreparationService(inspectSource: { _ in
                throw CocoaError(.fileReadNoPermission)
            })
        ] {
            let finalization = RecordingFinalizationTestDriver(commonEnd: recordedTime(2))
            await finalization.succeed()

            await assertPreparationError(.inspectionUnavailable) {
                _ = try await service.prepare(
                    outputURL: output,
                    finalizationHandle: finalization.handle
                )
            }
        }
        XCTAssertTrue(RecordedSourcePreparationError.inspectionUnavailable.isRecoverable)
    }

    func testThumbnailTimeUsesZeroThroughOneSecondAndOneAfterward() {
        XCTAssertEqual(PreparedRecordedSource.thumbnailTime(for: .zero), .zero)
        XCTAssertEqual(PreparedRecordedSource.thumbnailTime(for: recordedTime(1)), .zero)
        XCTAssertEqual(
            PreparedRecordedSource.thumbnailTime(
                for: CMTime(value: 1_001, timescale: 1_000)
            ),
            recordedTime(1)
        )
    }

    func testColdRetryValidatesFinalizedFileWithoutWriterHandle() async throws {
        let output = try makeOutput(bytes: Data([1, 2, 3, 4]))
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let modificationDate = Date(timeIntervalSince1970: 5_000)
        let service = RecordedSourcePreparationService(inspectSource: { _ in
            RecordedSourceInspection(
                videoTimeRanges: [CMTimeRange(start: .zero, duration: recordedTime(8))],
                audioTimeRanges: [CMTimeRange(start: recordedTime(1), duration: recordedTime(6))],
                byteCount: 4,
                modificationDate: modificationDate
            )
        })

        let prepared = try await service.prepareFinalizedFile(outputURL: output)

        XCTAssertEqual(prepared.duration, recordedTime(6))
        XCTAssertEqual(prepared.byteCount, 4)
        XCTAssertEqual(prepared.modificationDate, modificationDate)
    }

    func testColdRetryRejectsInvalidFinalizedFileAsUnrecoverable() async throws {
        let output = try makeOutput()
        defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        let service = RecordedSourcePreparationService(inspectSource: { _ in
            RecordedSourceInspection(
                videoTimeRanges: [
                    CMTimeRange(start: .zero, duration: recordedTime(2))
                ],
                audioTimeRanges: [],
                byteCount: 3,
                modificationDate: Date()
            )
        })

        await assertPreparationError(.noAudioTrack) {
            _ = try await service.prepareFinalizedFile(outputURL: output)
        }
    }

    private func inspection(videoEnd: Double, audioEnd: Double) -> RecordedSourceInspection {
        RecordedSourceInspection(
            videoTimeRanges: [range(duration: videoEnd)],
            audioTimeRanges: [range(duration: audioEnd)],
            byteCount: 3,
            modificationDate: Date(timeIntervalSince1970: 3_000)
        )
    }

    private func range(duration: Double) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: recordedTime(duration))
    }

    private func makeOutput(bytes: Data = Data([1, 2, 3])) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let output = directory.appendingPathComponent("recording.mov")
        try bytes.write(to: output)
        return output
    }

    private func assertPreparationError(
        _ expected: RecordedSourcePreparationError,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch let error as RecordedSourcePreparationError {
            XCTAssertEqual(error, expected)
        } catch {
            XCTFail("Expected \(expected), got \(error)")
        }
    }
}

enum RecordedSourceInspectionTestError: Error {
    case corrupt
}

final class RecordedSourceInspectionProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storedInvocationCount = 0
    private let result: Result<RecordedSourceInspection, any Error>

    var invocationCount: Int {
        lock.withLock { storedInvocationCount }
    }

    init(result: Result<RecordedSourceInspection, any Error>) {
        self.result = result
    }

    func inspect(_ url: URL) throws -> RecordedSourceInspection {
        lock.withLock { storedInvocationCount += 1 }
        return try result.get()
    }
}

private actor PreparationCancellationProbe {
    private(set) var isCompleted = false

    func complete() {
        isCompleted = true
    }
}

final class RecordingFinalizationTestDriver: @unchecked Sendable {
    let handle: RecordingFinalizationHandle

    private let writer: RecordingWriter<Int>
    private let completionBox: RecordingFinalizationCompletionBox

    init(commonEnd: CMTime?, boundary: CMTime = recordedTime(20)) {
        let video = RecordingWriterInput<Int>(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        )
        let audio = RecordingWriterInput<Int>(
            isReadyForMoreMediaData: { true },
            append: { _ in true },
            markAsFinished: {}
        )
        let completionBox = RecordingFinalizationCompletionBox()
        self.completionBox = completionBox
        writer = RecordingWriter(
            videoInput: video,
            audioInput: audio,
            assetWriter: RecordingAssetWriterAdapter(
                startSession: { _ in },
                endSession: { _ in },
                finishWriting: { completion in
                    completionBox.store(completion)
                }
            )
        )
        if let commonEnd {
            _ = writer.appendVideo(testSample(source: .zero, duration: commonEnd))
            _ = writer.appendAudio(testSample(source: .zero, duration: commonEnd))
        }
        handle = writer.requestStop(boundary: boundary)
        writer.completeAcceptedVideoFlush()
    }

    func succeed() async {
        await complete(.success(()))
    }

    func fail() async {
        await complete(.failure(.writerFailed))
    }

    private func complete(
        _ result: Result<Void, RecordingWriterFinalizationError>
    ) async {
        while !completionBox.hasCompletion {
            await Task.yield()
        }
        completionBox.complete(result)
    }
}

private final class RecordingFinalizationCompletionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var completion: (@Sendable (Result<Void, RecordingWriterFinalizationError>) -> Void)?

    var hasCompletion: Bool {
        lock.withLock { completion != nil }
    }

    func store(
        _ completion: @escaping @Sendable (
            Result<Void, RecordingWriterFinalizationError>
        ) -> Void
    ) {
        lock.withLock { self.completion = completion }
    }

    func complete(_ result: Result<Void, RecordingWriterFinalizationError>) {
        lock.withLock { completion }?(result)
    }
}

func recordedTime(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 600)
}

private func testSample(
    source: CMTime,
    duration: CMTime
) -> RecordingWriterSample<Int> {
    RecordingWriterSample(
        payload: 1,
        sourceTime: source,
        duration: duration,
        capturedHostTime: source
    )
}
