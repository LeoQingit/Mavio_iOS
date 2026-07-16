import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class LaunchScreenViewTests: XCTestCase {
    func testMetricsUseFullScreenCenterMinusFortyAcrossOrientations() {
        XCTAssertEqual(LaunchScreenView.Metrics.logoSize, CGSize(width: 154, height: 112))
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 375, height: 812)),
            CGPoint(x: 187.5, y: 366)
        )
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 430, height: 932)),
            CGPoint(x: 215, y: 426)
        )
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 812, height: 375)),
            CGPoint(x: 406, y: 147.5)
        )
    }

    func testLaunchViewUsesSharedBackgroundCompleteLogoAndExactFrames() throws {
        XCTAssertEqual(MavioUI.Assets.launchVolosophyLogo, "launch_volosophy_logo")
        XCTAssertEqual(
            UIImage(named: MavioUI.Assets.launchVolosophyLogo)?.size,
            CGSize(width: 154, height: 112)
        )
        let source = try launchSource()
        XCTAssertTrue(source.contains("Image(MavioUI.Assets.loginRegistrationBackground)"))
        XCTAssertTrue(source.contains(".scaledToFill()"))
        XCTAssertTrue(source.contains(".clipped()"))
        XCTAssertTrue(source.contains(".ignoresSafeArea()"))
        XCTAssertTrue(source.contains("Image(MavioUI.Assets.launchVolosophyLogo)"))
        XCTAssertTrue(source.contains(".scaledToFit()"))
        XCTAssertTrue(source.contains("Metrics.logoSize.width"))
        XCTAssertTrue(source.contains("Metrics.logoSize.height"))
        XCTAssertTrue(source.contains(".position(Metrics.logoCenter(in: geometry.size))"))
        XCTAssertTrue(source.contains(".preferredColorScheme(.dark)"))
        XCTAssertFalse(source.contains("safeAreaInsets"))
    }

    @MainActor
    func testLaunchViewHostsAtApprovedPortraitAndLandscapeSizes() {
        for size in [CGSize(width: 375, height: 812), CGSize(width: 812, height: 375)] {
            let controller = UIHostingController(rootView: LaunchScreenView())
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.loadViewIfNeeded()
            controller.view.layoutIfNeeded()
            XCTAssertEqual(controller.view.bounds.size, size)
        }
    }

    private func launchSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("Mavio/App/LaunchScreenView.swift"),
            encoding: .utf8
        )
    }
}
