import AVFoundation
import Foundation
import XCTest
@testable import Mavio

final class VideoSourcePreparationServiceTests: XCTestCase {
    func testCopyProgressUsesZeroThroughNineteenAndValidationSuccessEmitsTwenty() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = PreparationEventRecorder()
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(progressValues: [0, 0.5, 1]),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        let prepared = try await service.prepare(
            assetIdentifier: "asset",
            temporaryDirectory: root,
            progress: { await recorder.append($0) }
        )

        let events = await recorder.values
        XCTAssertEqual(
            events,
            [
                .downloading(nil),
                .preparing(0),
                .preparing(0.095),
                .preparing(0.19),
                .preparing(0.20)
            ]
        )
        XCTAssertEqual(prepared.temporaryURL.deletingLastPathComponent().path, root.path)
    }

    func testTransferWithoutFinalFractionAdvancesToNineteenBeforeValidation() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let recorder = PreparationEventRecorder()
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(progressValues: [nil, 0.5]),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        _ = try await service.prepare(
            assetIdentifier: "asset",
            temporaryDirectory: root,
            progress: { await recorder.append($0) }
        )

        let events = await recorder.values
        XCTAssertEqual(
            events,
            [
                .downloading(nil),
                .downloading(nil),
                .preparing(0.095),
                .preparing(0.19),
                .preparing(0.20)
            ]
        )
    }

    func testValidationFailureDeletesOnlyAttemptArtifacts() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let existing = root.appendingPathComponent("existing.txt")
        try Data("keep".utf8).write(to: existing)
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(progressValues: [1]),
            validator: PreparationVideoValidator(result: .failure(.noVideoTrack))
        )

        await assertThrows(.noVideoTrack) {
            _ = try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["existing.txt"])
    }

    func testSourceUnavailableMapsToAssetUnavailableAndCleansAttempt() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(error: PhotoLibraryVideoServiceError.assetNotFound),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        await assertThrows(.assetUnavailable) {
            _ = try await service.prepare(
                assetIdentifier: "missing",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testMissingVideoResourceMapsToAssetUnavailable() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(error: PhotoLibraryVideoServiceError.videoResourceNotFound),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        await assertThrows(.assetUnavailable) {
            _ = try await service.prepare(
                assetIdentifier: "missing-resource",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }
    }

    func testUnexpectedSourceErrorIsPreservedExactly() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(error: PreparationUnexpectedError.expected),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        do {
            _ = try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
            XCTFail("Unexpected source errors must be preserved")
        } catch let error as PreparationUnexpectedError {
            XCTAssertEqual(error, .expected)
        } catch {
            XCTFail("Expected PreparationUnexpectedError, got \(error)")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testOutOfSpaceMapsToInsufficientStorage() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(error: CocoaError(.fileWriteOutOfSpace)),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        await assertThrows(.insufficientStorage) {
            _ = try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }
    }

    func testNestedOutOfSpaceMapsToInsufficientStorage() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = NSError(
            domain: NSCocoaErrorDomain,
            code: CocoaError.Code.fileWriteUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: CocoaError(.fileWriteOutOfSpace)]
        )
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(error: nested),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )

        await assertThrows(.insufficientStorage) {
            _ = try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }
    }

    func testCancellationRemainsCancellationAndCleansAttempt() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = CancellingPreparationPhotoSource()
        let service = VideoSourcePreparationService(
            source: source,
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )
        let task = Task {
            try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }
        await source.waitUntilStarted()

        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Cancellation must fail preparation")
        } catch is CancellationError {
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testCancellationAfterValidatorReturnsCleansAttempt() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let validator = GatedPreparationVideoValidator(result: validatedSource())
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(progressValues: [1]),
            validator: validator
        )
        let task = Task {
            try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { _ in }
            )
        }
        await validator.waitUntilStarted()

        task.cancel()
        await validator.release()

        await assertCancellation(task)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testCancellationAfterFinalProgressCallbackCleansAttempt() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = FinalProgressGate()
        let service = VideoSourcePreparationService(
            source: PreparationPhotoSource(progressValues: [1]),
            validator: PreparationVideoValidator(result: .success(validatedSource()))
        )
        let task = Task {
            try await service.prepare(
                assetIdentifier: "asset",
                temporaryDirectory: root,
                progress: { event in await gate.receive(event) }
            )
        }
        await gate.waitUntilBlocked()

        task.cancel()
        await gate.release()

        await assertCancellation(task)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testNativeValidatorPreservesTrackLoadCancellation() async {
        let validator = AVFoundationVideoValidator(
            videoTrackLoader: { _ in throw CancellationError() },
            durationLoader: { _ in .zero }
        )

        await assertValidatorCancellation(validator)
    }

    func testNativeValidatorPreservesDurationLoadCancellation() async {
        let validator = AVFoundationVideoValidator(
            videoTrackLoader: { _ in true },
            durationLoader: { _ in throw CancellationError() }
        )

        await assertValidatorCancellation(validator)
    }

    func testNativeValidatorRejectsMalformedInputAsMissingVideoTrack() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = root.appendingPathComponent("empty.mov")
        try Data().write(to: empty)

        do {
            _ = try await AVFoundationVideoValidator().validate(empty)
            XCTFail("An empty file must not validate as video")
        } catch let error as VideoSourcePreparationError {
            XCTAssertEqual(error, .noVideoTrack)
        }
    }

    private func validatedSource() -> PreparedVideoSource {
        PreparedVideoSource(
            temporaryURL: URL(fileURLWithPath: "/unused.mov"),
            duration: CMTime(seconds: 12, preferredTimescale: 600),
            byteCount: 3,
            modificationDate: Date(timeIntervalSince1970: 1_000)
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func assertThrows(
        _ expected: VideoSourcePreparationError,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)")
        } catch let error as VideoSourcePreparationError {
            XCTAssertEqual(error, expected)
        } catch {
            XCTFail("Expected \(expected), got \(error)")
        }
    }

    private func assertCancellation(
        _ task: Task<PreparedVideoSource, any Error>
    ) async {
        do {
            _ = try await task.value
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }
    }

    private func assertValidatorCancellation(_ validator: AVFoundationVideoValidator) async {
        do {
            _ = try await validator.validate(URL(fileURLWithPath: "/unused.mov"))
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }
    }
}

