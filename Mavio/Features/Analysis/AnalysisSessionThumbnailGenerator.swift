import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct AnalysisSessionThumbnailGenerator {
    func generate(sourceURL: URL, destinationURL: URL) async throws {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let requestedTime = duration.seconds > 1
            ? CMTime(seconds: 1, preferredTimescale: 600)
            : .zero
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let image = try await generator.image(at: requestedTime).image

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
        try (data as Data).write(to: destinationURL, options: .atomic)
    }
}
