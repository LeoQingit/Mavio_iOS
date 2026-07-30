import AVFoundation
import CoreMedia
import Foundation
import MavioTennisCore

public struct VideoExportResult: Sendable {
    public let outputURL: URL
    public let duration: CMTime

    public init(outputURL: URL, duration: CMTime) {
        self.outputURL = outputURL
        self.duration = duration
    }
}

public struct VideoCompositionExporter: Sendable {
    public init() {}

    public func export(
        sourceURL: URL,
        keepRanges: [CMTimeRange],
        outputURL: URL
    ) async throws -> VideoExportResult {
        try await export(
            sourceURL: sourceURL,
            keepRanges: keepRanges,
            outputURL: outputURL,
            progress: { _ in }
        )
    }

    public func export(
        sourceURL: URL,
        keepRanges: [CMTimeRange],
        outputURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> VideoExportResult {
        let asset = AVURLAsset(url: sourceURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)

        guard let sourceVideoTrack = videoTracks.first else {
            throw TennisAnalysisError.noVideoTrack
        }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw TennisAnalysisError.exportFailed("Unable to create video composition track.")
        }
        videoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)

        let audioTrack = audioTracks.first.flatMap { _ in
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        }

        var cursor = CMTime.zero
        for range in keepRanges where range.mavioIsPositive {
            try videoTrack.insertTimeRange(range, of: sourceVideoTrack, at: cursor)
            if let sourceAudioTrack = audioTracks.first, let audioTrack {
                try audioTrack.insertTimeRange(range, of: sourceAudioTrack, at: cursor)
            }
            cursor = CMTimeAdd(cursor, range.duration)
        }

        let passthroughURL = Self.passthroughOutputURL(
            sourceURL: sourceURL,
            requestedOutputURL: outputURL
        )
        if let passthroughFileType = Self.fileType(forPathExtension: passthroughURL.pathExtension),
           let passthroughResult = try await export(
            composition: composition,
            presetName: AVAssetExportPresetPassthrough,
            outputURL: passthroughURL,
            outputFileType: passthroughFileType,
            duration: cursor,
            allowFailureFallback: true,
            progress: progress
           ) {
            return passthroughResult
        }

        let fallbackFileType = Self.preferredFallbackFileType(for: composition)
        let fallbackURL = Self.outputURL(
            requestedOutputURL: outputURL,
            fileExtension: Self.pathExtension(for: fallbackFileType)
        )

        guard let fallbackResult = try await export(
            composition: composition,
            presetName: AVAssetExportPresetHighestQuality,
            outputURL: fallbackURL,
            outputFileType: fallbackFileType,
            duration: cursor,
            allowFailureFallback: false,
            progress: progress
        ) else {
            throw TennisAnalysisError.exportFailed("Unable to export video.")
        }

        return fallbackResult
    }

    static func passthroughOutputURL(sourceURL: URL, requestedOutputURL: URL) -> URL {
        let sourceExtension = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension
        return outputURL(requestedOutputURL: requestedOutputURL, fileExtension: sourceExtension)
    }

    static func outputURL(requestedOutputURL: URL, fileExtension: String) -> URL {
        requestedOutputURL
            .deletingPathExtension()
            .appendingPathExtension(fileExtension)
    }

    private func export(
        composition: AVComposition,
        presetName: String,
        outputURL: URL,
        outputFileType: AVFileType,
        duration: CMTime,
        allowFailureFallback: Bool,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> VideoExportResult? {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: presetName) else {
            if allowFailureFallback {
                return nil
            }
            throw TennisAnalysisError.exportSessionUnavailable
        }

        guard exportSession.supportedFileTypes.contains(outputFileType) else {
            if allowFailureFallback {
                return nil
            }
            throw TennisAnalysisError.exportFailed("\(outputFileType.rawValue) export is not supported for this composition.")
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = outputFileType
        exportSession.shouldOptimizeForNetworkUse = true
        progress(0)
        let cancellationBox = ExportSessionCancellationBox(exportSession)

        let progressTask = Task {
            while !Task.isCancelled {
                progress(Double(exportSession.progress))
                switch exportSession.status {
                case .completed, .failed, .cancelled:
                    return
                default:
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { progressTask.cancel() }

        try await withTaskCancellationHandler {
            await exportSession.export()
            try Task.checkCancellation()
        } onCancel: {
            cancellationBox.cancel()
        }

        switch exportSession.status {
        case .completed:
            progress(1)
            return VideoExportResult(outputURL: outputURL, duration: duration)
        case .cancelled:
            try? FileManager.default.removeItem(at: outputURL)
            throw CancellationError()
        case .failed:
            if allowFailureFallback {
                try? FileManager.default.removeItem(at: outputURL)
                return nil
            }
            throw TennisAnalysisError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown export failure.")
        default:
            if allowFailureFallback {
                try? FileManager.default.removeItem(at: outputURL)
                return nil
            }
            throw TennisAnalysisError.exportFailed("Unexpected export status: \(exportSession.status.rawValue)")
        }
    }

    private static func preferredFallbackFileType(for composition: AVComposition) -> AVFileType {
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            return .mov
        }

        if exportSession.supportedFileTypes.contains(.mp4) {
            return .mp4
        }
        if exportSession.supportedFileTypes.contains(.mov) {
            return .mov
        }
        return exportSession.supportedFileTypes.first ?? .mov
    }

    private static func fileType(forPathExtension pathExtension: String) -> AVFileType? {
        switch pathExtension.lowercased() {
        case "mov":
            return .mov
        case "mp4":
            return .mp4
        case "m4v":
            return .m4v
        default:
            return nil
        }
    }

    private static func pathExtension(for fileType: AVFileType) -> String {
        switch fileType {
        case .mp4:
            return "mp4"
        case .m4v:
            return "m4v"
        default:
            return "mov"
        }
    }
}

private final class ExportSessionCancellationBox: @unchecked Sendable {
    private let session: AVAssetExportSession

    init(_ session: AVAssetExportSession) {
        self.session = session
    }

    func cancel() {
        session.cancelExport()
    }
}
