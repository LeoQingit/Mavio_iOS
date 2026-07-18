import AVFoundation
import CoreMedia
import Foundation
import MavioTennisAudio
import MavioTennisCore

public struct TennisHitVideoClipper: Sendable {
    private let hitDetector: TennisAudioHitDetector
    private let planner: HitIntervalClipPlanner
    private let exporter: VideoCompositionExporter

    public init(
        hitDetector: TennisAudioHitDetector = TennisAudioHitDetector(),
        planner: HitIntervalClipPlanner = HitIntervalClipPlanner(),
        exporter: VideoCompositionExporter = VideoCompositionExporter()
    ) {
        self.hitDetector = hitDetector
        self.planner = planner
        self.exporter = exporter
    }

    public func exportClippedVideo(
        sourceURL: URL,
        outputURL: URL,
        options: VideoClipperOptions = .default
    ) async throws -> VideoClipResult {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let report = try await hitDetector.detectReport(in: sourceURL)
        let hits = report.hits
        let plan = try makeValidatedPlan(hits: hits, assetDuration: duration, options: options)
        let exportResult = try await exporter.export(
            sourceURL: sourceURL,
            keepRanges: plan.keepRanges,
            outputURL: outputURL
        )

        return VideoClipResult(
            outputURL: exportResult.outputURL,
            detectedHits: hits,
            lowConfidenceCandidates: report.lowConfidenceCandidates,
            audioObservations: report.observations,
            keepRanges: plan.keepRanges,
            removedRanges: plan.removedRanges,
            originalDuration: duration,
            outputDuration: exportResult.duration
        )
    }

    public func makeValidatedPlan(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) throws -> ClipPlan {
        guard !hits.isEmpty else {
            throw TennisAnalysisError.noHitsDetected
        }
        guard CMTimeCompare(assetDuration, .zero) > 0 else {
            throw TennisAnalysisError.invalidAssetDuration
        }
        let plan = planner.makePlan(hits: hits, assetDuration: assetDuration, options: options)
        guard !plan.keepRanges.isEmpty else {
            throw TennisAnalysisError.noHitsDetected
        }
        return plan
    }
}
