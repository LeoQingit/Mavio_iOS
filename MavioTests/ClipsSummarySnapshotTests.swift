import CoreMedia
import XCTest
@testable import Mavio

final class ClipsSummarySnapshotTests: XCTestCase {
    private let timescale: CMTimeScale = 600

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: timescale)
    }

    private func range(_ start: Double, _ duration: Double) -> PersistedMediaTimeRange {
        PersistedMediaTimeRange(CMTimeRange(start: time(start), duration: time(duration)))
    }

    private func hit(id: UUID, start: Double, duration: Double = 0.1) -> AnalysisSessionHit {
        AnalysisSessionHit(
            id: id,
            timeRange: range(start, duration),
            confidence: 1,
            label: "hit"
        )
    }

    private func clip(
        id: UUID = UUID(),
        order: Int,
        start: Double,
        duration: Double,
        hitIDs: [UUID]
    ) -> AnalysisSessionClip {
        AnalysisSessionClip(
            id: id,
            displayOrder: order,
            sourceRange: range(start, duration),
            memberHitIDs: hitIDs,
            thumbnailFileName: "clip-\(order).png",
            cachedExportFileName: nil
        )
    }

    private func session(
        duration: Double,
        hits: [AnalysisSessionHit],
        clips: [AnalysisSessionClip]
    ) -> AnalysisSession {
        AnalysisSession(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
            ownerUserID: "summary-test-user",
            title: "Summary Test Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 1,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(time(duration)),
            analysisOptionsVersion: 1,
            state: .completed,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: hits.count,
            detectedClipCount: clips.count,
            hits: hits,
            clips: clips,
            keepRanges: clips.map(\.sourceRange),
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: clips.first?.id,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: clips.map(\.displayOrder).max() ?? 0
        )
    }

    func testSnapshotUsesRemainingUniqueHitsAndUnionedClipDuration() {
        let a = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
        let orphan = UUID(uuidString: "20000000-0000-0000-0000-000000000003")!
        let input = session(
            duration: 100,
            hits: [hit(id: a, start: 10), hit(id: b, start: 30), hit(id: orphan, start: 80)],
            clips: [
                clip(order: 2, start: 0, duration: 40, hitIDs: [a, b]),
                clip(order: 1, start: 20, duration: 40, hitIDs: [b])
            ]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.totalShots, 2)
        XCTAssertEqual(snapshot.clipCount, 2)
        XCTAssertEqual(snapshot.activeSeconds, 60, accuracy: 0.0001)
        XCTAssertEqual(snapshot.deadSeconds, 40, accuracy: 0.0001)
        XCTAssertEqual(snapshot.activePercent, 60)
        XCTAssertEqual(snapshot.reviewReductionPercent, 40)
    }

    func testSnapshotRoundsDisplayedPercentagesToAnExactComplement() {
        let input = session(
            duration: 100,
            hits: [],
            clips: [clip(order: 1, start: 0, duration: 28.5, hitIDs: [])]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.activePercent, 29)
        XCTAssertEqual(snapshot.reviewReductionPercent, 71)
    }

    func testSnapshotChoosesLowestDisplayOrderWhenLongestClipsTie() {
        let first = UUID(uuidString: "21000000-0000-0000-0000-000000000001")!
        let second = UUID(uuidString: "21000000-0000-0000-0000-000000000002")!
        let orphan = UUID(uuidString: "21000000-0000-0000-0000-000000000003")!
        let input = session(
            duration: 100,
            hits: [hit(id: first, start: 10), hit(id: second, start: 30)],
            clips: [
                clip(order: 5, start: 0, duration: 10, hitIDs: [first, second]),
                clip(order: 1, start: 20, duration: 10, hitIDs: [second, orphan])
            ]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.longestClipShotCount, 1)
        XCTAssertEqual(snapshot.longestClipSeconds, 10, accuracy: 0.0001)
    }

    func testSnapshotUsesConfirmedEmptyStateForPositiveDurationWithNoClips() {
        let input = session(duration: 90, hits: [], clips: [])

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.totalShots, 0)
        XCTAssertEqual(snapshot.clipCount, 0)
        XCTAssertEqual(snapshot.longestClipShotCount, 0)
        XCTAssertEqual(snapshot.longestClipSeconds, 0)
        XCTAssertEqual(snapshot.activePercent, 0)
        XCTAssertEqual(snapshot.reviewReductionPercent, 100)
        XCTAssertNil(snapshot.peak)
    }

    func testSnapshotUsesFiniteZeroDurationsAndNoBucketsForZeroDurationSource() {
        let input = session(
            duration: 0,
            hits: [],
            clips: [clip(order: 1, start: 0, duration: 0, hitIDs: [])]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertTrue(snapshot.activeSeconds.isFinite)
        XCTAssertTrue(snapshot.deadSeconds.isFinite)
        XCTAssertEqual(snapshot.activeSeconds, 0)
        XCTAssertEqual(snapshot.deadSeconds, 0)
        XCTAssertEqual(snapshot.activePercent, 0)
        XCTAssertEqual(snapshot.reviewReductionPercent, 0)
        XCTAssertEqual(snapshot.minuteShotCounts, [Int]())
    }

    func testSnapshotAssignsBoundaryMidpointsToFollowingMinuteAndKeepsPartialFinalMinute() {
        let ids = (1...5).map { UUID(uuidString: "22000000-0000-0000-0000-00000000000\($0)")! }
        let input = session(
            duration: 130,
            hits: [
                hit(id: ids[0], start: 0.45),
                hit(id: ids[1], start: 59.85),
                hit(id: ids[2], start: 59.95),
                hit(id: ids[3], start: 119.85),
                hit(id: ids[4], start: 119.95)
            ],
            clips: [clip(order: 1, start: 0, duration: 130, hitIDs: ids)]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.minuteShotCounts, [2, 2, 1])
    }

    func testSnapshotChoosesEarliestPeakWhenBucketCountsTie() {
        let ids = (1...4).map { UUID(uuidString: "23000000-0000-0000-0000-00000000000\($0)")! }
        let input = session(
            duration: 180,
            hits: [
                hit(id: ids[0], start: 0.45),
                hit(id: ids[1], start: 0.55),
                hit(id: ids[2], start: 60.45),
                hit(id: ids[3], start: 60.55)
            ],
            clips: [clip(order: 1, start: 0, duration: 120, hitIDs: ids)]
        )

        let snapshot = ClipsSummarySnapshot.make(session: input)

        XCTAssertEqual(snapshot.peak, .init(bucketIndex: 0, shotCount: 2))
    }
}
