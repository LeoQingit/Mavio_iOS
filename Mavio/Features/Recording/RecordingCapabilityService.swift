import AVFoundation
import CoreMedia
import CoreVideo
import UniformTypeIdentifiers
import VideoToolbox

protocol RecordingCapabilityProbing: Sendable {
    func capabilitySnapshot() -> RecordingCapabilitySnapshot
}

struct RecordingCapabilityService: RecordingConfigurationChecking {
    private let probe: any RecordingCapabilityProbing

    init(probe: any RecordingCapabilityProbing = AVRecordingCapabilityProbe()) {
        self.probe = probe
    }

    func checkCapability() async -> RecordingCapabilityResult {
        switch await checkConfiguration() {
        case .supported:
            .supported
        case let .unavailable(result):
            result
        }
    }

    func checkConfiguration() async -> RecordingConfigurationSelection {
        RecordingConfigurationSelector.select(from: probe.capabilitySnapshot())
    }
}

struct RecordingCaptureFormatDescriptor: Equatable, Sendable {
    let width: Int32
    let height: Int32
    let mediaSubtype: OSType
    let supportedColorSpaces: Set<AVCaptureColorSpace>
    let frameRateRanges: [ClosedRange<Double>]

    func criteria(for frameRate: Int) -> RecordingCaptureFormatCriteria? {
        guard width == 1_920,
              height == 1_080,
              mediaSubtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              supportedColorSpaces.contains(.sRGB),
              frameRateRanges.contains(where: { $0.contains(Double(frameRate)) }) else {
            return nil
        }
        return RecordingCaptureFormatCriteria(
            width: width,
            height: height,
            mediaSubtype: mediaSubtype,
            automaticallyAdjustsVideoHDREnabled: false,
            videoHDREnabled: false,
            automaticallyConfiguresCaptureDeviceForWideColor: false,
            activeColorSpace: .sRGB,
            frameRate: frameRate
        )
    }
}

protocol RecordingCaptureFormatSourcing: Sendable {
    var hasBuiltInMicrophone: Bool { get }
    func rearWideFormats() -> [RecordingCaptureFormatDescriptor]
}

struct AVRecordingCaptureFormatSource: RecordingCaptureFormatSourcing {
    var hasBuiltInMicrophone: Bool {
        AVCaptureDevice.default(
            .microphone,
            for: .audio,
            position: .unspecified
        ) != nil
    }

    func rearWideFormats() -> [RecordingCaptureFormatDescriptor] {
        guard let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            return []
        }

        return camera.formats.map { format in
            let description = format.formatDescription
            let dimensions = CMVideoFormatDescriptionGetDimensions(description)
            return RecordingCaptureFormatDescriptor(
                width: dimensions.width,
                height: dimensions.height,
                mediaSubtype: CMFormatDescriptionGetMediaSubType(description),
                supportedColorSpaces: Set(format.supportedColorSpaces),
                frameRateRanges: format.videoSupportedFrameRateRanges.map {
                    $0.minFrameRate...$0.maxFrameRate
                }
            )
        }
    }
}

struct AVRecordingCapabilityProbe: RecordingCapabilityProbing {
    typealias EncoderCapabilitiesProvider = @Sendable () -> HEVCEncoderCapabilities?
    typealias WriterSettingsValidator = @Sendable ([String: Any], AVMediaType) -> Bool

    private let formatSource: any RecordingCaptureFormatSourcing
    private let encoderCapabilities: EncoderCapabilitiesProvider
    private let exactModeValidator: any HEVCExactModeValidating
    private let writerSettingsValidator: WriterSettingsValidator

    init() {
        formatSource = AVRecordingCaptureFormatSource()
        encoderCapabilities = { Self.copyHEVCEncoderCapabilities() }
        exactModeValidator = VTCompressionSessionExactModeValidator()
        writerSettingsValidator = { settings, mediaType in
            Self.writerCanApply(settings, for: mediaType)
        }
    }

    init(
        formatSource: any RecordingCaptureFormatSourcing,
        encoderCapabilities: @escaping EncoderCapabilitiesProvider,
        exactModeValidator: any HEVCExactModeValidating,
        writerSettingsValidator: @escaping WriterSettingsValidator
    ) {
        self.formatSource = formatSource
        self.encoderCapabilities = encoderCapabilities
        self.exactModeValidator = exactModeValidator
        self.writerSettingsValidator = writerSettingsValidator
    }

