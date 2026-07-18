import AVFoundation
import CoreMedia
import CoreML
import Foundation
import MavioTennisCore
import SoundAnalysis

public typealias ProcessedAudioTimeHandler = @Sendable (CMTime) -> Void

public struct TennisAudioHitDetector: Sendable {
    public let options: TennisAudioHitDetectionOptions
    private let modelLoader: CoreMLSoundModelLoader

    public init(
        options: TennisAudioHitDetectionOptions = .default,
        modelLoader: CoreMLSoundModelLoader = CoreMLSoundModelLoader()
    ) {
        self.options = options
        self.modelLoader = modelLoader
    }

    public func detectHits(in url: URL) async throws -> [TennisHit] {
        try await detectReport(in: url).hits
    }

    public func detectReport(in url: URL) async throws -> TennisAudioDetectionReport {
        try await detectReport(in: url, onProcessedAudioTime: { _ in })
    }

    public func detectReport(
        in url: URL,
        onProcessedAudioTime: @escaping ProcessedAudioTimeHandler
    ) async throws -> TennisAudioDetectionReport {
        guard #available(macOS 12.0, iOS 15.0, *) else {
            throw TennisAnalysisError.audioReadingFailed("SoundAnalysis hit detection requires macOS 12.0 or iOS 15.0.")
        }

        return try await detectReportOnSupportedPlatform(
            in: url,
            onProcessedAudioTime: onProcessedAudioTime
        )
    }

    @available(macOS 12.0, iOS 15.0, *)
    private func detectReportOnSupportedPlatform(
        in url: URL,
        onProcessedAudioTime: @escaping ProcessedAudioTimeHandler
    ) async throws -> TennisAudioDetectionReport {
        let model = try modelLoader.loadModel()
        let reader = AssetAudioBufferReader(targetSampleRate: options.targetSampleRate)
        var analyzer: SNAudioStreamAnalyzer?
        var observer: HitResultsObserver?

        try await reader.readBuffers(
            from: url,
            onProcessedAudioTime: onProcessedAudioTime
        ) { buffer, presentationTime in
            if analyzer == nil {
                let createdObserver = HitResultsObserver(
                    mapper: TennisAudioClassificationMapper(
                        minimumConfidence: options.minimumConfidence,
                        minimumDiagnosticCandidateConfidence: options.minimumDiagnosticCandidateConfidence,
                        labelAllowList: options.labelAllowList
                    )
                )
                let createdAnalyzer = SNAudioStreamAnalyzer(format: buffer.format)
                let request = try SNClassifySoundRequest(mlModel: model)
                request.windowDuration = options.analysisWindowDuration
                request.overlapFactor = options.overlapFactor
                try createdAnalyzer.add(request, withObserver: createdObserver)

                analyzer = createdAnalyzer
                observer = createdObserver
            }

            let framePosition = AVAudioFramePosition(
                max(0, presentationTime.seconds * buffer.format.sampleRate)
            )
            analyzer?.analyze(buffer, atAudioFramePosition: framePosition)
        }

        guard let analyzer, let observer else {
            throw TennisAnalysisError.audioTrackNotFound
        }

        analyzer.completeAnalysis()

        if let failure = observer.failure {
            throw TennisAnalysisError.audioReadingFailed(failure.localizedDescription)
        }

        return TennisAudioDetectionReport(
            hits: observer.hits.sorted(),
            lowConfidenceCandidates: observer.lowConfidenceCandidates.sorted(),
            observations: observer.observations.sorted()
        )
    }
}

@available(macOS 10.15, iOS 13.0, *)
private final class HitResultsObserver: NSObject, SNResultsObserving {
    private let mapper: TennisAudioClassificationMapper
    private(set) var hits: [TennisHit] = []
    private(set) var lowConfidenceCandidates: [TennisAudioClassificationCandidate] = []
    private(set) var observations: [TennisAudioClassificationObservation] = []
    private(set) var failure: Error?

    init(mapper: TennisAudioClassificationMapper) {
        self.mapper = mapper
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else {
            return
        }

        let classifications = result.classifications.map { classification in
            TennisAudioClassification(
                label: classification.identifier,
                confidence: classification.confidence
            )
        }

        if let observation = mapper.observation(from: classifications, timeRange: result.timeRange) {
            observations.append(observation)
        }

        if let hit = mapper.hit(from: classifications, timeRange: result.timeRange) {
            hits.append(hit)
        } else if let candidate = mapper.lowConfidenceCandidate(
            from: classifications,
            timeRange: result.timeRange
        ) {
            lowConfidenceCandidates.append(candidate)
        }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        failure = error
    }

    func requestDidComplete(_ request: SNRequest) {}
}
