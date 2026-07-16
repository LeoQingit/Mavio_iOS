import CoreMedia
import XCTest
@testable import Mavio

final class RecordingTimelineTests: XCTestCase {
    func testAudioFirstProjectsEachTrackSourceOriginToTheCommonHostStart() throws {
        var timeline = RecordingTimeline(createdAt: Date(timeIntervalSince1970: 1_000))

        XCTAssertNil(
            try timeline.observeFirstSample(
                track: .audio,
                sourceTime: time(1_000, timescale: 48_000),
                hostTime: time(100)
            )
        )
        let start = try XCTUnwrap(
            timeline.observeFirstSample(
                track: .video,
                sourceTime: time(10, timescale: 600),
                hostTime: time(100.25)
            )
        )

        XCTAssertEqual(start.hostTime, time(100.25))
        XCTAssertEqual(start.videoSourceTime, time(10, timescale: 600))
        XCTAssertEqual(start.audioSourceTime, time(1_000.25, timescale: 48_000))
        XCTAssertEqual(
            timeline.normalizedTime(for: .video, sourceTime: time(10, timescale: 600)),
            CMTime(value: 0, timescale: 600)
        )
        XCTAssertEqual(
            timeline.normalizedTime(for: .audio, sourceTime: time(1_000.25, timescale: 48_000)),
            CMTime(value: 0, timescale: 48_000)
        )
    }

    func testVideoFirstWaitsForAudioAndSelectsTheLaterCommonStart() throws {
        var timeline = RecordingTimeline(createdAt: Date(timeIntervalSince1970: 1_000))

        XCTAssertNil(
            try timeline.observeFirstSample(
                track: .video,
                sourceTime: time(20, timescale: 600),
                hostTime: time(200)
            )
        )
        let start = try XCTUnwrap(
            timeline.observeFirstSample(
                track: .audio,
                sourceTime: time(20.25, timescale: 48_000),
                hostTime: time(200.25)
            )
        )

        XCTAssertEqual(start.hostTime, time(200.25))
        XCTAssertEqual(start.videoSourceTime, time(20.25, timescale: 600))
        XCTAssertEqual(start.audioSourceTime, time(20.25, timescale: 48_000))
    }

    func testEarlyUnilateralSamplesAreDiscardedBeforeTheCommonStart() throws {
        var timeline = RecordingTimeline(createdAt: Date())
        _ = try timeline.observeFirstSample(
            track: .audio,
            sourceTime: time(30, timescale: 48_000),
            hostTime: time(300)
        )
        _ = try timeline.observeFirstSample(
            track: .video,
            sourceTime: time(30.2, timescale: 600),
            hostTime: time(300.2)
        )

        XCTAssertNil(timeline.normalizedTime(for: .audio, sourceTime: time(30.1, timescale: 48_000)))
        XCTAssertEqual(
            timeline.normalizedTime(for: .audio, sourceTime: time(30.2, timescale: 48_000)),
            .zero
        )
    }

    func testTracksMayStartAtTheExactThreeSecondBoundary() throws {
        var timeline = RecordingTimeline(createdAt: Date())
        XCTAssertNil(
            try timeline.observeFirstSample(
                track: .video,
                sourceTime: time(40, timescale: 600),
                hostTime: time(400)
            )
        )

        let start = try XCTUnwrap(
            timeline.observeFirstSample(
                track: .audio,
                sourceTime: time(43, timescale: 48_000),
                hostTime: time(403)
            )
        )
        XCTAssertEqual(start.hostTime, time(403))
        XCTAssertEqual(
            timeline.normalizedTime(for: .video, sourceTime: time(43, timescale: 600)),
            CMTime(value: 0, timescale: 600)
        )
        XCTAssertEqual(
            timeline.normalizedTime(for: .audio, sourceTime: time(43, timescale: 48_000)),
            CMTime(value: 0, timescale: 48_000)
        )
    }

    func testStartupFailsWhenBothTracksDoNotStartWithinThreeSeconds() throws {
        var timeline = RecordingTimeline(createdAt: Date())
        _ = try timeline.observeFirstSample(
            track: .video,
            sourceTime: time(50, timescale: 600),
            hostTime: time(500)
        )

        XCTAssertThrowsError(
            try timeline.observeFirstSample(
                track: .audio,
                sourceTime: time(53.001, timescale: 48_000),
                hostTime: time(503.001)
            )
        ) { error in
            XCTAssertEqual(error as? RecordingTimelineError, .startupTimedOut)
        }
    }

