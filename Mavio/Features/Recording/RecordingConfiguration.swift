import AVFoundation
import CoreMedia
import CoreVideo
import VideoToolbox

enum RecordingVideoMode: CaseIterable, Hashable, Sendable {
    case hevc1080p60CBR
    case hevc1080p60VBR
    case hevc1080p30CBR
    case hevc1080p30VBR

    var is60FPS: Bool {
        switch self {
        case .hevc1080p60CBR, .hevc1080p60VBR:
            true
        case .hevc1080p30CBR, .hevc1080p30VBR:
            false
        }
    }

    var frameRate: Int {
        is60FPS ? 60 : 30
    }

    var rateControl: RecordingRateControl {
        switch self {
        case .hevc1080p60CBR:
            .constant(bitRate: 16_000_000)
        case .hevc1080p60VBR:
            .constrainedVariable(
                averageBitRate: 16_000_000,
                maximumBitRate: 24_000_000,
                windowSeconds: 1
            )
        case .hevc1080p30CBR:
            .constant(bitRate: 10_000_000)
        case .hevc1080p30VBR:
            .constrainedVariable(
                averageBitRate: 10_000_000,
                maximumBitRate: 15_000_000,
                windowSeconds: 1
            )
        }
    }
}

enum RecordingRateControl: Equatable, Sendable {
    case constant(bitRate: Int)
    case constrainedVariable(
        averageBitRate: Int,
        maximumBitRate: Int,
        windowSeconds: Int
    )
}

struct RecordingCaptureFormatCriteria: Equatable, Hashable, Sendable {
    let width: Int32
    let height: Int32
    let mediaSubtype: OSType
    let colorSpace: AVCaptureColorSpace
    let frameRate: Int
}

struct RecordingConfiguration {
    let videoMode: RecordingVideoMode
    let captureFormat: RecordingCaptureFormatCriteria

    init(
        videoMode: RecordingVideoMode,
        captureFormat: RecordingCaptureFormatCriteria
    ) {
        self.videoMode = videoMode
        self.captureFormat = captureFormat
    }

    var rateControl: RecordingRateControl {
        videoMode.rateControl
    }

    var frameDuration: CMTime {
        CMTime(value: 1, timescale: CMTimeScale(videoMode.frameRate))
    }

    let videoInputExpectsMediaDataInRealTime = true
    let audioInputExpectsMediaDataInRealTime = true
    let videoTransform = CGAffineTransform.identity
    let videoStabilizationMode = AVCaptureVideoStabilizationMode.off
    let videoTimeScale: CMTimeScale = 600
    let audioTimeScale: CMTimeScale = 48_000
    let movieFragmentInterval = CMTime(value: 5, timescale: 1)
    let fileType = AVFileType.mov

    func markFirstVideoSampleForKeyFrame(_ sampleBuffer: CMSampleBuffer) {
        CMSetAttachment(
            sampleBuffer,
            key: kCMSampleBufferAttachmentKey_ForceKeyFrame,
            value: kCFBooleanTrue,
            attachmentMode: kCMAttachmentMode_ShouldPropagate
        )
    }

    var videoPixelBufferAttributes: [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String:
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
    }

    var videoOutputSettings: [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: 1_920,
            AVVideoHeightKey: 1_080,
            AVVideoAllowWideColorKey: false,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: videoCompressionProperties
        ]
    }

    var audioOutputSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000,
            AVEncoderBitRateStrategyKey: AVAudioBitRateStrategy_Constant
        ]
    }

    private var videoCompressionProperties: [String: Any] {
        var properties: [String: Any] = [
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main_AutoLevel as String,
            AVVideoExpectedSourceFrameRateKey: videoMode.frameRate,
            AVVideoAllowFrameReorderingKey: true,
            kVTCompressionPropertyKey_RealTime as String: true,
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration as String: 1
        ]

        switch rateControl {
        case let .constant(bitRate):
            properties[kVTCompressionPropertyKey_ConstantBitRate as String] = bitRate
        case let .constrainedVariable(averageBitRate, maximumBitRate, windowSeconds):
            properties[AVVideoAverageBitRateKey] = averageBitRate
            properties[kVTCompressionPropertyKey_DataRateLimits as String] = [
                maximumBitRate / 8,
                windowSeconds
            ]
        }
        return properties
    }
}

struct RecordingCapabilitySnapshot: Sendable {
    let videoFormatsByMode: [RecordingVideoMode: RecordingCaptureFormatCriteria]
    let hasBuiltInMicrophone: Bool
    let supportsAACLC: Bool

    var supportedVideoModes: Set<RecordingVideoMode> {
        Set(videoFormatsByMode.keys)
    }
}

enum RecordingConfigurationSelection {
    case supported(RecordingConfiguration)
    case unavailable(RecordingCapabilityResult)
}

enum RecordingConfigurationSelector {
    private static let fallbackOrder = [
        RecordingVideoMode.hevc1080p60CBR,
        .hevc1080p60VBR,
        .hevc1080p30CBR,
        .hevc1080p30VBR
    ]

    static func select(
        from snapshot: RecordingCapabilitySnapshot
    ) -> RecordingConfigurationSelection {
        guard let videoMode = fallbackOrder.first(where: snapshot.supportedVideoModes.contains),
              let captureFormat = snapshot.videoFormatsByMode[videoMode] else {
            return .unavailable(.cameraUnavailable)
        }
        guard snapshot.hasBuiltInMicrophone, snapshot.supportsAACLC else {
            return .unavailable(.microphoneUnavailable)
        }
        return .supported(
            RecordingConfiguration(
                videoMode: videoMode,
                captureFormat: captureFormat
            )
        )
    }
}
