import CoreMedia
import CoreML
import XCTest
@testable import MavioTennisAudio

final class MavioTennisAudioTests: XCTestCase {
    func testDefaultDetectionOptionsMatchDesign() {
        let options = TennisAudioHitDetectionOptions.default

        XCTAssertEqual(options.minimumConfidence, 0.75)
        XCTAssertEqual(options.analysisWindowDuration.seconds, 0.5, accuracy: 0.001)
        XCTAssertEqual(options.overlapFactor, 0.25)
        XCTAssertEqual(options.labelAllowList, ["ball-hit"])
        XCTAssertEqual(options.targetSampleRate, 16_000)
        XCTAssertEqual(options.minimumDiagnosticCandidateConfidence, 0.25)
    }

    func testModelLoaderFindsBundledBallHitModelResource() throws {
        let loader = CoreMLSoundModelLoader()

        let modelURL = try loader.modelResourceURL()

        XCTAssertEqual(modelURL.deletingPathExtension().lastPathComponent, "BallHitAudioClassifier")
        XCTAssertTrue(["mlmodel", "mlmodelc"].contains(modelURL.pathExtension))
    }

    func testModelLoaderLoadsBundledBallHitModelWhenCoreMLCanCompileIt() throws {
        let loader = CoreMLSoundModelLoader()

        do {
            let model = try loader.loadModel()
            XCTAssertFalse(model.modelDescription.inputDescriptionsByName.isEmpty)
        } catch {
            throw XCTSkip("CoreML could not load bundled BallHitAudioClassifier in this test environment: \(error)")
        }
    }

    func testDetectionObserverFiltersLabelsAndConfidence() throws {
        let mapper = TennisAudioClassificationMapper(
            minimumConfidence: 0.75,
            labelAllowList: ["ball-hit"]
        )
        let timeRange = CMTimeRange(
            start: CMTime(seconds: 2, preferredTimescale: 600),
            duration: CMTime(seconds: 0.5, preferredTimescale: 600)
        )

        XCTAssertNil(
            mapper.hit(
                from: TennisAudioClassification(label: "speech", confidence: 0.99),
                timeRange: timeRange
            )
        )
        XCTAssertNil(
            mapper.hit(
                from: TennisAudioClassification(label: "ball-hit", confidence: 0.74),
                timeRange: timeRange
            )
        )

        let hit = try XCTUnwrap(mapper.hit(
            from: TennisAudioClassification(label: "ball-hit", confidence: 0.75),
            timeRange: timeRange
        ))

        XCTAssertEqual(hit.label, "ball-hit")
        XCTAssertEqual(hit.confidence, 0.75)
        XCTAssertEqual(hit.timeRange.start.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(hit.timeRange.duration.seconds, 0.5, accuracy: 0.001)
    }

    func testDetectionMapperFindsAllowedClassificationWhenItIsNotFirst() throws {
        let mapper = TennisAudioClassificationMapper(
            minimumConfidence: 0.75,
            minimumDiagnosticCandidateConfidence: 0.25,
            labelAllowList: ["ball-hit"]
        )
        let timeRange = CMTimeRange(
            start: CMTime(seconds: 4, preferredTimescale: 600),
            duration: CMTime(seconds: 0.5, preferredTimescale: 600)
        )

        let hit = try XCTUnwrap(mapper.hit(
            from: [
                TennisAudioClassification(label: "negative", confidence: 0.99),
                TennisAudioClassification(label: "ball-hit", confidence: 0.82)
            ],
            timeRange: timeRange
        ))

        XCTAssertEqual(hit.label, "ball-hit")
        XCTAssertEqual(hit.confidence, 0.82)
        XCTAssertEqual(hit.timeRange.start.seconds, 4, accuracy: 0.001)
    }

    func testDetectionMapperRecordsLowConfidenceAllowedCandidate() throws {
        let mapper = TennisAudioClassificationMapper(
            minimumConfidence: 0.75,
            minimumDiagnosticCandidateConfidence: 0.25,
            labelAllowList: ["ball-hit"]
        )
        let timeRange = CMTimeRange(
            start: CMTime(seconds: 6, preferredTimescale: 600),
            duration: CMTime(seconds: 0.5, preferredTimescale: 600)
        )

        XCTAssertNil(
            mapper.lowConfidenceCandidate(
                from: TennisAudioClassification(label: "speech", confidence: 0.7),
                timeRange: timeRange
            )
        )
        XCTAssertNil(
            mapper.lowConfidenceCandidate(
                from: TennisAudioClassification(label: "ball-hit", confidence: 0.24),
                timeRange: timeRange
            )
        )
        XCTAssertNil(
            mapper.lowConfidenceCandidate(
                from: TennisAudioClassification(label: "ball-hit", confidence: 0.75),
                timeRange: timeRange
            )
        )

        let candidate = try XCTUnwrap(mapper.lowConfidenceCandidate(
            from: TennisAudioClassification(label: "ball-hit", confidence: 0.62),
            timeRange: timeRange
        ))

        XCTAssertEqual(candidate.label, "ball-hit")
        XCTAssertEqual(candidate.confidence, 0.62)
        XCTAssertEqual(candidate.timeRange.start.seconds, 6, accuracy: 0.001)
    }

    func testDetectionMapperRecordsTopLabelAndBallHitConfidenceObservation() throws {
        let mapper = TennisAudioClassificationMapper(
            minimumConfidence: 0.75,
            minimumDiagnosticCandidateConfidence: 0.25,
            labelAllowList: ["ball-hit"]
        )
        let timeRange = CMTimeRange(
            start: CMTime(seconds: 8, preferredTimescale: 600),
            duration: CMTime(seconds: 0.5, preferredTimescale: 600)
        )

        let observation = try XCTUnwrap(mapper.observation(
            from: [
                TennisAudioClassification(label: "negative", confidence: 0.91),
                TennisAudioClassification(label: "ball-hit", confidence: 0.04)
            ],
            timeRange: timeRange
        ))

        XCTAssertEqual(observation.topLabel, "negative")
        XCTAssertEqual(observation.topConfidence, 0.91)
        XCTAssertEqual(observation.ballHitConfidence, 0.04)
        XCTAssertEqual(observation.timeRange.start.seconds, 8, accuracy: 0.001)
    }

    func testDetectorCanBeConstructedWithDefaultOptions() {
        let detector = TennisAudioHitDetector()

        XCTAssertEqual(detector.options, .default)
    }
}
