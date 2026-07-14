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

    func testNativeValidatorRejectsMissingVideoTrackAndInvalidDuration() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = root.appendingPathComponent("empty.mov")
        try Data().write(to: empty)

        do {
            _ = try await AVFoundationVideoValidator().validate(empty)
            XCTFail("An empty file must not validate as video")
        } catch let error as VideoSourcePreparationError {
            XCTAssertTrue(error == .noVideoTrack || error == .invalidDuration)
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
