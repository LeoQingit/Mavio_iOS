import AVFoundation
import Foundation

enum VideoSourcePreparationEvent: Equatable, Sendable {
    case downloading(Double?)
    case preparing(Double)
}

enum VideoSourcePreparationError: Error, Equatable {
    case assetUnavailable, insufficientStorage, noVideoTrack, invalidDuration
}

struct PreparedVideoSource: Sendable {
    let temporaryURL: URL
    let duration: CMTime
    let byteCount: Int64
    let modificationDate: Date
}

protocol VideoValidating: Sendable {
    func validate(_ url: URL) async throws -> PreparedVideoSource
}

struct AVFoundationVideoValidator: VideoValidating {
    func validate(_ url: URL) async throws -> PreparedVideoSource {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        do {
            tracks = try await asset.loadTracks(withMediaType: .video)
        } catch {
            throw VideoSourcePreparationError.noVideoTrack
        }
        guard !tracks.isEmpty else {
            throw VideoSourcePreparationError.noVideoTrack
        }

        let duration: CMTime
        do {
            duration = try await asset.load(.duration)
        } catch {
            throw VideoSourcePreparationError.invalidDuration
        }
        guard duration.isValid,
              !duration.isIndefinite,
              duration.seconds.isFinite,
              duration.seconds > 0 else {
            throw VideoSourcePreparationError.invalidDuration
        }

        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return PreparedVideoSource(
            temporaryURL: url,
            duration: duration,
            byteCount: Int64(values.fileSize ?? 0),
            modificationDate: values.contentModificationDate ?? Date()
        )
    }
}

struct VideoSourcePreparationService: Sendable {
    let source: any PhotoLibraryVideoServing
    let validator: any VideoValidating

    func prepare(
        assetIdentifier: String,
        temporaryDirectory: URL,
        progress: @escaping @Sendable (VideoSourcePreparationEvent) async -> Void
    ) async throws -> PreparedVideoSource {
        let attemptID = UUID().uuidString.lowercased()
        let attemptURL = temporaryDirectory.appendingPathComponent(
            "source-preparation-\(attemptID).mov"
        )
        var succeeded = false
        defer {
            if !succeeded {
                Self.removeAttemptArtifacts(in: temporaryDirectory, attemptID: attemptID)
            }
        }

        do {
            try FileManager.default.createDirectory(
                at: temporaryDirectory,
                withIntermediateDirectories: true
            )
        } catch {
            if Self.isCapacityError(error) {
                throw VideoSourcePreparationError.insufficientStorage
            }
            throw error
        }

        let reporter = VideoSourcePreparationProgressReporter(progress: progress)
        await progress(.downloading(nil))
        do {
            try await source.writeAssetData(
                identifier: assetIdentifier,
                destinationURL: attemptURL,
                networkAccessAllowed: true,
                progress: { value in
                    await reporter.reportSourceProgress(value)
                }
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Self.isCapacityError(error) {
                throw VideoSourcePreparationError.insufficientStorage
            }
            throw VideoSourcePreparationError.assetUnavailable
        }

        try Task.checkCancellation()
        await reporter.finishTransfer()
        let prepared = try await validator.validate(attemptURL)
        try Task.checkCancellation()
        await progress(.preparing(0.20))
        succeeded = true
        return PreparedVideoSource(
            temporaryURL: attemptURL,
            duration: prepared.duration,
            byteCount: prepared.byteCount,
            modificationDate: prepared.modificationDate
        )
    }

    private static func removeAttemptArtifacts(in directory: URL, attemptID: String) {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return }
        for entry in entries where entry.lastPathComponent.contains(attemptID) {
            try? FileManager.default.removeItem(at: entry)
        }
    }

    private static func isCapacityError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == CocoaError.Code.fileWriteOutOfSpace.rawValue {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain,
           nsError.code == Int(ENOSPC) || nsError.code == Int(EDQUOT) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? any Error {
            return isCapacityError(underlying)
        }
        return false
    }
}

private actor VideoSourcePreparationProgressReporter {
    private let progress: @Sendable (VideoSourcePreparationEvent) async -> Void
    private var lastPreparingFraction: Double?

    init(progress: @escaping @Sendable (VideoSourcePreparationEvent) async -> Void) {
        self.progress = progress
    }

    func reportSourceProgress(_ value: Double?) async {
        guard let value else {
            await progress(.downloading(nil))
            return
        }
        let mapped = min(max(value, 0), 1) * 0.19
        lastPreparingFraction = mapped
        await progress(.preparing(mapped))
    }

    func finishTransfer() async {
        guard lastPreparingFraction != 0.19 else { return }
        lastPreparingFraction = 0.19
        await progress(.preparing(0.19))
    }
}
