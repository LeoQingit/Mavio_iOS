import AVFoundation
import CoreMedia
import Foundation

enum RecordedSourcePreparationError: Error, Equatable, Sendable {
    case writerFinalizationFailed
    case writerFinalizationExpired
    case inspectionUnavailable
    case unreadableSource
    case noVideoTrack
    case noAudioTrack
    case invalidDuration

    var isRecoverable: Bool {
        self == .writerFinalizationFailed
            || self == .writerFinalizationExpired
            || self == .inspectionUnavailable
    }
}

enum RecordedSourceInspectionFailure: Error, Equatable, Sendable {
    case temporarilyUnavailable
    case unreadableSource
}

struct RecordedSourceInspection: Sendable {
    let videoTimeRanges: [CMTimeRange]
    let audioTimeRanges: [CMTimeRange]
    let byteCount: Int64
    let modificationDate: Date
}

struct PreparedRecordedSource: Sendable {
    let sourceURL: URL
    let duration: CMTime
    let byteCount: Int64
    let modificationDate: Date

    var thumbnailTime: CMTime {
        Self.thumbnailTime(for: duration)
    }

    static func thumbnailTime(for duration: CMTime) -> CMTime {
        CMTimeCompare(duration, CMTime(seconds: 1, preferredTimescale: 600)) > 0
            ? CMTime(seconds: 1, preferredTimescale: 600)
            : .zero
    }
}

struct RecordedSourcePreparationService: Sendable {
    typealias SourceInspection = @Sendable (URL) async throws -> RecordedSourceInspection

    private let inspectSource: SourceInspection

    init() {
        inspectSource = { url in try await Self.inspectAVAsset(url) }
    }

    init(inspectSource: @escaping SourceInspection) {
        self.inspectSource = inspectSource
    }

    func prepare(
        outputURL: URL,
        finalizationHandle: RecordingFinalizationHandle
    ) async throws -> PreparedRecordedSource {
        let outcome = try await awaitFinalization(finalizationHandle)
        return try await prepare(outputURL: outputURL, finalizationOutcome: outcome)
    }

    func awaitFinalization(
        _ finalizationHandle: RecordingFinalizationHandle
    ) async throws -> RecordingFinalizationOutcome {
        let outcome: RecordingFinalizationOutcome
        do {
            outcome = try await finalizationHandle.value()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw RecordedSourcePreparationError.writerFinalizationFailed
        }
        try Task.checkCancellation()
        return outcome
    }

    func prepare(
        outputURL: URL,
        finalizationOutcome outcome: RecordingFinalizationOutcome
    ) async throws -> PreparedRecordedSource {
        guard let writerCommonEnd = outcome.commonEndTime,
              Self.isPositiveFinite(writerCommonEnd) else {
            throw RecordedSourcePreparationError.invalidDuration
        }

        return try await prepareInspectedFile(
            outputURL: outputURL,
            writerCommonEnd: writerCommonEnd
        )
    }

    func prepareFinalizedFile(outputURL: URL) async throws -> PreparedRecordedSource {
        try await prepareInspectedFile(outputURL: outputURL, writerCommonEnd: nil)
    }

    private func prepareInspectedFile(
        outputURL: URL,
        writerCommonEnd: CMTime?
    ) async throws -> PreparedRecordedSource {
        let inspection: RecordedSourceInspection
        do {
            inspection = try await inspectSource(outputURL)
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as RecordedSourceInspectionFailure {
            switch failure {
            case .temporarilyUnavailable:
                throw RecordedSourcePreparationError.inspectionUnavailable
            case .unreadableSource:
                throw RecordedSourcePreparationError.unreadableSource
            }
        } catch let error as RecordedSourcePreparationError {
            throw error
        } catch {
            throw RecordedSourcePreparationError.inspectionUnavailable
        }
        try Task.checkCancellation()

        guard let videoRange = inspection.videoTimeRanges.first else {
            throw RecordedSourcePreparationError.noVideoTrack
        }
        guard let audioRange = inspection.audioTimeRanges.first else {
            throw RecordedSourcePreparationError.noAudioTrack
        }
        guard Self.isValid(videoRange), Self.isValid(audioRange) else {
            throw RecordedSourcePreparationError.invalidDuration
        }

        let commonStart = Self.later(videoRange.start, audioRange.start)
        let trackCommonEnd = Self.earlier(videoRange.end, audioRange.end)
        let commonEnd = writerCommonEnd.map { Self.earlier(trackCommonEnd, $0) }
            ?? trackCommonEnd
        let duration = CMTimeSubtract(commonEnd, commonStart)
        guard Self.isPositiveFinite(duration) else {
            throw RecordedSourcePreparationError.invalidDuration
        }

        return PreparedRecordedSource(
            sourceURL: outputURL,
            duration: duration,
            byteCount: inspection.byteCount,
            modificationDate: inspection.modificationDate
        )
    }

    private static func inspectAVAsset(_ url: URL) async throws -> RecordedSourceInspection {
        do {
            let asset = AVURLAsset(url: url)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            var videoTimeRanges: [CMTimeRange] = []
            var audioTimeRanges: [CMTimeRange] = []
            for track in videoTracks {
                videoTimeRanges.append(try await track.load(.timeRange))
            }
            for track in audioTracks {
                audioTimeRanges.append(try await track.load(.timeRange))
            }
            let values = try url.resourceValues(
                forKeys: [.fileSizeKey, .contentModificationDateKey]
            )
            return RecordedSourceInspection(
                videoTimeRanges: videoTimeRanges,
                audioTimeRanges: audioTimeRanges,
                byteCount: Int64(values.fileSize ?? 0),
                modificationDate: values.contentModificationDate ?? Date()
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let cocoaError = error as NSError
            let confirmedUnreadableCodes = [
                AVError.Code.invalidSourceMedia.rawValue,
                AVError.Code.fileFormatNotRecognized.rawValue,
                AVError.Code.noSourceTrack.rawValue
            ]
            if cocoaError.domain == AVFoundationErrorDomain,
               confirmedUnreadableCodes.contains(cocoaError.code) {
                throw RecordedSourceInspectionFailure.unreadableSource
            }
            throw RecordedSourceInspectionFailure.temporarilyUnavailable
        }
    }

    private static func isValid(_ range: CMTimeRange) -> Bool {
        range.isValid && isFinite(range.start) && isPositiveFinite(range.duration)
    }

    private static func isPositiveFinite(_ value: CMTime) -> Bool {
        isFinite(value) && CMTimeCompare(value, .zero) > 0
    }

    private static func isFinite(_ value: CMTime) -> Bool {
        value.isValid && !value.isIndefinite && value.seconds.isFinite
    }

    private static func earlier(_ lhs: CMTime, _ rhs: CMTime) -> CMTime {
        CMTimeCompare(lhs, rhs) <= 0 ? lhs : rhs
    }

    private static func later(_ lhs: CMTime, _ rhs: CMTime) -> CMTime {
        CMTimeCompare(lhs, rhs) >= 0 ? lhs : rhs
    }
}
