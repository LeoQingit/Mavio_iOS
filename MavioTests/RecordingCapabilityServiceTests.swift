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

    func testProbeRejectsWritableWriterCompatibleModesWhenExactValidatorRejects() throws {
        let validator = HEVCExactModeValidatorSpy(result: false)
        let capabilities = try encoderCapabilities()
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 30...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: validator,
            writerSettingsValidator: { _, _ in true }
        )

        let result = probe.capabilitySnapshot()

        XCTAssertTrue(result.supportedVideoModes.isEmpty)
        XCTAssertEqual(validator.requests.map(\.encoderID), Array(repeating: "test.hevc", count: 4))
        XCTAssertEqual(validator.requests.map(\.frameRate), [60, 60, 30, 30])
        XCTAssertEqual(
            validator.requests.map(\.rateControl),
            [
                .constant(bitRate: 16_000_000),
                .constrainedVariable(
                    averageBitRate: 16_000_000,
                    maximumBitRate: 24_000_000,
                    windowSeconds: 1
                ),
                .constant(bitRate: 10_000_000),
                .constrainedVariable(
                    averageBitRate: 10_000_000,
                    maximumBitRate: 15_000_000,
                    windowSeconds: 1
                )
            ]
        )
    }

    func testProbeIsSendableWithSendableInjectedClosures() throws {
        let capabilities = try encoderCapabilities()
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 60...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: HEVCExactModeValidatorSpy(result: true),
            writerSettingsValidator: { _, _ in true }
        )

        assertSendable(probe)
        XCTAssertEqual(probe.capabilitySnapshot().supportedVideoModes, [.hevc1080p60CBR])
    }

    func testProbeStopsAfterFirstFullySupportedFallbackMode() throws {
        let capabilities = try encoderCapabilities()
        let session = VTCompressionSessionStub()
        let sessionFactory = VTCompressionSessionFactoryStub(session: session)
        let writerValidator = WriterSettingsValidatorSpy(result: true)
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 30...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: VTCompressionSessionExactModeValidator(
                sessionFactory: sessionFactory
            ),
            writerSettingsValidator: writerValidator.validate
        )

        let result = probe.capabilitySnapshot()

        XCTAssertEqual(result.supportedVideoModes, [.hevc1080p60CBR])
        XCTAssertEqual(sessionFactory.requests.map(\.mode), [.hevc1080p60CBR])
        XCTAssertEqual(session.prepareCallCount, 1)
        XCTAssertEqual(writerValidator.mediaTypes.filter { $0 == .video }.count, 1)
        XCTAssertEqual(writerValidator.mediaTypes.filter { $0 == .audio }.count, 1)
    }

    func testProbeDoesNotValidateModesBelowFirstSuccessfulFallback() throws {
        let capabilities = try encoderCapabilities()
        let validator = HEVCExactModeValidatorSpy(results: [false, true, true])
        let writerValidator = WriterSettingsValidatorSpy(result: true)
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 30...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: validator,
            writerSettingsValidator: writerValidator.validate
        )

        let result = probe.capabilitySnapshot()

        XCTAssertEqual(result.supportedVideoModes, [.hevc1080p60VBR])
        XCTAssertEqual(
            validator.requests.map(\.mode),
            [.hevc1080p60CBR, .hevc1080p60VBR]
        )
        XCTAssertEqual(writerValidator.mediaTypes.filter { $0 == .video }.count, 2)
    }

    func testSelectedEncoderExplicitlyDisablingFrameReorderingRejectsEveryMode() throws {
        let validator = HEVCExactModeValidatorSpy(result: true)
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 30...60)]
            ),
            encoderCapabilities: {
                try! self.encoderCapabilities(supportsFrameReordering: false)
            },
            exactModeValidator: validator,
            writerSettingsValidator: { _, _ in true }
        )

        let result = probe.capabilitySnapshot()

        XCTAssertTrue(result.supportedVideoModes.isEmpty)
        XCTAssertTrue(validator.requests.isEmpty)
    }

    func testMissingFrameReorderingListValueDefaultsTrueButStillRequiresExactValidation() throws {
        let validator = HEVCExactModeValidatorSpy(result: false)
        let capabilities = try encoderCapabilities(supportsFrameReordering: nil)
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 60...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: validator,
            writerSettingsValidator: { _, _ in true }
        )

        let result = probe.capabilitySnapshot()

        XCTAssertTrue(capabilities.supportsFrameReordering)
        XCTAssertTrue(result.supportedVideoModes.isEmpty)
        XCTAssertEqual(validator.requests.map(\.frameRate), [60, 60])
    }

    func testMissingFrameReorderingListValueSupportsModesAfterExactValidationPasses() throws {
        let validator = HEVCExactModeValidatorSpy(result: true)
        let capabilities = try encoderCapabilities(supportsFrameReordering: nil)
        let probe = AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(
                formats: [validCaptureFormat(frameRateRange: 60...60)]
            ),
            encoderCapabilities: { capabilities },
            exactModeValidator: validator,
            writerSettingsValidator: { _, _ in true }
        )

        let result = probe.capabilitySnapshot()

        XCTAssertEqual(
            result.supportedVideoModes,
            [.hevc1080p60CBR]
        )
        XCTAssertEqual(validator.requests.map(\.frameRate), [60])
    }

    func testFrameReorderingMetadataRejectsNSNumberThatIsNotCFBoolean() {
        for malformedValue in [NSNumber(value: 0), NSNumber(value: 1)] {
            XCTAssertNil(
                makeEncoderCapabilities(
                    selectedFrameReorderingValue: malformedValue,
                    otherFrameReorderingValue: kCFBooleanTrue!
                )
            )
        }
    }

    func testSelectedEncoderIDAloneDeterminesFrameReorderingSupport() throws {
        let selectedTrue = try XCTUnwrap(
            makeEncoderCapabilities(
                selectedFrameReorderingValue: kCFBooleanTrue!,
                otherFrameReorderingValue: kCFBooleanFalse!
            )
        )
        let selectedFalse = try XCTUnwrap(
            makeEncoderCapabilities(
                selectedFrameReorderingValue: kCFBooleanFalse!,
                otherFrameReorderingValue: kCFBooleanTrue!
            )
        )

        XCTAssertTrue(selectedTrue.supportsFrameReordering)
        XCTAssertFalse(selectedFalse.supportsFrameReordering)
    }

    func testRearWideFormatRequiresVideoRangeNV12SRGBAndRequestedFixedRate() throws {
        let invalidFormats = [
            RecordingCaptureFormatDescriptor(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                supportedColorSpaces: [.sRGB],
                frameRateRanges: [30...60]
            ),
            RecordingCaptureFormatDescriptor(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
                supportedColorSpaces: [.HLG_BT2020],
                frameRateRanges: [30...60]
            ),
            RecordingCaptureFormatDescriptor(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                supportedColorSpaces: [.P3_D65],
                frameRateRanges: [30...60]
            ),
            validCaptureFormat(frameRateRange: 24...24)
        ]

        for format in invalidFormats {
            let result = try probe(formats: [format]).capabilitySnapshot()
            XCTAssertTrue(result.supportedVideoModes.isEmpty, "Unexpected support for \(format)")
        }
    }

    func testProbeCarriesExactCaptureFormatCriteriaIntoSelectedConfiguration() throws {
        let result = try probe(
            formats: [validCaptureFormat(frameRateRange: 30...60)]
        ).capabilitySnapshot()

        let configuration = try selectedConfiguration(from: result)

        XCTAssertEqual(
            configuration.captureFormat,
            RecordingCaptureFormatCriteria(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                automaticallyAdjustsVideoHDREnabled: false,
                videoHDREnabled: false,
                automaticallyConfiguresCaptureDeviceForWideColor: false,
                activeColorSpace: .sRGB,
                frameRate: 60
            )
        )
        XCTAssertFalse(configuration.automaticallyAdjustsVideoHDREnabled)
        XCTAssertFalse(configuration.videoHDREnabled)
        XCTAssertFalse(configuration.automaticallyConfiguresCaptureDeviceForWideColor)
        XCTAssertEqual(configuration.activeColorSpace, .sRGB)
    }

    func testSystemVTFactoryProvidesNonNilNoOpOutputCallback() {
        let creator = VTCompressionSessionCreatorSpy(
            status: kVTVideoEncoderNotAvailableNowErr
        )
        let factory = SystemVTCompressionSessionFactory(
            sessionCreator: creator.createSession
        )

        _ = factory.makeSession(for: validationRequest())

        let request = creator.onlyRequest
        XCTAssertNotNil(request.outputCallback as VTCompressionOutputCallback?)
        request.outputCallback(nil, nil, noErr, [], nil)
    }

    func testSystemWriterCompatibilityUsesQuickTimeContentTypeWithoutTemporaryURL() throws {
        let source = try String(
            contentsOf: task3ProductionSourceURLs[0],
            encoding: .utf8
        )

        XCTAssertTrue(source.contains("AVAssetWriter(contentType: .quickTimeMovie)"))
        XCTAssertFalse(source.contains("temporaryDirectory"))
        XCTAssertFalse(source.contains("AVAssetWriter(outputURL:"))
    }

    func testExactModeValidatorRejectsCreateSetAndReadStatuses() {
        let request = validationRequest()

        let createFailure = VTCompressionSessionFactoryStub(status: kVTVideoEncoderNotAvailableNowErr)
        XCTAssertFalse(
            VTCompressionSessionExactModeValidator(sessionFactory: createFailure).validate(request)
        )

        let setFailureSession = VTCompressionSessionStub()
        setFailureSession.setStatuses[.expectedFrameRate] = kVTPropertyNotSupportedErr
        XCTAssertFalse(
            VTCompressionSessionExactModeValidator(
                sessionFactory: VTCompressionSessionFactoryStub(session: setFailureSession)
            ).validate(request)
        )
        XCTAssertTrue(setFailureSession.invalidated)

        let readFailureSession = VTCompressionSessionStub()
        readFailureSession.copyStatuses[.constantBitRate] = kVTPropertyNotSupportedErr
        XCTAssertFalse(
            VTCompressionSessionExactModeValidator(
                sessionFactory: VTCompressionSessionFactoryStub(session: readFailureSession)
            ).validate(request)
        )
        XCTAssertTrue(readFailureSession.invalidated)
    }

    func testExactModeValidatorRejectsReadbackMismatch() {
        let session = VTCompressionSessionStub()
        session.copiedValues[.expectedFrameRate] = .integer(30)
        let validator = VTCompressionSessionExactModeValidator(
            sessionFactory: VTCompressionSessionFactoryStub(session: session)
        )

        XCTAssertFalse(validator.validate(validationRequest()))
        XCTAssertTrue(session.invalidated)
    }

    func testVTReadbackRejectsFractionalExactValues() {
        XCTAssertNil(
            VTCompressionPropertyValue.read(
                NSNumber(value: 60.5),
                as: .integer(60)
            )
        )
        XCTAssertNil(
            VTCompressionPropertyValue.read(
                [NSNumber(value: 3_000_000), NSNumber(value: 1.5)] as CFArray,
                as: .integerArray([3_000_000, 1])
            )
        )
    }

    func testExactModeValidatorRejectsPrepareFailure() {
        let session = VTCompressionSessionStub(prepareStatus: kVTVideoEncoderNotAvailableNowErr)
        let validator = VTCompressionSessionExactModeValidator(
            sessionFactory: VTCompressionSessionFactoryStub(session: session)
        )

        XCTAssertFalse(validator.validate(validationRequest()))
        XCTAssertTrue(session.invalidated)
    }

    func testExactModeValidatorSetsReadsAndPreparesCompleteVBRRequest() {
        let session = VTCompressionSessionStub()
        let validator = VTCompressionSessionExactModeValidator(
            sessionFactory: VTCompressionSessionFactoryStub(session: session)
        )
        let request = validationRequest(mode: .hevc1080p60VBR)

        XCTAssertTrue(validator.validate(request))
        XCTAssertEqual(
            session.setValues,
            [
                .profileLevel: .string(kVTProfileLevel_HEVC_Main_AutoLevel as String),
                .realTime: .boolean(true),
                .allowFrameReordering: .boolean(true),
                .expectedFrameRate: .integer(60),
                .maxKeyFrameIntervalDuration: .integer(1),
                .averageBitRate: .integer(16_000_000),
                .dataRateLimits: .integerArray([3_000_000, 1])
            ]
        )
        XCTAssertEqual(Set(session.copiedProperties), Set(session.setValues.keys))
        XCTAssertEqual(session.copyExpectations, session.setValues)
        XCTAssertEqual(session.prepareCallCount, 1)
        XCTAssertTrue(session.invalidated)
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
            XCTAssertEqual(configuration.videoTransform, .identity)
            XCTAssertEqual(configuration.videoStabilizationMode, .off)
        }
    }

    func testFirstVideoSampleUsesWriterConsumableForceKeyFrameAttachment() throws {
        let configuration = try selectedConfiguration(from: snapshot())
        let sampleBuffer = try makeVideoSampleBuffer()

        configuration.markFirstVideoSampleForKeyFrame(sampleBuffer)

        var attachmentMode = kCMAttachmentMode_ShouldNotPropagate
        XCTAssertEqual(
            CMGetAttachment(
                sampleBuffer,
                key: kCMSampleBufferAttachmentKey_ForceKeyFrame,
                attachmentModeOut: &attachmentMode
            ) as? Bool,
            true
        )
        XCTAssertEqual(attachmentMode, kCMAttachmentMode_ShouldPropagate)
        XCTAssertNil(
            CMGetAttachment(
                sampleBuffer,
                key: kVTEncodeFrameOptionKey_ForceKeyFrame,
                attachmentModeOut: nil
            )
        )

        for sourceURL in task3ProductionSourceURLs {
            let source = try String(contentsOf: sourceURL, encoding: .utf8)
            XCTAssertFalse(source.contains("kVTEncodeFrameOptionKey_ForceKeyFrame"))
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

    func testTask3ProductionBoundaryCannotActivateCaptureOrRequestPrivacyAccess() throws {
        let forbiddenAPIs = [
            "AVCaptureSession",
            "startRunning",
            "AVAudioSession",
            "setActive",
            "requestAccess",
            "requestRecordPermission"
        ]

        for sourceURL in task3ProductionSourceURLs {
            let source = try String(contentsOf: sourceURL, encoding: .utf8)
            for forbiddenAPI in forbiddenAPIs {
                XCTAssertFalse(source.contains(forbiddenAPI), "\(sourceURL.lastPathComponent): \(forbiddenAPI)")
            }
        }
    }

    private func snapshot(
        supportedVideoModes: Set<RecordingVideoMode> = Set(RecordingVideoMode.allCases),
        hasBuiltInMicrophone: Bool = true,
        supportsAACLC: Bool = true
    ) -> RecordingCapabilitySnapshot {
        RecordingCapabilitySnapshot(
            videoFormatsByMode: Dictionary(
                uniqueKeysWithValues: supportedVideoModes.map { mode in
                    (
                        mode,
                        RecordingCaptureFormatCriteria(
                            width: 1_920,
                            height: 1_080,
                            mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                            automaticallyAdjustsVideoHDREnabled: false,
                            videoHDREnabled: false,
                            automaticallyConfiguresCaptureDeviceForWideColor: false,
                            activeColorSpace: .sRGB,
                            frameRate: mode.frameRate
                        )
                    )
                }
            ),
            hasBuiltInMicrophone: hasBuiltInMicrophone,
            supportsAACLC: supportsAACLC
        )
    }

    private func probe(
        formats: [RecordingCaptureFormatDescriptor]
    ) throws -> AVRecordingCapabilityProbe {
        let capabilities = try encoderCapabilities()
        return AVRecordingCapabilityProbe(
            formatSource: RecordingCaptureFormatSourceStub(formats: formats),
            encoderCapabilities: { capabilities },
            exactModeValidator: HEVCExactModeValidatorSpy(result: true),
            writerSettingsValidator: { _, _ in true }
        )
    }

    private func validCaptureFormat(
        frameRateRange: ClosedRange<Double>
    ) -> RecordingCaptureFormatDescriptor {
        RecordingCaptureFormatDescriptor(
            width: 1_920,
            height: 1_080,
            mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            supportedColorSpaces: [.sRGB],
            frameRateRanges: [frameRateRange]
        )
    }

    private func encoderCapabilities(
        supportsFrameReordering: Bool? = true
    ) throws -> HEVCEncoderCapabilities {
        try XCTUnwrap(
            makeEncoderCapabilities(
                selectedFrameReorderingValue: supportsFrameReordering.map {
                    $0 ? kCFBooleanTrue! : kCFBooleanFalse!
                },
                otherFrameReorderingValue: kCFBooleanFalse!
            )
        )
    }

    private func makeEncoderCapabilities(
        selectedFrameReorderingValue: Any?,
        otherFrameReorderingValue: Any
    ) -> HEVCEncoderCapabilities? {
        var selectedEncoder: [String: Any] = [
            kVTVideoEncoderList_EncoderID as String: "test.hevc",
            kVTVideoEncoderList_CodecType as String: NSNumber(value: kCMVideoCodecType_HEVC)
        ]
        if let selectedFrameReorderingValue {
            selectedEncoder[kVTVideoEncoderList_SupportsFrameReordering as String] =
                selectedFrameReorderingValue
        }
        let otherEncoder: [String: Any] = [
            kVTVideoEncoderList_EncoderID as String: "other.hevc",
            kVTVideoEncoderList_CodecType as String: NSNumber(value: kCMVideoCodecType_HEVC),
            kVTVideoEncoderList_SupportsFrameReordering as String:
                otherFrameReorderingValue
        ]
        return HEVCEncoderCapabilities(
            encoderID: "test.hevc",
            supportedProperties: writableEncoderPropertyMetadata(),
            encoderList: [otherEncoder as NSDictionary, selectedEncoder as NSDictionary]
        )
    }

    private func writableEncoderPropertyMetadata() -> NSDictionary {
        let writable: [String: Any] = [
            kVTPropertyReadWriteStatusKey as String:
                kVTPropertyReadWriteStatus_ReadWrite as String
        ]
        let profile: [String: Any] = [
            kVTPropertyReadWriteStatusKey as String:
                kVTPropertyReadWriteStatus_ReadWrite as String,
            kVTPropertySupportedValueListKey as String: [
                kVTProfileLevel_HEVC_Main_AutoLevel as String
            ]
        ]
        let writableKeys = [
            kVTCompressionPropertyKey_ExpectedFrameRate,
            kVTCompressionPropertyKey_AllowFrameReordering,
            kVTCompressionPropertyKey_RealTime,
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration,
            kVTCompressionPropertyKey_ConstantBitRate,
            kVTCompressionPropertyKey_AverageBitRate,
            kVTCompressionPropertyKey_DataRateLimits
        ]
        var metadata: [String: Any] = [
            kVTCompressionPropertyKey_ProfileLevel as String: profile
        ]
        for key in writableKeys {
            metadata[key as String] = writable
        }
        return metadata as NSDictionary
    }

    private func validationRequest(
        mode: RecordingVideoMode = .hevc1080p60CBR
    ) -> HEVCEncoderValidationRequest {
        HEVCEncoderValidationRequest(
            encoderID: "test.hevc",
            configuration: RecordingConfiguration(
                videoMode: mode,
                captureFormat: RecordingCaptureFormatCriteria(
                    width: 1_920,
                    height: 1_080,
                    mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                    automaticallyAdjustsVideoHDREnabled: false,
                    videoHDREnabled: false,
                    automaticallyConfiguresCaptureDeviceForWideColor: false,
                    activeColorSpace: .sRGB,
                    frameRate: mode.frameRate
                )
            )
        )
    }

    private func makeVideoSampleBuffer() throws -> CMSampleBuffer {
        var pixelBuffer: CVPixelBuffer?
        XCTAssertEqual(
            CVPixelBufferCreate(
                kCFAllocatorDefault,
                16,
                16,
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                nil,
                &pixelBuffer
            ),
            kCVReturnSuccess
        )
        let imageBuffer = try XCTUnwrap(pixelBuffer)

        var formatDescription: CMVideoFormatDescription?
        XCTAssertEqual(
            CMVideoFormatDescriptionCreateForImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: imageBuffer,
                formatDescriptionOut: &formatDescription
            ),
            noErr
        )
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 60),
            presentationTimeStamp: .zero,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        XCTAssertEqual(
            CMSampleBufferCreateForImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: imageBuffer,
                dataReady: true,
                makeDataReadyCallback: nil,
                refcon: nil,
                formatDescription: try XCTUnwrap(formatDescription),
                sampleTiming: &timing,
                sampleBufferOut: &sampleBuffer
            ),
            noErr
        )
        return try XCTUnwrap(sampleBuffer)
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

    private func assertSendable<T: Sendable>(_: T) {}

    private var task3ProductionSourceURLs: [URL] {
        let recordingDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/Features/Recording")
        return [
            recordingDirectory.appendingPathComponent("RecordingCapabilityService.swift"),
            recordingDirectory.appendingPathComponent("RecordingConfiguration.swift")
        ]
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

private struct RecordingCaptureFormatSourceStub: RecordingCaptureFormatSourcing {
    let formats: [RecordingCaptureFormatDescriptor]
    var hasBuiltInMicrophone = true

    func rearWideFormats() -> [RecordingCaptureFormatDescriptor] {
        formats
    }
}

private final class HEVCExactModeValidatorSpy: HEVCExactModeValidating, @unchecked Sendable {
    private(set) var requests: [HEVCEncoderValidationRequest] = []
    private let results: [Bool]

    init(result: Bool) {
        results = [result]
    }

    init(results: [Bool]) {
        precondition(!results.isEmpty)
        self.results = results
    }

    func validate(_ request: HEVCEncoderValidationRequest) -> Bool {
        requests.append(request)
        return results[min(requests.count - 1, results.count - 1)]
    }
}

private final class WriterSettingsValidatorSpy: @unchecked Sendable {
    private let lock = NSLock()
    private var storedMediaTypes: [AVMediaType] = []
    private let result: Bool

    init(result: Bool) {
        self.result = result
    }

    var mediaTypes: [AVMediaType] {
        lock.lock()
        defer { lock.unlock() }
        return storedMediaTypes
    }

    func validate(_ outputSettings: [String: Any], for mediaType: AVMediaType) -> Bool {
        lock.lock()
        storedMediaTypes.append(mediaType)
        lock.unlock()
        return result
    }
}

private final class VTCompressionSessionCreatorSpy: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [VTCompressionSessionCreationRequest] = []
    private let status: OSStatus

    init(status: OSStatus) {
        self.status = status
    }

    var onlyRequest: VTCompressionSessionCreationRequest {
        lock.lock()
        defer { lock.unlock() }
        precondition(requests.count == 1)
        return requests[0]
    }

    func createSession(
        _ request: VTCompressionSessionCreationRequest
    ) -> (status: OSStatus, session: VTCompressionSession?) {
        lock.lock()
        requests.append(request)
        lock.unlock()
        return (status, nil)
    }
}

