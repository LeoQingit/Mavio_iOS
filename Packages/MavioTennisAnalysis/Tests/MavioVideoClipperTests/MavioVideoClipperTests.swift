import AVFoundation
import CoreVideo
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

    func testThumbnailValidationAcceptsPNGAndRejectsMissingAndCorruptFiles() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("clip.png")
        defer { try? FileManager.default.removeItem(at: directory) }

        let generator = TennisThumbnailGenerator()
        XCTAssertFalse(generator.isValidThumbnail(at: url))

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let png = try XCTUnwrap(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        ))
        try png.write(to: url)
        XCTAssertTrue(generator.isValidThumbnail(at: url))

        try Data("not an image".utf8).write(to: url)
        XCTAssertFalse(generator.isValidThumbnail(at: url))
    }

    func testCheckpointRestoreRegeneratesMissingAndCorruptThumbnails() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceURL = directory.appendingPathComponent("source.mov")
        defer { try? FileManager.default.removeItem(at: directory) }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try await makeTestVideo(at: sourceURL)

        for shouldWriteCorruptThumbnail in [false, true] {
            let caseDirectory = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let checkpointURL = caseDirectory.appendingPathComponent("checkpoint.json")
            let artifactDirectoryURL = caseDirectory.appendingPathComponent("artifacts", isDirectory: true)
            let thumbnailURL = artifactDirectoryURL.appendingPathComponent("clip-0001.png")
            try FileManager.default.createDirectory(
                at: artifactDirectoryURL,
                withIntermediateDirectories: true
            )
            if shouldWriteCorruptThumbnail {
                try Data("not an image".utf8).write(to: thumbnailURL)
            }

            let sourceIdentity = try TennisAnalysisCheckpoint.sourceIdentity(for: sourceURL)
            let report = try JSONDecoder().decode(
                DetectionReportDTO.self,
                from: Data(#"{"hits":[],"candidates":[],"observations":[]}"#.utf8)
            )
            try TennisAnalysisCheckpointStore().save(
                TennisAnalysisCheckpoint(
                    sourceByteCount: sourceIdentity.0,
                    sourceModificationTime: sourceIdentity.1,
                    optionsVersion: TennisVideoAnalysisOptions.currentVersion,
                    lastCompletedStage: .creatingClips,
                    duration: MediaTimeDTO(CMTime(seconds: 1, preferredTimescale: 600)),
                    report: report,
                    keepRanges: [MediaTimeRangeDTO(CMTimeRange(start: .zero, duration: .zero))],
                    removedRanges: []
                ),
                to: checkpointURL
            )

            _ = try await TennisVideoAnalyzer().analyze(
                sourceURL: sourceURL,
                checkpointURL: checkpointURL,
                artifactDirectoryURL: artifactDirectoryURL,
                progress: { _ in },
                commitResult: { _ in }
            )

            XCTAssertTrue(TennisThumbnailGenerator().isValidThumbnail(at: thumbnailURL))
        }
    }

    private func makeTestVideo(at url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: 64,
                AVVideoHeightKey: 64
            ]
        )
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64,
                kCVPixelBufferHeightKey as String: 64
            ]
        )
        XCTAssertTrue(writer.canAdd(input))
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        let pool = try XCTUnwrap(adaptor.pixelBufferPool)
        for presentationTime in [CMTime.zero, CMTime(seconds: 1, preferredTimescale: 30)] {
            while !input.isReadyForMoreMediaData {
                await Task.yield()
            }
            var pixelBuffer: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer), kCVReturnSuccess)
            let buffer = try XCTUnwrap(pixelBuffer)
            CVPixelBufferLockBaseAddress(buffer, [])
            if let baseAddress = CVPixelBufferGetBaseAddress(buffer) {
                baseAddress.initializeMemory(
                    as: UInt8.self,
                    repeating: 0,
                    count: CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)
                )
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            XCTAssertTrue(adaptor.append(buffer, withPresentationTime: presentationTime))
        }

        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed {
            throw try XCTUnwrap(writer.error)
        }
    }
}
