import XCTest
@testable import Mavio

final class AnalysisProgressPresentationTests: XCTestCase {
    func testStatusAndReliableCounts() {
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .active,
                phase: .downloadingSource,
                failure: nil
            ),
            "downloading"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .active,
                phase: .detectingBallHits,
                failure: nil
            ),
            "analyzing"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .downloadingSource,
                failure: .download
            ),
            "download failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .preparingVideo,
                failure: .preparing
            ),
            "preparing failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .failed,
                phase: .creatingClips,
                failure: .analysis
            ),
            "analysis failed"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.status(
                state: .completed,
                phase: .finalizingResults,
                failure: nil
            ),
            "complete"
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.reliableCounts(phase: .creatingClips, hits: 9, clips: 4),
            .init(hits: 9, clips: 0)
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.reliableCounts(phase: .generatingSummary, hits: 9, clips: 4),
            .init(hits: 9, clips: 4)
        )
    }

    func testPercentFloorsAndClamps() {
        XCTAssertEqual(AnalysisProgressPresentation.percent(-0.1), 0)
        XCTAssertEqual(AnalysisProgressPresentation.percent(0.999), 99)
        XCTAssertEqual(AnalysisProgressPresentation.percent(1.1), 100)
    }

    func testStageStatesKeepPreparingLoadingDuringSourceAcquisition() {
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .active, phase: .downloadingSource),
            [.loading, .inactive, .inactive, .inactive, .inactive]
        )
    }

    func testStageStatesRetainCompletedRowsAndFailedCurrentRow() {
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .failed, phase: .generatingSummary),
            [.completed, .completed, .completed, .failed, .inactive]
        )
        XCTAssertEqual(
            AnalysisProgressPresentation.stageStates(state: .completed, phase: .finalizingResults),
            Array(repeating: .completed, count: 5)
        )
    }

    func testOnlyPhotoAssetRetryWithDeniedPermissionRequiresAlert() {
        XCTAssertTrue(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .photoAsset,
                authorization: .denied
            )
        )
        XCTAssertFalse(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .photoAsset,
                authorization: .limited
            )
        )
        XCTAssertFalse(
            AnalysisProgressPresentation.requiresPhotosPermissionForRetry(
                sourceAvailability: .localFile,
                authorization: .denied
            )
        )
    }

    func testRingFloorsAndKeepsCenterlineDotAtEndpoints() {
        XCTAssertEqual(AnalysisProgressPresentation.percent(0.999), 99)
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 1))
        XCTAssertFalse(AnalysisProgressRing.shouldShowProgressArc(for: 0))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressArc(for: 0.001))
        XCTAssertEqual(AnalysisProgressRing.progressCenterlineRadius(for: 210), 99)
    }
}
