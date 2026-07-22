import AVFoundation
import CoreMedia
import Foundation
import MavioTennisAudio
import MavioTennisCore

public struct TennisVideoAnalyzer: Sendable {
    public init() {}

    public func analyze(
        sourceURL: URL,
        options: TennisVideoAnalysisOptions = .default,
        checkpointURL: URL,
        artifactDirectoryURL: URL,
        progress: @escaping TennisVideoAnalysisProgressHandler,
        commitResult: @escaping TennisVideoAnalysisCommitHandler
    ) async throws -> TennisVideoAnalysisResult {
        let checkpointStore = TennisAnalysisCheckpointStore()
        let existingCheckpoint = checkpointStore.load(
            from: checkpointURL,
            sourceURL: sourceURL,
            optionsVersion: TennisVideoAnalysisOptions.currentVersion
        )
        let sourceIdentity = try TennisAnalysisCheckpoint.sourceIdentity(for: sourceURL)

        let duration = try await prepare(
            sourceURL: sourceURL,
            restoredDuration: existingCheckpoint?.duration.valueAsCMTime,
            progress: progress
        )
        try saveCheckpoint(
            stage: .preparingVideo,
            duration: duration,
            report: existingCheckpoint?.report?.value,
            keepRanges: existingCheckpoint?.keepRanges.map(\.value) ?? [],
            removedRanges: existingCheckpoint?.removedRanges.map(\.value) ?? [],
            sourceIdentity: sourceIdentity,
            to: checkpointURL,
            store: checkpointStore
        )

        let report: TennisAudioDetectionReport
        if let checkpoint = existingCheckpoint,
           checkpoint.lastCompletedStage.rawValue >= TennisVideoAnalysisStage.detectingBallHits.rawValue,
           let restoredReport = checkpoint.report?.value {
            report = restoredReport
            publish(.detectingBallHits, 1, report.hits.count, 0, to: progress)
        } else {
            report = try await detect(
                sourceURL: sourceURL,
                duration: duration,
                options: options,
                progress: progress
            )
        }
        let deduplicatedHits = OverlappingHitDeduplicator().deduplicate(report.hits)
        try saveCheckpoint(
            stage: .detectingBallHits,
            duration: duration,
            report: report,
            keepRanges: [],
            removedRanges: [],
            sourceIdentity: sourceIdentity,
            to: checkpointURL,
            store: checkpointStore
        )

        let plan: ClipPlan
        if let checkpoint = existingCheckpoint,
           checkpoint.lastCompletedStage.rawValue >= TennisVideoAnalysisStage.creatingClips.rawValue,
           checkpoint.report != nil {
            plan = ClipPlan(
                keepRanges: checkpoint.keepRanges.map(\.value),
                removedRanges: checkpoint.removedRanges.map(\.value)
            )
            publish(.creatingClips, 0, deduplicatedHits.count, 0, to: progress)
            try await ensureThumbnails(
                sourceURL: sourceURL,
                ranges: plan.keepRanges,
                artifactDirectoryURL: artifactDirectoryURL,
                hitCount: deduplicatedHits.count,
                reuseExisting: true,
                progress: progress
            )
            publish(.creatingClips, 1, deduplicatedHits.count, plan.keepRanges.count, to: progress)
        } else {
            plan = try await createClips(
                sourceURL: sourceURL,
                duration: duration,
                hits: deduplicatedHits,
                options: options,
                artifactDirectoryURL: artifactDirectoryURL,
                progress: progress
            )
        }
        try saveCheckpoint(
            stage: .creatingClips,
            duration: duration,
            report: report,
            keepRanges: plan.keepRanges,
            removedRanges: plan.removedRanges,
            sourceIdentity: sourceIdentity,
            to: checkpointURL,
            store: checkpointStore
        )

        let result = makeResult(
            duration: duration,
            report: report,
            deduplicatedHits: deduplicatedHits,
            plan: plan,
            artifactDirectoryURL: artifactDirectoryURL,
            progress: progress
        )
        try saveCheckpoint(
            stage: .generatingSummary,
            duration: duration,
            report: report,
            keepRanges: plan.keepRanges,
            removedRanges: plan.removedRanges,
            sourceIdentity: sourceIdentity,
            to: checkpointURL,
            store: checkpointStore
        )

        publish(.finalizingResults, 0, result.hits.count, result.clips.count, to: progress)
        try await commitResult(result)
        publish(.finalizingResults, 1, result.hits.count, result.clips.count, to: progress)
        checkpointStore.remove(at: checkpointURL)
        return result
    }

