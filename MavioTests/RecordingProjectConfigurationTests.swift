import Foundation
import UIKit
import XCTest
@testable import Mavio

final class RecordingProjectConfigurationTests: XCTestCase {
    private let cameraPurpose = "Volosophy uses your camera to record tennis sessions for analysis."
    private let microphonePurpose = "Volosophy uses your microphone to detect ball hits and create clips from your tennis sessions."

    private let assets = [
        MavioUI.Assets.recordingGuideClose,
        MavioUI.Assets.recordingGuideNext,
        MavioUI.Assets.recordingGuideBack,
        MavioUI.Assets.recordingTripod,
        MavioUI.Assets.recordingHeightGood,
        MavioUI.Assets.recordingHeightBetter,
        MavioUI.Assets.recordingHeightOptimal,
        MavioUI.Assets.recordingHeightSuboptimal,
        MavioUI.Assets.recordingZoomGood,
        MavioUI.Assets.recordingZoomBetter,
        MavioUI.Assets.recordingZoomOptimal,
        MavioUI.Assets.recordingZoomSuboptimal,
        MavioUI.Assets.recordingReminderShade,
        MavioUI.Assets.recordingReminderFitnessFocus,
        MavioUI.Assets.recordingReminderLowPower,
        MavioUI.Assets.recordingGuideCamera
    ]

