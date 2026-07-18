import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct AnalysisSessionThumbnailGenerator {
    typealias DataGeneration = @Sendable (URL, CMTime) async throws -> Data

    private let dataGeneration: DataGeneration

    init(dataGeneration: DataGeneration? = nil) {
        self.dataGeneration = dataGeneration ?? { sourceURL, requestedTime in
            try await Self.generatePNGData(
                sourceURL: sourceURL,
                requestedTime: requestedTime
            )
        }
    }

    func generate(
        sourceURL: URL,
        destinationURL: URL,
        requestedTime: CMTime
    ) async throws {
        let data = try await dataGeneration(sourceURL, requestedTime)
        try data.write(to: destinationURL, options: .atomic)
    }

    private static func generatePNGData(
        sourceURL: URL,
        requestedTime: CMTime
    ) async throws -> Data {
        let asset = AVURLAsset(url: sourceURL)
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
        return data as Data
    }
}