    private func prepare(
        sourceURL: URL,
        restoredDuration: CMTime?,
        progress: @escaping TennisVideoAnalysisProgressHandler
    ) async throws -> CMTime {
        publish(.preparingVideo, 0, 0, 0, to: progress)
        try Task.checkCancellation()

        let asset = AVURLAsset(url: sourceURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw TennisAnalysisError.noVideoTrack }
        let duration: CMTime
        if let restoredDuration {
            duration = restoredDuration
        } else {
            duration = try await asset.load(.duration)
        }
        guard duration.isNumeric, CMTimeCompare(duration, .zero) > 0 else {
            throw TennisAnalysisError.invalidAssetDuration
        }

        publish(.preparingVideo, 1, 0, 0, to: progress)
        return duration
    }

    private func detect(
        sourceURL: URL,
        duration: CMTime,
        options: TennisVideoAnalysisOptions,
        progress: @escaping TennisVideoAnalysisProgressHandler
    ) async throws -> TennisAudioDetectionReport {
        publish(.detectingBallHits, 0, 0, 0, to: progress)
        let durationSeconds = max(duration.seconds, 0.001)
        let detector = TennisAudioHitDetector(options: options.audioDetection)
        let report = try await detector.detectReport(in: sourceURL) { processedTime in
            publish(
                .detectingBallHits,
                processedTime.seconds / durationSeconds,
                0,
                0,
                to: progress
            )
        }
        publish(.detectingBallHits, 1, report.hits.count, 0, to: progress)
        return report
    }

    private func createClips(
        sourceURL: URL,
        duration: CMTime,
        hits: [TennisHit],
        options: TennisVideoAnalysisOptions,
        artifactDirectoryURL: URL,
        progress: @escaping TennisVideoAnalysisProgressHandler
    ) async throws -> ClipPlan {
        publish(.creatingClips, 0, hits.count, 0, to: progress)
        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: duration,
            options: options.clipping
        )
        try await ensureThumbnails(
            sourceURL: sourceURL,
            ranges: plan.keepRanges,
            artifactDirectoryURL: artifactDirectoryURL,
            hitCount: hits.count,
            reuseExisting: false,
            progress: progress
        )