private final class VTCompressionSessionStub: VTCompressionSessionControlling {
    var setStatuses: [VTCompressionProperty: OSStatus] = [:]
    var copyStatuses: [VTCompressionProperty: OSStatus] = [:]
    var copiedValues: [VTCompressionProperty: VTCompressionPropertyValue] = [:]
    private(set) var setValues: [VTCompressionProperty: VTCompressionPropertyValue] = [:]
    private(set) var copiedProperties: [VTCompressionProperty] = []
    private(set) var copyExpectations: [VTCompressionProperty: VTCompressionPropertyValue] = [:]
    private(set) var prepareCallCount = 0
    private(set) var invalidated = false
    let prepareStatus: OSStatus

    init(prepareStatus: OSStatus = noErr) {
        self.prepareStatus = prepareStatus
    }

    func setProperty(
        _ property: VTCompressionProperty,
        value: VTCompressionPropertyValue
    ) -> OSStatus {
        let status = setStatuses[property] ?? noErr
        if status == noErr {
            setValues[property] = value
        }
        return status
    }

    func copyProperty(
        _ property: VTCompressionProperty,
        expectedValue: VTCompressionPropertyValue
    ) -> (status: OSStatus, value: VTCompressionPropertyValue?) {
        copiedProperties.append(property)
        copyExpectations[property] = expectedValue
        let status = copyStatuses[property] ?? noErr
        return (status, copiedValues[property] ?? setValues[property])
    }

    func prepareToEncodeFrames() -> OSStatus {
        prepareCallCount += 1
        return prepareStatus
    }

    func invalidate() {
        invalidated = true
    }
}

private final class VTCompressionSessionFactoryStub: VTCompressionSessionCreating, @unchecked Sendable {
    let status: OSStatus
    let session: (any VTCompressionSessionControlling)?
    private(set) var requests: [HEVCEncoderValidationRequest] = []

    init(
        status: OSStatus = noErr,
        session: (any VTCompressionSessionControlling)? = VTCompressionSessionStub()
    ) {
        self.status = status
        self.session = session
    }

    func makeSession(
        for request: HEVCEncoderValidationRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?) {
        requests.append(request)
        return (status, status == noErr ? session : nil)
    }
}
