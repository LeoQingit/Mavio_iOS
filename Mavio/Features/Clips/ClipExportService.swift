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

    func saveToPhotos(videoURL: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: videoURL, options: nil)
            } completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: CocoaError(.fileWriteUnknown))
                }
            }
        }
    }
}
