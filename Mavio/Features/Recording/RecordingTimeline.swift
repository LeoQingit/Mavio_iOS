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
    let hostTime: CMTime
    let videoSourceTime: CMTime
    let audioSourceTime: CMTime

    func sourceTime(for track: RecordingMediaTrack) -> CMTime {
        switch track {
        case .video: videoSourceTime
        case .audio: audioSourceTime
        }
    }
}

private struct RecordingTrackStart: Sendable {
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

    private var firstVideoSample: RecordingTrackStart?
    private var firstAudioSample: RecordingTrackStart?
    private var startupTimedOut = false
    private(set) var start: RecordingTimelineStart?

    init(createdAt: Date) {
        self.createdAt = createdAt
    }

    mutating func observeFirstSample(
        track: RecordingMediaTrack,
        sourceTime: CMTime,
        hostTime: CMTime
    ) throws -> RecordingTimelineStart? {
        guard !startupTimedOut else { throw RecordingTimelineError.startupTimedOut }
        if let start { return start }

        let sample = RecordingTrackStart(sourceTime: sourceTime, hostTime: hostTime)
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
            startupTimedOut = true
            throw RecordingTimelineError.startupTimedOut
        }

        guard let video = firstVideoSample, let audio = firstAudioSample else { return nil }
        let commonHostTime = later(video.hostTime, audio.hostTime)
        let selected = RecordingTimelineStart(
            hostTime: commonHostTime,
            videoSourceTime: sourceOrigin(for: video, at: commonHostTime),
            audioSourceTime: sourceOrigin(for: audio, at: commonHostTime)
        )
        start = selected
        return selected
    }

    @discardableResult
    mutating func expireStartup() -> Bool {
        guard start == nil, !startupTimedOut else { return false }
        startupTimedOut = true
        return true
    }

    func normalizedTime(
        for track: RecordingMediaTrack,
        sourceTime: CMTime
    ) -> CMTime? {
        guard let start else { return nil }
        let sourceOrigin = start.sourceTime(for: track)
        guard CMTimeCompare(sourceTime, sourceOrigin) >= 0 else { return nil }
        return CMTimeConvertScale(
            CMTimeSubtract(sourceTime, sourceOrigin),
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

private func sourceOrigin(for start: RecordingTrackStart, at hostTime: CMTime) -> CMTime {
    CMTimeAdd(start.sourceTime, CMTimeSubtract(hostTime, start.hostTime))
}
