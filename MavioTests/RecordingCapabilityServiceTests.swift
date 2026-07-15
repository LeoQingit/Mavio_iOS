import AVFoundation
import CoreMedia
import CoreVideo
import VideoToolbox
import XCTest
@testable import Mavio

final class RecordingCapabilityServiceTests: XCTestCase {
    func testSelectorUsesExactVideoFallbackOrder() throws {
        let cases: [(Set<RecordingVideoMode>, RecordingVideoMode)] = [
            ([.hevc1080p60CBR, .hevc1080p60VBR, .hevc1080p30CBR, .hevc1080p30VBR], .hevc1080p60CBR),
            ([.hevc1080p60VBR, .hevc1080p30CBR, .hevc1080p30VBR], .hevc1080p60VBR),
            ([.hevc1080p30CBR, .hevc1080p30VBR], .hevc1080p30CBR),
            ([.hevc1080p30VBR], .hevc1080p30VBR)
        ]

        for (supportedModes, expectedMode) in cases {
            let configuration = try selectedConfiguration(
                from: snapshot(supportedVideoModes: supportedModes)
            )

            XCTAssertEqual(configuration.videoMode, expectedMode)
        }
    }

    func testVideoModesUseExactRateControlValues() throws {
        let cases: [(RecordingVideoMode, RecordingRateControl)] = [
            (.hevc1080p60CBR, .constant(bitRate: 16_000_000)),
            (
                .hevc1080p60VBR,
                .constrainedVariable(
                    averageBitRate: 16_000_000,
                    maximumBitRate: 24_000_000,
                    windowSeconds: 1
                )
            ),
            (.hevc1080p30CBR, .constant(bitRate: 10_000_000)),
            (
                .hevc1080p30VBR,
                .constrainedVariable(
                    averageBitRate: 10_000_000,
                    maximumBitRate: 15_000_000,
                    windowSeconds: 1
                )
            )
        ]

        for (mode, expectedRateControl) in cases {
            let configuration = try selectedConfiguration(
                from: snapshot(supportedVideoModes: [mode])
            )

            XCTAssertEqual(configuration.rateControl, expectedRateControl)
        }
    }

    func testEveryVideoModeFailingReturnsCameraUnavailableWithoutH264Fallback() {
        let selection = RecordingConfigurationSelector.select(
            from: snapshot(supportedVideoModes: [])
        )

        assertUnavailable(selection, equals: .cameraUnavailable)
    }

    func testCameraFailureTakesPrecedenceWhenMicrophoneAlsoFails() {
        let selection = RecordingConfigurationSelector.select(
            from: snapshot(
                supportedVideoModes: [],
                hasBuiltInMicrophone: false,
                supportsAACLC: false
            )
        )

        assertUnavailable(selection, equals: .cameraUnavailable)
    }

    func testMissingBuiltInMicrophoneReturnsMicrophoneUnavailable() {
        let selection = RecordingConfigurationSelector.select(
            from: snapshot(hasBuiltInMicrophone: false)
        )

        assertUnavailable(selection, equals: .microphoneUnavailable)
    }

    func testMissingAACLCEncoderReturnsMicrophoneUnavailable() {
        let selection = RecordingConfigurationSelector.select(
            from: snapshot(supportsAACLC: false)
        )

        assertUnavailable(selection, equals: .microphoneUnavailable)
    }

    func testServiceConformsToEntryGateInterfaceAndUsesExistingResultType() async {
        let checker: any RecordingCapabilityChecking = RecordingCapabilityService(
            probe: RecordingCapabilityProbeStub(
                snapshot: snapshot(supportedVideoModes: [])
            )
        )

        let result = await checker.checkCapability()

        assertCapabilityResult(result, equals: .cameraUnavailable)
    }

