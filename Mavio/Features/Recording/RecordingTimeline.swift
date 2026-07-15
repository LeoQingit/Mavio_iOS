import CoreMedia
import Foundation

enum RecordingMediaTrack: Sendable {
    case video
    case audio

    var timescale: CMTimeScale {
        switch self {
        case .video: 600
        case .audio: 48_000
        }
    }
}

enum RecordingTimelineError: Error, Equatable {
    case startupTimedOut
}

struct RecordingTimelineStart: Equatable, Sendable {
    let sourceTime: CMTime
    let hostTime: CMTime
}

enum RecordingStopDisposition: Equatable, Sendable {
    case flush
    case reject
}

struct RecordingStopBoundary: Equatable, Sendable {
    let hostTime: CMTime

    func disposition(
        for capturedHostTime: CMTime,
        wasAcceptedBeforeStop: Bool
    ) -> RecordingStopDisposition {
        guard wasAcceptedBeforeStop,
              CMTimeCompare(capturedHostTime, hostTime) <= 0 else {
            return .reject
        }
        return .flush
    }
}

struct RecordingTimeline: Sendable {
    let createdAt: Date

    private var firstVideoSample: RecordingTimelineStart?
    private var firstAudioSample: RecordingTimelineStart?
    private(set) var start: RecordingTimelineStart?

    init(createdAt: Date) {
        self.createdAt = createdAt
    }

    mutating func observeFirstSample(
        track: RecordingMediaTrack,
        sourceTime: CMTime,
        hostTime: CMTime
    ) throws -> RecordingTimelineStart? {
        if let start { return start }

        let sample = RecordingTimelineStart(sourceTime: sourceTime, hostTime: hostTime)
        switch track {
        case .video:
            firstVideoSample = firstVideoSample ?? sample
        case .audio:
            firstAudioSample = firstAudioSample ?? sample
        }

        let firstHostTime = [firstVideoSample, firstAudioSample]
            .compactMap(\.self)
            .map(\.hostTime)
            .min(by: { CMTimeCompare($0, $1) < 0 })
        if let firstHostTime,
           CMTimeCompare(CMTimeSubtract(hostTime, firstHostTime), CMTime(seconds: 3, preferredTimescale: 600)) > 0 {
            throw RecordingTimelineError.startupTimedOut
        }

        guard let video = firstVideoSample, let audio = firstAudioSample else { return nil }
        let selected = RecordingTimelineStart(
            sourceTime: later(video.sourceTime, audio.sourceTime),
            hostTime: later(video.hostTime, audio.hostTime)
        )
        start = selected
        return selected
    }

    func normalizedTime(
        for track: RecordingMediaTrack,
        sourceTime: CMTime
    ) -> CMTime? {
        guard let start, CMTimeCompare(sourceTime, start.sourceTime) >= 0 else { return nil }
        return CMTimeConvertScale(
            CMTimeSubtract(sourceTime, start.sourceTime),
            timescale: track.timescale,
            method: .default
        )
    }

    func provisionalDuration(stoppingAt hostTime: CMTime) -> CMTime? {
        guard let start, CMTimeCompare(hostTime, start.hostTime) >= 0 else { return nil }
        return CMTimeConvertScale(
            CMTimeSubtract(hostTime, start.hostTime),
            timescale: RecordingMediaTrack.video.timescale,
            method: .default
        )
    }

    static func commonEnd(videoEnd: CMTime, audioEnd: CMTime) -> CMTime {
        CMTimeCompare(videoEnd, audioEnd) <= 0 ? videoEnd : audioEnd
    }
}

private func later(_ lhs: CMTime, _ rhs: CMTime) -> CMTime {
    CMTimeCompare(lhs, rhs) >= 0 ? lhs : rhs
}
