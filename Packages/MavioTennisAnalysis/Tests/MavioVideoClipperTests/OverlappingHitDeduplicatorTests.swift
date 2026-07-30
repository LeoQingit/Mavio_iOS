import CoreMedia
import XCTest
@testable import MavioTennisCore
@testable import MavioVideoClipper

final class OverlappingHitDeduplicatorTests: XCTestCase {
    func testConnectedOverlapsBecomeOneHighestConfidenceHit() {
        let result = OverlappingHitDeduplicator().deduplicate([
            hit(start: 0.25, duration: 0.5, confidence: 0.80),
            hit(start: 0.00, duration: 0.5, confidence: 0.76),
            hit(start: 0.60, duration: 0.4, confidence: 0.91)
        ])

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].confidence, 0.91)
    }

    func testTouchingBoundariesDoNotOverlap() {
        let result = OverlappingHitDeduplicator().deduplicate([
            hit(start: 0, duration: 0.5, confidence: 0.9),
            hit(start: 0.5, duration: 0.5, confidence: 0.8)
        ])

        XCTAssertEqual(result.count, 2)
    }

    private func hit(start: Double, duration: Double, confidence: Double) -> TennisHit {
        TennisHit(
            timeRange: CMTimeRange(
                start: CMTime(seconds: start, preferredTimescale: 600),
                duration: CMTime(seconds: duration, preferredTimescale: 600)
            ),
            confidence: confidence,
            label: "ball-hit"
        )
    }
}
