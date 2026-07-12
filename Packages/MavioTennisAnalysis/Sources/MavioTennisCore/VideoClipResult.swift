import CoreMedia
import Foundation

public struct VideoClipResult: Sendable {
    public let outputURL: URL
    public let detectedHits: [TennisHit]
    public let lowConfidenceCandidates: [TennisAudioClassificationCandidate]
    public let audioObservations: [TennisAudioClassificationObservation]
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]
    public let originalDuration: CMTime
    public let outputDuration: CMTime

    public init(
        outputURL: URL,
        detectedHits: [TennisHit],
        lowConfidenceCandidates: [TennisAudioClassificationCandidate] = [],
        keepRanges: [CMTimeRange],
        removedRanges: [CMTimeRange],
        originalDuration: CMTime,
        outputDuration: CMTime
    ) {
        self.init(
            outputURL: outputURL,
            detectedHits: detectedHits,
            lowConfidenceCandidates: lowConfidenceCandidates,
            audioObservations: [],
            keepRanges: keepRanges,
            removedRanges: removedRanges,
            originalDuration: originalDuration,
            outputDuration: outputDuration
        )
    }

    public init(
        outputURL: URL,
        detectedHits: [TennisHit],
        lowConfidenceCandidates: [TennisAudioClassificationCandidate] = [],
        audioObservations: [TennisAudioClassificationObservation],
        keepRanges: [CMTimeRange],
        removedRanges: [CMTimeRange],
        originalDuration: CMTime,
        outputDuration: CMTime
    ) {
        self.outputURL = outputURL
        self.detectedHits = detectedHits
        self.lowConfidenceCandidates = lowConfidenceCandidates
        self.audioObservations = audioObservations
        self.keepRanges = keepRanges
        self.removedRanges = removedRanges
        self.originalDuration = originalDuration
        self.outputDuration = outputDuration
    }
}
