import CoreMedia
import XCTest
@testable import MavioTennisCore
@testable import MavioVideoClipper

final class TennisHitVideoClipperTests: XCTestCase {
    func testVideoClipResultCarriesLowConfidenceCandidatesForDiagnostics() {
        let candidate = TennisAudioClassificationCandidate(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 4, preferredTimescale: 600),
                duration: CMTime(seconds: 0.5, preferredTimescale: 600)
            ),
            confidence: 0.62,
            label: "ball-hit"
        )
        let result = VideoClipResult(
            outputURL: URL(fileURLWithPath: "/tmp/clip.mov"),
            detectedHits: [],
            lowConfidenceCandidates: [candidate],
            keepRanges: [],
            removedRanges: [],
            originalDuration: CMTime(seconds: 10, preferredTimescale: 600),
            outputDuration: CMTime(seconds: 8, preferredTimescale: 600)
        )

        XCTAssertEqual(result.lowConfidenceCandidates, [candidate])
    }

    func testValidatedPlanThrowsWhenNoHitsDetected() throws {
        let clipper = TennisHitVideoClipper()

        XCTAssertThrowsError(
            try clipper.makeValidatedPlan(
                hits: [],
                assetDuration: CMTime(seconds: 10, preferredTimescale: 600),
                options: .default
            )
        ) { error in
            XCTAssertEqual(error as? TennisAnalysisError, .noHitsDetected)
        }
    }
}
