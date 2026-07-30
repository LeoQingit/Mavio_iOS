import AVFoundation
import MavioVideoClipper
import Photos

enum ClipExportError: Error {
    case photosAccessDenied
    case insufficientStorage
}

struct ClipExportService: Sendable {
    func requestPhotoAccess() async throws {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let status = current == .notDetermined
            ? await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            : current
        guard status == .authorized || status == .limited else {
            throw ClipExportError.photosAccessDenied
        }
    }

    func export(
        sourceURL: URL,
        ranges: [CMTimeRange],
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let values = try sourceURL.resourceValues(forKeys: [
            .fileSizeKey,
            .volumeAvailableCapacityForImportantUsageKey
        ])
        if let size = values.fileSize,
           let available = values.volumeAvailableCapacityForImportantUsage,
           available < Int64(size) {
            throw ClipExportError.insufficientStorage
        }
        let result = try await TennisClipExporter().export(
            sourceURL: sourceURL,
            sourceRanges: ranges,
            destinationURL: destinationURL,
            progress: progress
        )
        return result.outputURL
    }

    func export(
        sourceURL: URL,
        ranges: [CMTimeRange],
        destinationURL: URL,
        progress: @escaping @Sendable (Double) async -> Void
    ) async throws -> URL {
        let values = try sourceURL.resourceValues(forKeys: [
            .fileSizeKey,
            .volumeAvailableCapacityForImportantUsageKey
        ])
        if let size = values.fileSize,
           let available = values.volumeAvailableCapacityForImportantUsage,
           available < Int64(size) {
            throw ClipExportError.insufficientStorage
        }

        let delivery = ExportProgressDelivery(progress: progress)
        do {
            let result = try await TennisClipExporter().export(
                sourceURL: sourceURL,
                sourceRanges: ranges,
                destinationURL: destinationURL,
                progress: { delivery.append($0) }
            )
            await delivery.finish()
            return result.outputURL
        } catch {
            await delivery.finish()
            throw error
        }
    }

    func saveToPhotos(videoURL: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: videoURL, options: nil)
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                    return
                }

                let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
                if status == .denied || status == .restricted {
                    continuation.resume(throwing: ClipExportError.photosAccessDenied)
                } else if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(throwing: CocoaError(.fileWriteUnknown))
                }
            }
        }
    }
}

final class ExportProgressDelivery: @unchecked Sendable {
    private let lock = NSLock()
    private let progress: @Sendable (Double) async -> Void
    private var tail: Task<Void, Never>?
    private var isClosed = false

    init(progress: @escaping @Sendable (Double) async -> Void) {
        self.progress = progress
    }

    func append(_ value: Double) {
        lock.withLock {
            guard !isClosed else { return }
            let previous = tail
            tail = Task { [progress] in
                await previous?.value
                await progress(value)
            }
        }
    }

    func finish() async {
        let task = lock.withLock { () -> Task<Void, Never>? in
            isClosed = true
            defer { tail = nil }
            return tail
        }
        await task?.value
    }
}