        publish(.creatingClips, 1, hits.count, plan.keepRanges.count, to: progress)
        return plan
    }

    private func ensureThumbnails(
        sourceURL: URL,
        ranges: [CMTimeRange],
        artifactDirectoryURL: URL,
        hitCount: Int,
        reuseExisting: Bool,
        progress: @escaping TennisVideoAnalysisProgressHandler
    ) async throws {
        let workCount = max(ranges.count + 1, 1)
        publish(.creatingClips, 1 / Double(workCount), hitCount, 0, to: progress)
        let generator = TennisThumbnailGenerator()
        for (index, range) in ranges.enumerated() {
            try Task.checkCancellation()
            let url = thumbnailURL(index: index, artifactDirectoryURL: artifactDirectoryURL)
            if !reuseExisting || !generator.isValidThumbnail(at: url) {
                try await generator.generateThumbnail(
                    sourceURL: sourceURL,
                    timeRange: range,
                    destinationURL: url
                )
            }
            publish(
                .creatingClips,
                Double(index + 2) / Double(workCount),
                hitCount,
                index + 1,
                to: progress
            )
        }
    }

    private func makeResult(
        duration: CMTime,
        report: TennisAudioDetectionReport,
        deduplicatedHits: [TennisHit],
        plan: ClipPlan,
        artifactDirectoryURL: URL,
        progress: @escaping TennisVideoAnalysisProgressHandler
    ) -> TennisVideoAnalysisResult {
        publish(.generatingSummary, 0, deduplicatedHits.count, plan.keepRanges.count, to: progress)
        let hits = deduplicatedHits.map {
            TennisVideoAnalysisHit(
                timeRange: $0.timeRange,
                confidence: $0.confidence,
                label: $0.label
            )
        }
        publish(.generatingSummary, 0.25, hits.count, plan.keepRanges.count, to: progress)

        let clips = plan.keepRanges.enumerated().map { index, range in
            TennisVideoAnalysisClip(
                displayOrder: index + 1,
                sourceRange: range,
                memberHitIDs: hits.filter { hit in rangesIntersect(hit.timeRange, range) }.map(\.id),
                thumbnailURL: thumbnailURL(
                    index: index,
                    artifactDirectoryURL: artifactDirectoryURL
                )
            )
        }
        publish(.generatingSummary, 0.5, hits.count, clips.count, to: progress)

        let activeDuration = plan.keepRanges.reduce(CMTime.zero) { CMTimeAdd($0, $1.duration) }
        let deadDuration = CMTimeMaximum(.zero, CMTimeSubtract(duration, activeDuration))
        publish(.generatingSummary, 0.75, hits.count, clips.count, to: progress)

        let reduction = duration.seconds > 0
            ? min(max(deadDuration.seconds / duration.seconds, 0), 1)
            : 0
        publish(.generatingSummary, 1, hits.count, clips.count, to: progress)

        return TennisVideoAnalysisResult(
            originalDuration: duration,
            hits: hits,
            clips: clips,
            keepRanges: plan.keepRanges,
            removedRanges: plan.removedRanges,
            activeDuration: activeDuration,
            deadDuration: deadDuration,
            reviewReductionFraction: reduction,
            detectionReport: report
        )
    }

    private func thumbnailURL(index: Int, artifactDirectoryURL: URL) -> URL {
        artifactDirectoryURL.appendingPathComponent(String(format: "clip-%04d.png", index + 1))
    }

    private func saveCheckpoint(
        stage: TennisVideoAnalysisStage,
        duration: CMTime,
        report: TennisAudioDetectionReport?,
        keepRanges: [CMTimeRange],
        removedRanges: [CMTimeRange],
        sourceIdentity: (Int64, Date),
        to url: URL,
        store: TennisAnalysisCheckpointStore
    ) throws {
        try store.save(
            TennisAnalysisCheckpoint(
                sourceByteCount: sourceIdentity.0,
                sourceModificationTime: sourceIdentity.1,
                optionsVersion: TennisVideoAnalysisOptions.currentVersion,
                lastCompletedStage: stage,
                duration: MediaTimeDTO(duration),
                report: report.map(DetectionReportDTO.init),
                keepRanges: keepRanges.map(MediaTimeRangeDTO.init),
                removedRanges: removedRanges.map(MediaTimeRangeDTO.init)
            ),
            to: url
        )
    }

    private func publish(
        _ stage: TennisVideoAnalysisStage,
        _ fraction: Double,
        _ hitCount: Int,
        _ clipCount: Int,
        to handler: @escaping TennisVideoAnalysisProgressHandler
    ) {
        handler(
            TennisVideoAnalysisProgress(
                stage: stage,
                stageFraction: fraction,
                detectedHitCount: hitCount,
                clipCount: clipCount
            )
        )
    }

    private func rangesIntersect(_ lhs: CMTimeRange, _ rhs: CMTimeRange) -> Bool {
        let start = CMTimeMaximum(lhs.start, rhs.start)
        let end = CMTimeMinimum(lhs.end, rhs.end)
        return CMTimeCompare(start, end) < 0
    }
}
