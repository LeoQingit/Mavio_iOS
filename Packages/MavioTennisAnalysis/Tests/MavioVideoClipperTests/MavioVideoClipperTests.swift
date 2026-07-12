import XCTest
@testable import MavioVideoClipper

final class MavioVideoClipperTests: XCTestCase {
    func testPackageLoads() {
        XCTAssertNotNil(MavioVideoClipper.self)
    }

    func testPassthroughOutputURLFollowsSourceExtension() {
        let sourceURL = URL(fileURLWithPath: "/tmp/input.MOV")
        let requestedURL = URL(fileURLWithPath: "/tmp/tennis-clip.mp4")

        let outputURL = VideoCompositionExporter.passthroughOutputURL(
            sourceURL: sourceURL,
            requestedOutputURL: requestedURL
        )

        XCTAssertEqual(outputURL.pathExtension, "MOV")
        XCTAssertEqual(outputURL.deletingPathExtension().lastPathComponent, "tennis-clip")
    }

    func testPassthroughOutputURLUsesMovWhenSourceHasNoExtension() {
        let sourceURL = URL(fileURLWithPath: "/tmp/input")
        let requestedURL = URL(fileURLWithPath: "/tmp/tennis-clip")

        let outputURL = VideoCompositionExporter.passthroughOutputURL(
            sourceURL: sourceURL,
            requestedOutputURL: requestedURL
        )

        XCTAssertEqual(outputURL.pathExtension, "mov")
    }

    func testFallbackOutputURLUsesFileTypeExtension() {
        let requestedURL = URL(fileURLWithPath: "/tmp/tennis-clip.mov")

        let outputURL = VideoCompositionExporter.outputURL(
            requestedOutputURL: requestedURL,
            fileExtension: "mp4"
        )

        XCTAssertEqual(outputURL.pathExtension, "mp4")
        XCTAssertEqual(outputURL.deletingPathExtension().lastPathComponent, "tennis-clip")
    }
}
