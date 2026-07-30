import XCTest
@testable import MavioVideoClipper

final class TennisVideoAnalysisProgressTests: XCTestCase {
    func testEachStageOwnsExactlyTwentyPercent() {
        for stage in TennisVideoAnalysisStage.allCases {
            let progress = TennisVideoAnalysisProgress(
                stage: stage,
                stageFraction: 0.5,
                detectedHitCount: 3,
                clipCount: 1
            )

            XCTAssertEqual(
                progress.overallFraction,
                (Double(stage.rawValue) + 0.5) / 5,
                accuracy: 0.000_001
            )
        }
    }

    func testStageFractionIsClamped() {
        XCTAssertEqual(makeProgress(-1).stageFraction, 0)
        XCTAssertEqual(makeProgress(2).stageFraction, 1)
    }

    private func makeProgress(_ fraction: Double) -> TennisVideoAnalysisProgress {
        TennisVideoAnalysisProgress(
            stage: .preparingVideo,
            stageFraction: fraction,
            detectedHitCount: 0,
            clipCount: 0
        )
    }
}
