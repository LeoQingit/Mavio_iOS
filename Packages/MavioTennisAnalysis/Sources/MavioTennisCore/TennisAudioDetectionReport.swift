import Foundation

public struct TennisAudioDetectionReport: Sendable, Equatable {
    public let hits: [TennisHit]
    public let lowConfidenceCandidates: [TennisAudioClassificationCandidate]
    public let observations: [TennisAudioClassificationObservation]

    public init(
        hits: [TennisHit],
        lowConfidenceCandidates: [TennisAudioClassificationCandidate],
        observations: [TennisAudioClassificationObservation] = []
    ) {
        self.hits = hits
        self.lowConfidenceCandidates = lowConfidenceCandidates
        self.observations = observations
    }
}
