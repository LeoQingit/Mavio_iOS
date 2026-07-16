import Foundation
import ImageIO
import XCTest

final class LaunchScreenConfigurationTests: XCTestCase {
    private let logoName = "launch_volosophy_logo"

    func testLaunchLogoDeclaresExactIOSScalesAndPixelSizes() throws {
        let imageSet = repositoryRoot
            .appendingPathComponent("Mavio/Assets.xcassets")
            .appendingPathComponent("\(logoName).imageset")
        let contents = try Data(contentsOf: imageSet.appendingPathComponent("Contents.json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: contents) as? [String: Any])
        let images = try XCTUnwrap(catalog["images"] as? [[String: String]])
        let expected = [
            ("launch_volosophy_logo.png", "1x", 154, 112),
            ("launch_volosophy_logo@2x.png", "2x", 308, 224),
            ("launch_volosophy_logo@3x.png", "3x", 462, 336)
        ]

        for (filename, scale, width, height) in expected {
            let rendition = try XCTUnwrap(images.first { $0["scale"] == scale })
            XCTAssertEqual(rendition["idiom"], "universal")
            XCTAssertEqual(rendition["filename"], filename)
            let source = try XCTUnwrap(
                CGImageSourceCreateWithURL(imageSet.appendingPathComponent(filename) as CFURL, nil)
            )
            let properties = try XCTUnwrap(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            )
            XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, width)
            XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, height)
        }
    }

    func testLaunchStoryboardUsesSharedBackgroundAndExactFullScreenConstraints() throws {
        let source = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/LaunchScreen.storyboard"),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("image=\"login_registration_background\""))
        XCTAssertTrue(source.contains("image=\"launch_volosophy_logo\""))
        XCTAssertTrue(source.contains("contentMode=\"scaleAspectFill\""))
        XCTAssertTrue(source.contains("clipsSubviews=\"YES\""))
        for identifier in [
            "launch-background-top", "launch-background-leading",
            "launch-background-trailing", "launch-background-bottom",
            "launch-logo-width", "launch-logo-height",
            "launch-logo-center-x", "launch-logo-center-y"
        ] {
            XCTAssertTrue(source.contains("identifier=\"\(identifier)\""), identifier)
        }
        XCTAssertTrue(source.contains("constant=\"154\" identifier=\"launch-logo-width\""))
        XCTAssertTrue(source.contains("constant=\"112\" identifier=\"launch-logo-height\""))
        XCTAssertTrue(source.contains("constant=\"-40\" identifier=\"launch-logo-center-y\""))
        XCTAssertFalse(source.localizedCaseInsensitiveContains("home indicator"))
        XCTAssertFalse(source.contains("image=\"status_bar"))
    }

    func testDebugAndReleaseReferenceCompiledLaunchStoryboardAndLightStatusBar() throws {
        let debugData = try Data(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/Info-Debug.plist")
        )
        let debug = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: debugData, format: nil) as? [String: Any]
        )
        XCTAssertEqual(debug["UILaunchStoryboardName"] as? String, "LaunchScreen")
        XCTAssertEqual(debug["UIStatusBarStyle"] as? String, "UIStatusBarStyleLightContent")

        let project = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        let releaseStart = try XCTUnwrap(project.range(of: "A10000000000000000000019 /* Release */ = {"))
        let releaseSettings = String(project[releaseStart.lowerBound...].prefix(2600))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UILaunchStoryboardName = LaunchScreen;"))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleLightContent;"))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UILaunchScreen_Generation = NO;"))
    }

    func testLaunchReusesOnlyLoginRegistrationBackground() throws {
        let assets = repositoryRoot.appendingPathComponent("Mavio/Assets.xcassets")
        let names = try FileManager.default.contentsOfDirectory(atPath: assets.path)
        XCTAssertEqual(names.filter { $0 == "login_registration_background.imageset" }.count, 1)
        XCTAssertTrue(names.filter {
            $0.localizedCaseInsensitiveContains("launch") &&
            $0.localizedCaseInsensitiveContains("background")
        }.isEmpty)
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