    func capabilitySnapshot() -> RecordingCapabilitySnapshot {
        let formats = formatSource.rearWideFormats()
        let encoder = encoderCapabilities()
        var videoFormatsByMode: [RecordingVideoMode: RecordingCaptureFormatCriteria] = [:]

        if let encoder, encoder.supportsFrameReordering {
            for mode in RecordingVideoMode.fallbackOrder {
                guard let captureFormat = formats.lazy.compactMap({
                          $0.criteria(for: mode.frameRate)
                      }).first else {
                    continue
                }
                let configuration = RecordingConfiguration(
                    videoMode: mode,
                    captureFormat: captureFormat
                )
                let validationRequest = HEVCEncoderValidationRequest(
                    encoderID: encoder.encoderID,
                    configuration: configuration
                )
                guard encoder.supports(configuration: configuration),
                      writerSettingsValidator(configuration.videoOutputSettings, .video),
                      exactModeValidator.validate(validationRequest) else {
                    continue
                }
                videoFormatsByMode[mode] = captureFormat
                break
            }
        }

        let audioConfiguration = RecordingConfiguration(
            videoMode: .hevc1080p30VBR,
            captureFormat: RecordingCaptureFormatCriteria(
                width: 1_920,
                height: 1_080,
                mediaSubtype: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                automaticallyAdjustsVideoHDREnabled: false,
                videoHDREnabled: false,
                automaticallyConfiguresCaptureDeviceForWideColor: false,
                activeColorSpace: .sRGB,
                frameRate: 30
            )
        )

        return RecordingCapabilitySnapshot(
            videoFormatsByMode: videoFormatsByMode,
            hasBuiltInMicrophone: formatSource.hasBuiltInMicrophone,
            supportsAACLC: writerSettingsValidator(
                audioConfiguration.audioOutputSettings,
                .audio
            )
        )
    }

    private static func writerCanApply(
        _ outputSettings: [String: Any],
        for mediaType: AVMediaType
    ) -> Bool {
        let writer = AVAssetWriter(contentType: .quickTimeMovie)
        return writer.canApply(outputSettings: outputSettings, forMediaType: mediaType)
    }

    private static func copyHEVCEncoderCapabilities() -> HEVCEncoderCapabilities? {
        var encoderID: CFString?
        var properties: CFDictionary?
        let propertiesStatus = VTCopySupportedPropertyDictionaryForEncoder(
            width: 1_920,
            height: 1_080,
            codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: nil,
            encoderIDOut: &encoderID,
            supportedPropertiesOut: &properties
        )
        guard propertiesStatus == noErr, let encoderID, let properties else {
            return nil
        }

        var encoderList: CFArray?
        let listStatus = VTCopyVideoEncoderList(nil, &encoderList)
        guard listStatus == noErr,
              let encoders = encoderList as? [NSDictionary] else {
            return nil
        }
        return HEVCEncoderCapabilities(
            encoderID: encoderID as String,
            supportedProperties: properties as NSDictionary,
            encoderList: encoders
        )
    }
}

struct HEVCEncoderCapabilities: Sendable {
    let encoderID: String
    let supportsFrameReordering: Bool
    private let supportedProfiles: Set<String>
    private let writableProperties: Set<String>

    init?(
        encoderID: String,
        supportedProperties: NSDictionary,
        encoderList: [NSDictionary]
    ) {
        guard let selectedEncoder = encoderList.first(where: {
            ($0.object(forKey: kVTVideoEncoderList_EncoderID) as? String) == encoderID
        }),
        let codecType = selectedEncoder.object(
            forKey: kVTVideoEncoderList_CodecType
        ) as? NSNumber,
        codecType.uint32Value == kCMVideoCodecType_HEVC,
        let profileMetadata = supportedProperties.object(
            forKey: kVTCompressionPropertyKey_ProfileLevel
        ) as? NSDictionary,
        let profiles = profileMetadata.object(
            forKey: kVTPropertySupportedValueListKey
        ) as? [String] else {
            return nil
        }

        if let value = selectedEncoder.object(
            forKey: kVTVideoEncoderList_SupportsFrameReordering
        ) {
            let cfValue = value as CFTypeRef
            guard CFGetTypeID(cfValue) == CFBooleanGetTypeID() else {
                return nil
            }
            supportsFrameReordering = CFEqual(cfValue, kCFBooleanTrue)
        } else {
            supportsFrameReordering = true
        }

        self.encoderID = encoderID
        supportedProfiles = Set(profiles)
        writableProperties = Set(
            supportedProperties.compactMap { key, value in
                guard let key = key as? String,
                      let metadata = value as? NSDictionary,
                      let status = metadata.object(
                          forKey: kVTPropertyReadWriteStatusKey
                      ) as? String,
                      status == (kVTPropertyReadWriteStatus_ReadWrite as String) else {
                    return nil
                }
                return key
            }
        )
    }

