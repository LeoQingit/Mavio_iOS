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
        XCTAssertTrue(
            source.contains("        .ignoresSafeArea()\n        .preferredColorScheme(.dark)"),
            "The outer launch view must use full-screen geometry so its logo aligns with LaunchScreen.storyboard"
        )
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

    @MainActor
    func testFinalRenderingMatchesIndependentReferenceAcrossApprovedSizes() throws {
        for size in [
            CGSize(width: 375, height: 812),
            CGSize(width: 430, height: 932),
            CGSize(width: 812, height: 375)
        ] {
            let actual = try render(LaunchScreenView(), size: size)
            let reference = try render(ReferenceLaunchScreenView(size: size), size: size)
            let difference = try pixelDifference(actual, reference)

            XCTAssertLessThanOrEqual(
                difference.differentPixelCount,
                max(1, difference.pixelCount / 10_000),
                "\(size): \(difference.differentPixelCount)/\(difference.pixelCount) pixels differ; max channel delta \(difference.maximumChannelDelta)"
            )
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

    @MainActor
    private func render<Content: View>(_ content: Content, size: CGSize) throws -> CGImage {
        let renderer = ImageRenderer(
            content: content.frame(width: size.width, height: size.height)
        )
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 1
        renderer.isOpaque = true
        return try XCTUnwrap(renderer.uiImage?.cgImage)
    }

    private func pixelDifference(_ lhs: CGImage, _ rhs: CGImage) throws -> PixelDifference {
        XCTAssertEqual(lhs.width, rhs.width)
        XCTAssertEqual(lhs.height, rhs.height)
        let lhsPixels = try rgba8Pixels(of: lhs)
        let rhsPixels = try rgba8Pixels(of: rhs)
        var differentPixelCount = 0
        var maximumChannelDelta = 0

        for pixelStart in stride(from: 0, to: lhsPixels.count, by: 4) {
            var pixelDiffers = false
            for channel in pixelStart..<(pixelStart + 4) {
                let delta = abs(Int(lhsPixels[channel]) - Int(rhsPixels[channel]))
                maximumChannelDelta = max(maximumChannelDelta, delta)
                pixelDiffers = pixelDiffers || delta > 1
            }
            differentPixelCount += pixelDiffers ? 1 : 0
        }

        return PixelDifference(
            pixelCount: lhs.width * lhs.height,
            differentPixelCount: differentPixelCount,
            maximumChannelDelta: maximumChannelDelta
        )
    }

    private func rgba8Pixels(of image: CGImage) throws -> [UInt8] {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue |
            CGBitmapInfo.byteOrder32Big.rawValue

        try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress,
                    width: image.width,
                    height: image.height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                )
            )
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return pixels
    }
}

private struct ReferenceLaunchScreenView: View {
    let size: CGSize

    var body: some View {
        ZStack {
            Color.black

            Image("login_registration_background")
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()

            Image("launch_volosophy_logo")
                .resizable()
                .scaledToFit()
                .frame(width: 154, height: 112)
                .position(x: size.width / 2, y: size.height / 2 - 40)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .preferredColorScheme(.dark)
    }
}

private struct PixelDifference {
    let pixelCount: Int
    let differentPixelCount: Int
    let maximumChannelDelta: Int
}
