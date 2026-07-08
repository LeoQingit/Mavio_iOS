import XCTest
import UIKit
@testable import Mavio

final class MavioUITests: XCTestCase {
    private let designAssetNames = [
        MavioUI.Assets.loginRegistrationBackground,
        MavioUI.Assets.logo
    ]

    private let sansationFontFiles = [
        "Sansation-Regular.ttf",
        "Sansation-Bold.ttf",
        "Sansation-Italic.ttf",
        "Sansation-BoldItalic.ttf",
        "Sansation-Light.ttf",
        "Sansation-LightItalic.ttf"
    ]

    func testColorTokensMatchDesignSpec() {
        XCTAssertEqual(MavioUI.Colors.primaryHex, 0xCBFF3D)
        XCTAssertEqual(MavioUI.Colors.backgroundHex, 0x0C0C10)
        XCTAssertEqual(MavioUI.Colors.inputFillHex, 0x14141A)
        XCTAssertEqual(MavioUI.Colors.inputStrokeOpacity, 0.05)
        XCTAssertEqual(MavioUI.Colors.textPrimaryHex, 0xFFFFFF)
        XCTAssertEqual(MavioUI.Colors.textSecondaryHex, 0x727285)
        XCTAssertEqual(MavioUI.Colors.buttonTextHex, 0x1D1D1D)
        XCTAssertEqual(MavioUI.Colors.cardBackgroundHex, 0x15171D)
        XCTAssertEqual(MavioUI.Colors.dataHex, 0x627548)
    }

    func testTypographyTokensMatchDesignSpec() {
        XCTAssertEqual(MavioUI.Typography.FontName.inter, "Inter")
        XCTAssertEqual(MavioUI.Typography.FontName.sansation, "Sansation")
        XCTAssertEqual(MavioUI.Typography.Size.display, 26)
        XCTAssertEqual(MavioUI.Typography.Size.title, 24)
        XCTAssertEqual(MavioUI.Typography.Size.body, 16)
        XCTAssertEqual(MavioUI.Typography.Size.callout, 15)
        XCTAssertEqual(MavioUI.Typography.Size.subheadline, 14)
        XCTAssertEqual(MavioUI.Typography.Size.footnote, 13)
        XCTAssertEqual(MavioUI.Typography.Size.caption, 12)
        XCTAssertEqual(MavioUI.Typography.Size.captionSmall, 11)
    }

    func testDesignAssetsAreNamedForReuse() {
        XCTAssertEqual(MavioUI.Assets.loginRegistrationBackground, "login_registration_background")
        XCTAssertEqual(MavioUI.Assets.logo, "mavio_logo")
    }

    func testDesignAssetsAreBundled() {
        for assetName in designAssetNames {
            XCTAssertNotNil(UIImage(named: assetName), "\(assetName) should be available in Assets.xcassets")
        }
    }

    func testLoginRegistrationMetricsMatchDesignSpec() {
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonHorizontalPadding, 24)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonHeight, 56)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonCornerRadius, 30)
        XCTAssertEqual(LoginRegistrationView.Metrics.loginButtonBottomPadding, 40)
        XCTAssertEqual(LoginRegistrationView.Metrics.signupButtonBottomPadding, 16)
        XCTAssertEqual(LoginRegistrationView.Metrics.textHorizontalPadding, 32)
        XCTAssertEqual(LoginRegistrationView.Metrics.subtitleLineSpacing, 4)
        XCTAssertEqual(LoginRegistrationView.Metrics.subtitleBottomPadding, 32)
        XCTAssertEqual(LoginRegistrationView.Metrics.titleBottomPadding, 14)
        XCTAssertEqual(LoginRegistrationView.Metrics.logoBottomPadding, 36)
        XCTAssertEqual(LoginRegistrationView.Metrics.logoSize, 84)
        XCTAssertEqual(LoginRegistrationView.Metrics.signupShadowOpacity, 0.14)
        XCTAssertEqual(LoginRegistrationView.Metrics.signupShadowYOffset, 10)
        XCTAssertEqual(LoginRegistrationView.Metrics.signupShadowRadius, 32)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonWidth(in: 375), 327)
    }

    func testLoginRegistrationCopyMatchesDesignSpec() {
        XCTAssertEqual(LoginRegistrationView.Copy.title, "Skip the dead time.\nReview every clip faster.")
        XCTAssertEqual(
            LoginRegistrationView.Copy.subtitle,
            "Turn long tennis videos into easy-to-review clips, automatically."
        )
    }

    func testSansationFontsAreRegisteredInInfoPlist() throws {
        let plistURL = try XCTUnwrap(Bundle.main.url(forResource: "Info", withExtension: "plist"))
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])

        XCTAssertEqual(plist["UIAppFonts"] as? [String], sansationFontFiles)
    }

    func testSansationFontFilesAreBundled() {
        for fontFile in sansationFontFiles {
            XCTAssertNotNil(
                Bundle.main.url(forResource: fontFile, withExtension: nil),
                "\(fontFile) should be copied into the app bundle"
            )
        }
    }
}