    func supports(configuration: RecordingConfiguration) -> Bool {
        guard supportedProfiles.contains(
            kVTProfileLevel_HEVC_Main_AutoLevel as String
        ) else {
            return false
        }

        return configuration.videoEncoderProperties.allSatisfy { property, _ in
            writableProperties.contains(property.key as String)
        }
    }
}

protocol HEVCExactModeValidating: Sendable {
    func validate(_ request: HEVCEncoderValidationRequest) -> Bool
}

struct HEVCEncoderValidationRequest: Sendable {
    let encoderID: String
    let configuration: RecordingConfiguration

    var mode: RecordingVideoMode {
        configuration.videoMode
    }

    var captureFormat: RecordingCaptureFormatCriteria {
        configuration.captureFormat
    }

    var frameRate: Int {
        mode.frameRate
    }

    var rateControl: RecordingRateControl {
        mode.rateControl
    }

    var properties: [(VTCompressionProperty, VTCompressionPropertyValue)] {
        configuration.videoEncoderProperties
    }
}

enum VTCompressionProperty: Hashable, Sendable {
    case profileLevel
    case realTime
    case allowFrameReordering
    case expectedFrameRate
    case maxKeyFrameIntervalDuration
    case constantBitRate
    case averageBitRate
    case dataRateLimits

    var key: CFString {
        switch self {
        case .profileLevel:
            kVTCompressionPropertyKey_ProfileLevel
        case .realTime:
            kVTCompressionPropertyKey_RealTime
        case .allowFrameReordering:
            kVTCompressionPropertyKey_AllowFrameReordering
        case .expectedFrameRate:
            kVTCompressionPropertyKey_ExpectedFrameRate
        case .maxKeyFrameIntervalDuration:
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration
        case .constantBitRate:
            kVTCompressionPropertyKey_ConstantBitRate
        case .averageBitRate:
            kVTCompressionPropertyKey_AverageBitRate
        case .dataRateLimits:
            kVTCompressionPropertyKey_DataRateLimits
        }
    }
}

enum VTCompressionPropertyValue: Equatable, Sendable {
    case boolean(Bool)
    case integer(Int)
    case string(String)
    case integerArray([Int])

    var cfValue: CFTypeRef {
        switch self {
        case let .boolean(value):
            value ? kCFBooleanTrue : kCFBooleanFalse
        case let .integer(value):
            NSNumber(value: value)
        case let .string(value):
            value as CFString
        case let .integerArray(values):
            values.map(NSNumber.init(value:)) as CFArray
        }
    }

    var writerValue: Any {
        switch self {
        case let .boolean(value):
            value
        case let .integer(value):
            value
        case let .string(value):
            value
        case let .integerArray(values):
            values
        }
    }

    static func read(
        _ value: CFTypeRef,
        as expected: VTCompressionPropertyValue
    ) -> VTCompressionPropertyValue? {
        switch expected {
        case .boolean:
            guard CFGetTypeID(value) == CFBooleanGetTypeID() else {
                return nil
            }
            return .boolean(CFEqual(value, kCFBooleanTrue))
        case let .integer(expectedValue):
            guard CFGetTypeID(value) == CFNumberGetTypeID(),
                  let number = value as? NSNumber,
                  number.doubleValue == Double(expectedValue) else {
                return nil
            }
            return .integer(expectedValue)
        case .string:
            guard CFGetTypeID(value) == CFStringGetTypeID(),
                  let string = value as? String else {
                return nil
            }
            return .string(string)
        case let .integerArray(expectedValues):
            guard let numbers = value as? [NSNumber],
                  numbers.count == expectedValues.count,
                  zip(numbers, expectedValues).allSatisfy({ number, expectedValue in
                      CFGetTypeID(number) == CFNumberGetTypeID()
                          && number.doubleValue == Double(expectedValue)
                  }) else {
                return nil
            }
            return .integerArray(expectedValues)
        }
    }
}

protocol VTCompressionSessionControlling: AnyObject {
    func setProperty(
        _ property: VTCompressionProperty,
        value: VTCompressionPropertyValue
    ) -> OSStatus
    func copyProperty(
        _ property: VTCompressionProperty,
        expectedValue: VTCompressionPropertyValue
    ) -> (status: OSStatus, value: VTCompressionPropertyValue?)
    func prepareToEncodeFrames() -> OSStatus
    func invalidate()
}

protocol VTCompressionSessionCreating: Sendable {
    func makeSession(
        for request: HEVCEncoderValidationRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?)
}

struct VTCompressionSessionExactModeValidator: HEVCExactModeValidating {
    private let sessionFactory: any VTCompressionSessionCreating

