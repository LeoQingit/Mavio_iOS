import CoreGraphics
import XCTest
@testable import Mavio

final class AlbumThumbnailLoaderTests: XCTestCase {
    func testTargetUsesCeiledPointSideTimesDisplayScale() {
        XCTAssertEqual(
            AlbumThumbnailTarget.pixelSize(cellPointSide: 119.2, displayScale: 3),
            CGSize(width: 358, height: 358)
        )
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 0, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: .infinity, displayScale: 3))
        XCTAssertNil(AlbumThumbnailTarget.pixelSize(cellPointSide: 120, displayScale: 0))
    }

    func testTargetRejectsOverflowAndUnderflow() {
        XCTAssertNil(
            AlbumThumbnailTarget.pixelSize(
                cellPointSide: .greatestFiniteMagnitude,
                displayScale: 2
            )
        )
        XCTAssertNil(
            AlbumThumbnailTarget.pixelSize(
                cellPointSide: .leastNonzeroMagnitude,
                displayScale: 0.5
            )
        )
    }

    func testKeyUsesTheExactNormalizedPixelSize() throws {
        let key = try XCTUnwrap(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: 358, height: 358)
            )
        )
        XCTAssertEqual(key.identifier, "asset")
        XCTAssertEqual(key.targetPixelSize, CGSize(width: 358, height: 358))
    }

    func testKeyRejectsEmptyIdentifierAndUnrepresentableDimensions() {
        XCTAssertNil(
            AlbumThumbnailKey(
                identifier: "",
                targetPixelSize: CGSize(width: 1, height: 1)
            )
        )
        XCTAssertNil(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: CGFloat.greatestFiniteMagnitude, height: 1)
            )
        )
    }

    func testKeyRoundsFractionalDimensionsUp() throws {
        let key = try XCTUnwrap(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: 1.1, height: 2.9)
            )
        )

        XCTAssertEqual(key.targetPixelSize, CGSize(width: 2, height: 3))
    }
}
