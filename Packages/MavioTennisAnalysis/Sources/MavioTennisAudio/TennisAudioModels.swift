import CoreMedia
import Foundation
import MavioTennisCore

public extension TennisAnalysisError {
    static var audioTrackNotFound: TennisAnalysisError {
        .noAudioTrack
    }
}

struct TennisAudioClassification: Sendable, Equatable {
    let label: String
    let confidence: Double
}

struct TennisAudioClassificationMapper: Sendable {
    let minimumConfidence: Double
    let minimumDiagnosticCandidateConfidence: Double
    let labelAllowList: Set<String>

    init(
        minimumConfidence: Double,
        minimumDiagnosticCandidateConfidence: Double = 0.25,
        labelAllowList: Set<String>
    ) {
        self.minimumConfidence = minimumConfidence
        self.minimumDiagnosticCandidateConfidence = minimumDiagnosticCandidateConfidence
        self.labelAllowList = labelAllowList
    }

    func hit(from classifications: [TennisAudioClassification], timeRange: CMTimeRange) -> TennisHit? {
        classifications.lazy.compactMap { classification in
            hit(from: classification, timeRange: timeRange)
        }.first
    }

    func hit(from classification: TennisAudioClassification, timeRange: CMTimeRange) -> TennisHit? {
        guard labelAllowList.contains(classification.label),
              classification.confidence >= minimumConfidence else {
            return nil
        }

        return TennisHit(
            timeRange: timeRange,
            confidence: classification.confidence,
            label: classification.label
        )
    }

    func lowConfidenceCandidate(
        from classifications: [TennisAudioClassification],
        timeRange: CMTimeRange
    ) -> TennisAudioClassificationCandidate? {
        classifications.lazy.compactMap { classification in
            lowConfidenceCandidate(from: classification, timeRange: timeRange)
        }.first
    }

    func lowConfidenceCandidate(
        from classification: TennisAudioClassification,
        timeRange: CMTimeRange
    ) -> TennisAudioClassificationCandidate? {
        guard labelAllowList.contains(classification.label),
              classification.confidence >= minimumDiagnosticCandidateConfidence,
              classification.confidence < minimumConfidence else {
            return nil
        }

        return TennisAudioClassificationCandidate(
            timeRange: timeRange,
            confidence: classification.confidence,
            label: classification.label
        )
    }

    func observation(
        from classifications: [TennisAudioClassification],
        timeRange: CMTimeRange
    ) -> TennisAudioClassificationObservation? {
        guard let topClassification = classifications.max(by: { lhs, rhs in
            lhs.confidence < rhs.confidence
        }) else {
            return nil
        }
        let ballHitConfidence = classifications
            .filter { labelAllowList.contains($0.label) }
            .map(\.confidence)
            .max()

        return TennisAudioClassificationObservation(
            timeRange: timeRange,
            topLabel: topClassification.label,
            topConfidence: topClassification.confidence,
            ballHitConfidence: ballHitConfidence
        )
    }
}