    func testCameraAndMicrophonePurposeStringsAreBundled() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String, cameraPurpose)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") as? String, microphonePurpose)
    }

    func testRecordingAssetsHaveStableSemanticNamesAndLoad() {
        XCTAssertEqual(MavioUI.Assets.recordingGuideClose, "recording_guide_close")
        XCTAssertEqual(MavioUI.Assets.recordingGuideNext, "recording_guide_next")
        XCTAssertEqual(MavioUI.Assets.recordingGuideBack, "recording_guide_back")
        XCTAssertEqual(MavioUI.Assets.recordingTripod, "recording_tripod")
        XCTAssertEqual(MavioUI.Assets.recordingHeightGood, "recording_height_good")
        XCTAssertEqual(MavioUI.Assets.recordingHeightBetter, "recording_height_better")
        XCTAssertEqual(MavioUI.Assets.recordingHeightOptimal, "recording_height_optimal")
        XCTAssertEqual(MavioUI.Assets.recordingHeightSuboptimal, "recording_height_suboptimal")
        XCTAssertEqual(MavioUI.Assets.recordingZoomGood, "recording_zoom_good")
        XCTAssertEqual(MavioUI.Assets.recordingZoomBetter, "recording_zoom_better")
        XCTAssertEqual(MavioUI.Assets.recordingZoomOptimal, "recording_zoom_optimal")
        XCTAssertEqual(MavioUI.Assets.recordingZoomSuboptimal, "recording_zoom_suboptimal")
        XCTAssertEqual(MavioUI.Assets.recordingReminderShade, "recording_reminder_shade")
        XCTAssertEqual(MavioUI.Assets.recordingReminderFitnessFocus, "recording_reminder_fitness_focus")
        XCTAssertEqual(MavioUI.Assets.recordingReminderLowPower, "recording_reminder_low_power")
        XCTAssertEqual(MavioUI.Assets.recordingGuideCamera, "recording_guide_camera")

        for asset in assets {
            XCTAssertNotNil(UIImage(named: asset), "\(asset) should be available in Assets.xcassets")
        }
    }

    func testRecordingAssetsDeclareEveryIOSScale() throws {
        let assetCatalog = repositoryRoot.appendingPathComponent("Mavio/Assets.xcassets")

        for asset in assets {
            let imageSet = assetCatalog.appendingPathComponent("\(asset).imageset")
            let contentsURL = imageSet.appendingPathComponent("Contents.json")
            let contentsData = try Data(contentsOf: contentsURL)
            let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: contentsData) as? [String: Any])
            let images = try XCTUnwrap(catalog["images"] as? [[String: String]])
            let scales = Set(images.compactMap { $0["scale"] })

            for (suffix, scale) in [(".png", "1x"), ("@2x.png", "2x"), ("@3x.png", "3x")] {
                XCTAssertTrue(scales.contains(scale))
                XCTAssertTrue(FileManager.default.fileExists(atPath: imageSet.appendingPathComponent("\(asset)\(suffix)").path))
            }
        }
    }

    func testRecordingDesignTokensMatchGuideSpecification() {
        XCTAssertEqual(RecordingDesign.Color.backgroundHex, 0x0C0C10)
        XCTAssertEqual(RecordingDesign.Color.reminderCardHex, 0x131317)
        XCTAssertEqual(RecordingDesign.Color.secondaryTextOpacity, 0.8)
        XCTAssertEqual(RecordingDesign.Color.controlBackgroundOpacity, 0.1)
        XCTAssertEqual(RecordingDesign.Color.controlPressedBackgroundOpacity, 0.18)
        XCTAssertEqual(RecordingDesign.Color.goodHex, 0xFFCC00)
        XCTAssertEqual(RecordingDesign.Color.betterHex, 0xFF9500)
        XCTAssertEqual(RecordingDesign.Color.optimalHex, 0x34C759)
        XCTAssertEqual(RecordingDesign.Color.suboptimalHex, 0x93E003)

        XCTAssertEqual(RecordingDesign.Typography.titleSize, 16)
        XCTAssertEqual(RecordingDesign.Typography.titleLineHeight, 19)
        XCTAssertEqual(RecordingDesign.Typography.skipSize, 14)
        XCTAssertEqual(RecordingDesign.Typography.skipLineHeight, 17)
        XCTAssertEqual(RecordingDesign.Typography.bodySize, 12)
        XCTAssertEqual(RecordingDesign.Typography.bodyLineHeight, 15)
        XCTAssertEqual(RecordingDesign.Typography.labelLineHeight, 16)

        XCTAssertEqual(RecordingDesign.Size.navigationControlDiameter, 56)
        XCTAssertEqual(RecordingDesign.Size.navigationIcon, 32)
        XCTAssertEqual(RecordingDesign.Size.tripod, CGSize(width: 300, height: 200))
        XCTAssertEqual(RecordingDesign.Size.guidelineImage, CGSize(width: 142, height: 110))
        XCTAssertEqual(RecordingDesign.Size.reminderCard, CGSize(width: 360, height: 218))
        XCTAssertEqual(RecordingDesign.Size.reminderIcon, 40)
        XCTAssertEqual(RecordingDesign.Size.finalActionDiameter, 80)

        XCTAssertEqual(RecordingDesign.Spacing.titleTopSafeArea, 38)
        XCTAssertEqual(RecordingDesign.Spacing.skipTopSafeArea, 70)
        XCTAssertEqual(RecordingDesign.Spacing.navigationHorizontalSafeEdge, 32)
        XCTAssertEqual(RecordingDesign.Spacing.guidelineImage, 7)
        XCTAssertEqual(RecordingDesign.Spacing.tripodCaptionTop, 24)
        XCTAssertEqual(RecordingDesign.Spacing.guidelineDescriptionTop, 23)
        XCTAssertEqual(RecordingDesign.Spacing.reminderCardCornerRadius, 16)
        XCTAssertEqual(RecordingDesign.Spacing.reminderIconLeading, 24)
        XCTAssertEqual(RecordingDesign.Spacing.reminderRowCenterSpacing, 62)
        XCTAssertEqual(RecordingDesign.Spacing.reminderIconTextGap, 24)

        XCTAssertEqual(RecordingDesign.Motion.controlPressedDuration, 0.1)
        XCTAssertEqual(RecordingDesign.Motion.guideTransitionDuration, 0.25)
        XCTAssertEqual(RecordingDesign.Motion.guideEnterFadeDuration, 0.2)
        XCTAssertEqual(RecordingDesign.Motion.guideExitFadeDuration, 0.2)
    }

    func testReleaseBuildSettingsGenerateCameraAndMicrophonePurposeStrings() throws {
        let project = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        let releaseRange = try XCTUnwrap(project.range(of: "A10000000000000000000019 /* Release */ = {"))
        let releaseSettings = String(project[releaseRange.lowerBound...]).prefix(2200)

        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_NSCameraUsageDescription = \"\(cameraPurpose)\";"))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_NSMicrophoneUsageDescription = \"\(microphonePurpose)\";"))
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