    func testUnilateralStartupTimeoutLatchesAndCannotBeRevived() throws {
        var timeline = RecordingTimeline(createdAt: Date())
        _ = try timeline.observeFirstSample(
            track: .video,
            sourceTime: time(80, timescale: 600),
            hostTime: time(800)
        )

        XCTAssertThrowsError(
            try timeline.observeFirstSample(
                track: .video,
                sourceTime: time(83.001, timescale: 600),
                hostTime: time(803.001)
            )
        ) { error in
            XCTAssertEqual(error as? RecordingTimelineError, .startupTimedOut)
        }
        XCTAssertThrowsError(
            try timeline.observeFirstSample(
                track: .audio,
                sourceTime: time(80.5, timescale: 48_000),
                hostTime: time(800.5)
            )
        ) { error in
            XCTAssertEqual(error as? RecordingTimelineError, .startupTimedOut)
        }
        XCTAssertNil(timeline.start)
    }

    func testNormalizedTimesUseTheConfiguredTrackTimescalesAndStartAtZero() throws {
        var timeline = RecordingTimeline(createdAt: Date())
        _ = try timeline.observeFirstSample(
            track: .video,
            sourceTime: time(60, timescale: 600),
            hostTime: time(600)
        )
        _ = try timeline.observeFirstSample(
            track: .audio,
            sourceTime: time(60, timescale: 48_000),
            hostTime: time(600)
        )

        let videoZero = try XCTUnwrap(timeline.normalizedTime(for: .video, sourceTime: time(60)))
        let audioZero = try XCTUnwrap(timeline.normalizedTime(for: .audio, sourceTime: time(60)))
        let videoLater = try XCTUnwrap(timeline.normalizedTime(for: .video, sourceTime: time(61.5)))
        let audioLater = try XCTUnwrap(timeline.normalizedTime(for: .audio, sourceTime: time(61.5)))

        XCTAssertEqual(videoZero, CMTime(value: 0, timescale: 600))
        XCTAssertEqual(audioZero, CMTime(value: 0, timescale: 48_000))
        XCTAssertEqual(videoLater, CMTime(value: 900, timescale: 600))
        XCTAssertEqual(audioLater, CMTime(value: 72_000, timescale: 48_000))
    }

    func testCreatedAtUsesStartTapAndProvisionalDurationUsesCommonHostStart() throws {
        let createdAt = Date(timeIntervalSince1970: 12_345)
        var timeline = RecordingTimeline(createdAt: createdAt)
        _ = try timeline.observeFirstSample(
            track: .audio,
            sourceTime: time(70),
            hostTime: time(700)
        )
        _ = try timeline.observeFirstSample(
            track: .video,
            sourceTime: time(70.4),
            hostTime: time(700.4)
        )

        XCTAssertEqual(timeline.createdAt, createdAt)
        XCTAssertEqual(
            timeline.provisionalDuration(stoppingAt: time(704.9)),
            CMTime(value: 2_700, timescale: 600)
        )
    }

    func testStopBoundaryRejectsPostBoundarySamplesAndFlushesOnlyPreacceptedWork() {
        let boundary = RecordingStopBoundary(hostTime: time(800))

        XCTAssertEqual(
            boundary.disposition(
                for: time(800),
                wasAcceptedBeforeStop: true
            ),
            .flush
        )
        XCTAssertEqual(
            boundary.disposition(
                for: time(800.001),
                wasAcceptedBeforeStop: true
            ),
            .reject
        )
        XCTAssertEqual(
            boundary.disposition(
                for: time(799.999),
                wasAcceptedBeforeStop: false
            ),
            .reject
        )
    }

    func testCommonEndTrimsBothTracksToTheEarlierEndpoint() {
        XCTAssertEqual(
            RecordingTimeline.commonEnd(
                videoEnd: time(12.4, timescale: 600),
                audioEnd: time(12.25, timescale: 48_000)
            ),
            time(12.25, timescale: 48_000)
        )
        XCTAssertEqual(
            RecordingTimeline.commonEnd(
                videoEnd: time(9.5, timescale: 600),
                audioEnd: time(9.75, timescale: 48_000)
            ),
            time(9.5, timescale: 600)
        )
    }
}

private func time(_ seconds: Double, timescale: CMTimeScale = 1_000) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: timescale)
}