    func testVideoSettingsLockHEVCRec709SDRAndRealtimeEncoding() throws {
        for mode in RecordingVideoMode.allCases {
            let configuration = try selectedConfiguration(
                from: snapshot(supportedVideoModes: [mode])
            )
            let settings = configuration.videoOutputSettings
            let compression = try XCTUnwrap(
                settings[AVVideoCompressionPropertiesKey] as? [String: Any]
            )
            let color = try XCTUnwrap(
                settings[AVVideoColorPropertiesKey] as? [String: Any]
            )

            XCTAssertEqual(settings[AVVideoCodecKey] as? AVVideoCodecType, .hevc)
            XCTAssertEqual(settings[AVVideoWidthKey] as? Int, 1_920)
            XCTAssertEqual(settings[AVVideoHeightKey] as? Int, 1_080)
            XCTAssertEqual(settings[AVVideoAllowWideColorKey] as? Bool, false)
            XCTAssertEqual(
                compression[AVVideoProfileLevelKey] as? String,
                kVTProfileLevel_HEVC_Main_AutoLevel as String
            )
            XCTAssertEqual(compression[AVVideoAllowFrameReorderingKey] as? Bool, true)
            XCTAssertEqual(
                compression[kVTCompressionPropertyKey_RealTime as String] as? Bool,
                true
            )
            XCTAssertEqual(
                compression[kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration as String] as? Int,
                1
            )
            XCTAssertEqual(color[AVVideoColorPrimariesKey] as? String, AVVideoColorPrimaries_ITU_R_709_2)
            XCTAssertEqual(color[AVVideoTransferFunctionKey] as? String, AVVideoTransferFunction_ITU_R_709_2)
            XCTAssertEqual(color[AVVideoYCbCrMatrixKey] as? String, AVVideoYCbCrMatrix_ITU_R_709_2)
            XCTAssertEqual(configuration.videoInputExpectsMediaDataInRealTime, true)
            XCTAssertEqual(configuration.audioInputExpectsMediaDataInRealTime, true)
            XCTAssertEqual(
                configuration.firstVideoFrameEncodeOptions[
                    kVTEncodeFrameOptionKey_ForceKeyFrame as String
                ] as? Bool,
                true
            )
            XCTAssertEqual(configuration.videoTransform, .identity)
            XCTAssertEqual(configuration.videoStabilizationMode, .off)
        }
    }

    func testVideoSourceSettingsLockEightBitNV12VideoRangeAndFixedFrameDuration() throws {
        for mode in RecordingVideoMode.allCases {
            let configuration = try selectedConfiguration(
                from: snapshot(supportedVideoModes: [mode])
            )
            let expectedFrameRate: Int32 = mode.is60FPS ? 60 : 30

            XCTAssertEqual(
                configuration.videoPixelBufferAttributes[kCVPixelBufferPixelFormatTypeKey as String] as? OSType,
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            )
            XCTAssertEqual(configuration.frameDuration, CMTime(value: 1, timescale: expectedFrameRate))
        }
    }

    func testVideoRateControlSettingsMatchSelectedMode() throws {
        for mode in RecordingVideoMode.allCases {
            let configuration = try selectedConfiguration(
                from: snapshot(supportedVideoModes: [mode])
            )
            let compression = try XCTUnwrap(
                configuration.videoOutputSettings[AVVideoCompressionPropertiesKey] as? [String: Any]
            )
            let expectedFrameRate = mode.is60FPS ? 60 : 30

            XCTAssertEqual(compression[AVVideoExpectedSourceFrameRateKey] as? Int, expectedFrameRate)
            switch configuration.rateControl {
            case let .constant(bitRate):
                XCTAssertEqual(
                    compression[kVTCompressionPropertyKey_ConstantBitRate as String] as? Int,
                    bitRate
                )
                XCTAssertNil(compression[AVVideoAverageBitRateKey])
                XCTAssertNil(compression[kVTCompressionPropertyKey_DataRateLimits as String])
            case let .constrainedVariable(averageBitRate, maximumBitRate, windowSeconds):
                XCTAssertEqual(compression[AVVideoAverageBitRateKey] as? Int, averageBitRate)
                XCTAssertEqual(
                    compression[kVTCompressionPropertyKey_DataRateLimits as String] as? [Int],
                    [maximumBitRate / 8, windowSeconds]
                )
                XCTAssertNil(compression[kVTCompressionPropertyKey_ConstantBitRate as String])
            }
        }
    }

