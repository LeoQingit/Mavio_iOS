import AVFoundation
import CoreMedia
import VideoToolbox

protocol RecordingCapabilityProbing: Sendable {
    func capabilitySnapshot() -> RecordingCapabilitySnapshot
}

struct RecordingCapabilityService: RecordingCapabilityChecking {
    private let probe: any RecordingCapabilityProbing

    init(probe: any RecordingCapabilityProbing = AVRecordingCapabilityProbe()) {
        self.probe = probe
    }

    func checkCapability() async -> RecordingCapabilityResult {
        switch RecordingConfigurationSelector.select(from: probe.capabilitySnapshot()) {
        case .supported:
            .supported
        case let .unavailable(result):
            result
        }
    }
}

struct AVRecordingCapabilityProbe: RecordingCapabilityProbing {
    func capabilitySnapshot() -> RecordingCapabilitySnapshot {
        let supportedFrameRates = rearWideSupportedFrameRates()
        let encoder = HEVCEncoderCapabilities()
        let supportedVideoModes = Set(
            RecordingVideoMode.allCases.filter { mode in
                supportedFrameRates.contains(mode.frameRate)
                    && encoder.supports(mode: mode)
                    && writerCanApply(
                        RecordingConfiguration(videoMode: mode).videoOutputSettings,
                        for: .video
                    )
            }
        )

        return RecordingCapabilitySnapshot(
            supportedVideoModes: supportedVideoModes,
            hasBuiltInMicrophone: AVCaptureDevice.default(
                .microphone,
                for: .audio,
                position: .unspecified
            ) != nil,
            supportsAACLC: writerCanApply(
                RecordingConfiguration(videoMode: .hevc1080p30VBR).audioOutputSettings,
                for: .audio
            )
        )
    }

    private func rearWideSupportedFrameRates() -> Set<Int> {
        guard let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            return []
        }

        return Set([30, 60].filter { frameRate in
            camera.formats.contains { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                guard dimensions.width == 1_920, dimensions.height == 1_080 else {
                    return false
                }
                return format.videoSupportedFrameRateRanges.contains { range in
                    range.minFrameRate <= Double(frameRate)
                        && range.maxFrameRate >= Double(frameRate)
                }
            }
        })
    }

    private func writerCanApply(
        _ outputSettings: [String: Any],
        for mediaType: AVMediaType
    ) -> Bool {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mov")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else {
            return false
        }
        return writer.canApply(outputSettings: outputSettings, forMediaType: mediaType)
    }
}

private struct HEVCEncoderCapabilities {
    private let supportedProperties: NSDictionary?

    init() {
        var properties: CFDictionary?
        let status = VTCopySupportedPropertyDictionaryForEncoder(
            width: 1_920,
            height: 1_080,
            codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: nil,
            encoderIDOut: nil,
            supportedPropertiesOut: &properties
        )
        if status == noErr, let properties {
            supportedProperties = properties as NSDictionary
        } else {
            supportedProperties = nil
        }
    }

    func supports(mode: RecordingVideoMode) -> Bool {
        guard supportsProfile(kVTProfileLevel_HEVC_Main_AutoLevel) else {
            return false
        }

        let commonProperties = [
            kVTCompressionPropertyKey_ProfileLevel,
            kVTCompressionPropertyKey_ExpectedFrameRate,
            kVTCompressionPropertyKey_AllowFrameReordering,
            kVTCompressionPropertyKey_RealTime,
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration
        ]
        guard commonProperties.allSatisfy(supportsWritableProperty) else {
            return false
        }

        switch mode.rateControl {
        case .constant:
            return supportsWritableProperty(kVTCompressionPropertyKey_ConstantBitRate)
        case .constrainedVariable:
            return supportsWritableProperty(kVTCompressionPropertyKey_AverageBitRate)
                && supportsWritableProperty(kVTCompressionPropertyKey_DataRateLimits)
        }
    }

    private func supportsProfile(_ profile: CFString) -> Bool {
        guard let metadata = propertyMetadata(for: kVTCompressionPropertyKey_ProfileLevel),
              let values = metadata.object(forKey: kVTPropertySupportedValueListKey) as? [Any] else {
            return false
        }
        return values.contains { ($0 as? String) == (profile as String) }
    }

    private func supportsWritableProperty(_ key: CFString) -> Bool {
        guard let metadata = propertyMetadata(for: key),
              let status = metadata.object(forKey: kVTPropertyReadWriteStatusKey) as? String else {
            return false
        }
        return status == (kVTPropertyReadWriteStatus_ReadWrite as String)
    }

    private func propertyMetadata(for key: CFString) -> NSDictionary? {
        supportedProperties?.object(forKey: key) as? NSDictionary
    }
}