private enum PreparationUnexpectedError: Error, Equatable {
    case expected
}

private actor PreparationEventRecorder {
    private(set) var values: [VideoSourcePreparationEvent] = []

    func append(_ value: VideoSourcePreparationEvent) {
        values.append(value)
    }
}

private struct PreparationPhotoSource: PhotoLibraryVideoServing {
    let progressValues: [Double?]
    let error: (any Error)?

    init(progressValues: [Double?] = [], error: (any Error)? = nil) {
        self.progressValues = progressValues
        self.error = error
    }

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        try Data([0, 1, 2]).write(to: destinationURL)
        for value in progressValues {
            await progress(value)
        }
        if let error { throw error }
    }
}

private actor CancellingPreparationPhotoSource: PhotoLibraryVideoServing {
    private var started = false
    private var waiter: CheckedContinuation<Void, Never>?

    func authorization() async -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }
    func videos() async throws -> [PhotoLibraryVideo] { [] }
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? { nil }
    func availability(identifier: String) async -> PhotoLibraryAvailability { .local }
    nonisolated func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        try Data([0, 1, 2]).write(to: destinationURL)
        started = true
        waiter?.resume()
        waiter = nil
        while !Task.isCancelled {
            await Task.yield()
        }
        throw CancellationError()
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { waiter = $0 }
    }
}

private struct PreparationVideoValidator: VideoValidating {
    let result: Result<PreparedVideoSource, VideoSourcePreparationError>

    func validate(_ url: URL) async throws -> PreparedVideoSource {
        var value = try result.get()
        value = PreparedVideoSource(
            temporaryURL: url,
            duration: value.duration,
            byteCount: value.byteCount,
            modificationDate: value.modificationDate
        )
        return value
    }
}

private actor GatedPreparationVideoValidator: VideoValidating {
    private let result: PreparedVideoSource
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    init(result: PreparedVideoSource) {
        self.result = result
    }

    func validate(_ url: URL) async throws -> PreparedVideoSource {
        started = true
        startWaiter?.resume()
        startWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        return PreparedVideoSource(
            temporaryURL: url,
            duration: result.duration,
            byteCount: result.byteCount,
            modificationDate: result.modificationDate
        )
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private actor FinalProgressGate {
    private var blocked = false
    private var blockedWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func receive(_ event: VideoSourcePreparationEvent) async {
        guard event == .preparing(0.20) else { return }
        blocked = true
        blockedWaiter?.resume()
        blockedWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilBlocked() async {
        if blocked { return }
        await withCheckedContinuation { blockedWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}