    func testAudioAndContainerSettingsAreExact() throws {
        let configuration = try selectedConfiguration(from: snapshot())
        let audio = configuration.audioOutputSettings

        XCTAssertEqual(audio[AVFormatIDKey] as? AudioFormatID, kAudioFormatMPEG4AAC)
        XCTAssertEqual(audio[AVSampleRateKey] as? Double, 48_000)
        XCTAssertEqual(audio[AVNumberOfChannelsKey] as? Int, 1)
        XCTAssertEqual(audio[AVEncoderBitRateKey] as? Int, 128_000)
        XCTAssertEqual(
            audio[AVEncoderBitRateStrategyKey] as? String,
            AVAudioBitRateStrategy_Constant
        )
        XCTAssertEqual(configuration.videoTimeScale, 600)
        XCTAssertEqual(configuration.audioTimeScale, 48_000)
        XCTAssertEqual(configuration.movieFragmentInterval, CMTime(value: 5, timescale: 1))
        XCTAssertEqual(configuration.fileType, .mov)
    }

    func testSystemProbeSourceCannotActivateCaptureOrRequestPrivacyAccess() throws {
        let source = try String(contentsOf: capabilityServiceSourceURL, encoding: .utf8)
        let forbiddenAPIs = [
            "AVCaptureSession",
            "startRunning",
            "AVAudioSession",
            "setActive",
            "requestAccess",
            "requestRecordPermission"
        ]

        for forbiddenAPI in forbiddenAPIs {
            XCTAssertFalse(source.contains(forbiddenAPI), forbiddenAPI)
        }
    }

    private func snapshot(
        supportedVideoModes: Set<RecordingVideoMode> = Set(RecordingVideoMode.allCases),
        hasBuiltInMicrophone: Bool = true,
        supportsAACLC: Bool = true
    ) -> RecordingCapabilitySnapshot {
        RecordingCapabilitySnapshot(
            supportedVideoModes: supportedVideoModes,
            hasBuiltInMicrophone: hasBuiltInMicrophone,
            supportsAACLC: supportsAACLC
        )
    }

    private func selectedConfiguration(
        from snapshot: RecordingCapabilitySnapshot,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> RecordingConfiguration {
        switch RecordingConfigurationSelector.select(from: snapshot) {
        case let .supported(configuration):
            return configuration
        case .unavailable:
            XCTFail("Expected a supported configuration", file: file, line: line)
            throw SelectionError.unavailable
        }
    }

    private func assertUnavailable(
        _ selection: RecordingConfigurationSelection,
        equals expected: RecordingCapabilityResult,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        switch selection {
        case .supported:
            XCTFail("Expected unavailable selection", file: file, line: line)
        case let .unavailable(actual):
            assertCapabilityResult(actual, equals: expected, file: file, line: line)
        }
    }

    private func assertCapabilityResult(
        _ actual: RecordingCapabilityResult,
        equals expected: RecordingCapabilityResult,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        switch (actual, expected) {
        case (.supported, .supported),
             (.cameraUnavailable, .cameraUnavailable),
             (.microphoneUnavailable, .microphoneUnavailable):
            break
        default:
            XCTFail("Expected \(expected), got \(actual)", file: file, line: line)
        }
    }

    private var capabilityServiceSourceURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/Features/Recording/RecordingCapabilityService.swift")
    }
}

private enum SelectionError: Error {
    case unavailable
}

private struct RecordingCapabilityProbeStub: RecordingCapabilityProbing {
    let snapshot: RecordingCapabilitySnapshot

    func capabilitySnapshot() -> RecordingCapabilitySnapshot {
        snapshot
    }
}
