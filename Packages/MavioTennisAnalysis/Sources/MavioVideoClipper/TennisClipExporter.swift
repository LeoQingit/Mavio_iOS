import AVFoundation
import CoreMedia
import Foundation
import MavioTennisCore

public struct TennisClipExporter: Sendable {
    public init() {}

    public func export(
        sourceURL: URL,
        sourceRanges: [CMTimeRange],
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> VideoExportResult {
        guard !sourceRanges.isEmpty else {
            throw TennisAnalysisError.exportFailed("At least one source range is required.")
        }

        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let sortedRanges = sourceRanges.sorted {
            CMTimeCompare($0.start, $1.start) < 0
        }

        for range in sortedRanges {
            guard range.start.isNumeric,
                  range.duration.isNumeric,
                  CMTimeCompare(range.start, .zero) >= 0,
                  CMTimeCompare(range.duration, .zero) > 0,
                  CMTimeCompare(range.end, duration) <= 0 else {
                throw TennisAnalysisError.exportFailed("A source range is outside the source video.")
            }
        }

        return try await VideoCompositionExporter().export(
            sourceURL: sourceURL,
            keepRanges: sortedRanges,
            outputURL: destinationURL,
            progress: progress
        )
    }
}
