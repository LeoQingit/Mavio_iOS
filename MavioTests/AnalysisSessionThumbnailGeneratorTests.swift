import CoreMedia
import Foundation
import XCTest
@testable import Mavio

final class AnalysisSessionThumbnailGeneratorTests: XCTestCase {
    func testGenerateForwardsValidatedRequestedTimeWithoutLoadingAssetDuration() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.mov")
        let destination = root.appendingPathComponent("thumbnail.png")
        try Data([1, 2, 3]).write(to: source)
        let probe = ThumbnailDataGenerationProbe()
        let generator = AnalysisSessionThumbnailGenerator(
            dataGeneration: { sourceURL, requestedTime in
                await probe.generate(sourceURL: sourceURL, requestedTime: requestedTime)
            }
        )

        try await generator.generate(
            sourceURL: source,
            destinationURL: destination,
            requestedTime: .zero
        )

        let request = await probe.request
        XCTAssertEqual(request?.sourceURL, source)
        XCTAssertEqual(request?.requestedTime, .zero)
        XCTAssertEqual(try Data(contentsOf: destination), Data([9, 8, 7]))
    }
}

private actor ThumbnailDataGenerationProbe {
    private(set) var request: (sourceURL: URL, requestedTime: CMTime)?

    func generate(sourceURL: URL, requestedTime: CMTime) -> Data {
        request = (sourceURL, requestedTime)
        return Data([9, 8, 7])
    }
}
