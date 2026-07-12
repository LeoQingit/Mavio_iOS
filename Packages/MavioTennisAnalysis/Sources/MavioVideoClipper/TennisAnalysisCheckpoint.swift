import CoreMedia
import Foundation
import MavioTennisCore

struct TennisAnalysisCheckpoint: Codable {
    let sourceByteCount: Int64
    let sourceModificationTime: Date
    let optionsVersion: Int
    let lastCompletedStage: TennisVideoAnalysisStage
    let duration: MediaTimeDTO
    let report: DetectionReportDTO?
    let keepRanges: [MediaTimeRangeDTO]
    let removedRanges: [MediaTimeRangeDTO]

    func isCompatible(sourceURL: URL, optionsVersion: Int) -> Bool {
        guard self.optionsVersion == optionsVersion,
              let values = try? sourceURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return false
        }

        return Int64(values.fileSize ?? -1) == sourceByteCount
            && values.contentModificationDate == sourceModificationTime
    }

    static func sourceIdentity(for sourceURL: URL) throws -> (Int64, Date) {
        let values = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return (Int64(values.fileSize ?? -1), values.contentModificationDate ?? .distantPast)
    }
}

struct MediaTimeDTO: Codable {
    let value: Int64
    let timescale: Int32

    init(_ time: CMTime) {
        value = time.value
        timescale = time.timescale
    }

    var valueAsCMTime: CMTime {
        CMTime(value: value, timescale: timescale)
    }
}

struct MediaTimeRangeDTO: Codable {
    let start: MediaTimeDTO
    let duration: MediaTimeDTO

    init(_ range: CMTimeRange) {
        start = MediaTimeDTO(range.start)
        duration = MediaTimeDTO(range.duration)
    }

    var value: CMTimeRange {
        CMTimeRange(start: start.valueAsCMTime, duration: duration.valueAsCMTime)
    }
}

struct DetectionHitDTO: Codable {
    let timeRange: MediaTimeRangeDTO
    let confidence: Double
    let label: String

    init(_ hit: TennisHit) {
        timeRange = MediaTimeRangeDTO(hit.timeRange)
        confidence = hit.confidence
        label = hit.label
    }

    var value: TennisHit {
        TennisHit(timeRange: timeRange.value, confidence: confidence, label: label)
    }
}

struct DetectionCandidateDTO: Codable {
    let timeRange: MediaTimeRangeDTO
    let confidence: Double
    let label: String

    init(_ candidate: TennisAudioClassificationCandidate) {
        timeRange = MediaTimeRangeDTO(candidate.timeRange)
        confidence = candidate.confidence
        label = candidate.label
    }

    var value: TennisAudioClassificationCandidate {
        TennisAudioClassificationCandidate(
            timeRange: timeRange.value,
            confidence: confidence,
            label: label
        )
    }
}

struct DetectionObservationDTO: Codable {
    let timeRange: MediaTimeRangeDTO
    let topLabel: String
    let topConfidence: Double
    let ballHitConfidence: Double?

    init(_ observation: TennisAudioClassificationObservation) {
        timeRange = MediaTimeRangeDTO(observation.timeRange)
        topLabel = observation.topLabel
        topConfidence = observation.topConfidence
        ballHitConfidence = observation.ballHitConfidence
    }

    var value: TennisAudioClassificationObservation {
        TennisAudioClassificationObservation(
            timeRange: timeRange.value,
            topLabel: topLabel,
            topConfidence: topConfidence,
            ballHitConfidence: ballHitConfidence
        )
    }
}

struct DetectionReportDTO: Codable {
    let hits: [DetectionHitDTO]
    let candidates: [DetectionCandidateDTO]
    let observations: [DetectionObservationDTO]

    init(_ report: TennisAudioDetectionReport) {
        hits = report.hits.map(DetectionHitDTO.init)
        candidates = report.lowConfidenceCandidates.map(DetectionCandidateDTO.init)
        observations = report.observations.map(DetectionObservationDTO.init)
    }

    var value: TennisAudioDetectionReport {
        TennisAudioDetectionReport(
            hits: hits.map(\.value),
            lowConfidenceCandidates: candidates.map(\.value),
            observations: observations.map(\.value)
        )
    }
}

struct TennisAnalysisCheckpointStore: Sendable {
    func load(from url: URL, sourceURL: URL, optionsVersion: Int) -> TennisAnalysisCheckpoint? {
        guard let data = try? Data(contentsOf: url),
              let checkpoint = try? JSONDecoder().decode(TennisAnalysisCheckpoint.self, from: data),
              checkpoint.isCompatible(sourceURL: sourceURL, optionsVersion: optionsVersion) else {
            return nil
        }
        return checkpoint
    }

    func save(_ checkpoint: TennisAnalysisCheckpoint, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(checkpoint).write(to: url, options: .atomic)
    }

    func remove(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