    init(
        sessionFactory: any VTCompressionSessionCreating = SystemVTCompressionSessionFactory()
    ) {
        self.sessionFactory = sessionFactory
    }

    func validate(_ request: HEVCEncoderValidationRequest) -> Bool {
        let creation = sessionFactory.makeSession(for: request)
        guard creation.status == noErr, let session = creation.session else {
            return false
        }
        defer { session.invalidate() }

        for (property, value) in request.properties {
            guard session.setProperty(property, value: value) == noErr else {
                return false
            }
        }
        guard session.prepareToEncodeFrames() == noErr else {
            return false
        }
        for (property, expectedValue) in request.properties {
            let readback = session.copyProperty(
                property,
                expectedValue: expectedValue
            )
            guard readback.status == noErr,
                  readback.value == expectedValue else {
                return false
            }
        }
        return true
    }
}

struct VTCompressionSessionCreationRequest {
    let width: Int32
    let height: Int32
    let codecType: CMVideoCodecType
    let encoderID: String
    let imageBufferMediaSubtype: OSType
    let outputCallback: VTCompressionOutputCallback
}

private let noOpVTCompressionOutputCallback: VTCompressionOutputCallback = {
    _, _, _, _, _ in
}

struct SystemVTCompressionSessionFactory: VTCompressionSessionCreating {
    typealias SessionCreator = @Sendable (
        VTCompressionSessionCreationRequest
    ) -> (status: OSStatus, session: VTCompressionSession?)

    private let sessionCreator: SessionCreator

    init() {
        sessionCreator = { request in
            Self.createSystemSession(request)
        }
    }

    init(sessionCreator: @escaping SessionCreator) {
        self.sessionCreator = sessionCreator
    }

    func makeSession(
        for request: HEVCEncoderValidationRequest
    ) -> (status: OSStatus, session: (any VTCompressionSessionControlling)?) {
        let creation = sessionCreator(
            VTCompressionSessionCreationRequest(
                width: request.captureFormat.width,
                height: request.captureFormat.height,
                codecType: kCMVideoCodecType_HEVC,
                encoderID: request.encoderID,
                imageBufferMediaSubtype: request.captureFormat.mediaSubtype,
                outputCallback: noOpVTCompressionOutputCallback
            )
        )
        guard creation.status == noErr, let session = creation.session else {
            return (creation.status, nil)
        }
        return (creation.status, SystemVTCompressionSession(session: session))
    }

    private static func createSystemSession(
        _ request: VTCompressionSessionCreationRequest
    ) -> (status: OSStatus, session: VTCompressionSession?) {
        let encoderSpecification = [
            kVTVideoEncoderSpecification_EncoderID as String: request.encoderID
        ] as CFDictionary
        let imageBufferAttributes = [
            kCVPixelBufferPixelFormatTypeKey as String: request.imageBufferMediaSubtype,
            kCVPixelBufferWidthKey as String: request.width,
            kCVPixelBufferHeightKey as String: request.height
        ] as CFDictionary
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: request.width,
            height: request.height,
            codecType: request.codecType,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: imageBufferAttributes,
            compressedDataAllocator: nil,
            outputCallback: request.outputCallback,
            refcon: nil,
            compressionSessionOut: &session
        )
        return (status, session)
    }
}

private final class SystemVTCompressionSession: VTCompressionSessionControlling {
    private let session: VTCompressionSession

    init(session: VTCompressionSession) {
        self.session = session
    }

    func setProperty(
        _ property: VTCompressionProperty,
        value: VTCompressionPropertyValue
    ) -> OSStatus {
        VTSessionSetProperty(session, key: property.key, value: value.cfValue)
    }

    func copyProperty(
        _ property: VTCompressionProperty,
        expectedValue: VTCompressionPropertyValue
    ) -> (status: OSStatus, value: VTCompressionPropertyValue?) {
        var unmanagedValue: Unmanaged<CFTypeRef>?
        let status = withUnsafeMutablePointer(to: &unmanagedValue) { pointer in
            VTSessionCopyProperty(
                session,
                key: property.key,
                allocator: kCFAllocatorDefault,
                valueOut: UnsafeMutableRawPointer(pointer)
            )
        }
        guard status == noErr, let unmanagedValue else {
            return (status, nil)
        }
        let value = unmanagedValue.takeRetainedValue()
        return (
            status,
            VTCompressionPropertyValue.read(value, as: expectedValue)
        )
    }

    func prepareToEncodeFrames() -> OSStatus {
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    func invalidate() {
        VTCompressionSessionInvalidate(session)
    }
}
