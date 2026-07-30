import AVFoundation
import CoreMedia
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct TennisThumbnailGenerator: Sendable {
    func isValidThumbnail(at url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            return false
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
    }

    func generateThumbnail(
        sourceURL: URL,
        timeRange: CMTimeRange,
        destinationURL: URL
    ) async throws {
        try Task.checkCancellation()

        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: sourceURL))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let midpoint = CMTimeAdd(
            timeRange.start,
            CMTimeMultiplyByFloat64(timeRange.duration, multiplier: 0.5)
        )
        let image = try await generator.image(at: midpoint).image
        try Task.checkCancellation()

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }

        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }

        try FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try (data as Data).write(to: destinationURL, options: .atomic)
    }
}
