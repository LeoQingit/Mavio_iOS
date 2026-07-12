import CoreMedia
import XCTest
@testable import Mavio

final class ClipsFormattingTests: XCTestCase {
    func testTimeFormatsUseFlooredSecondsAndConfirmedUnits() {
        XCTAssertEqual(ClipsFormatting.timestamp(seconds: 65.99), "1:05")
        XCTAssertEqual(ClipsFormatting.timestamp(seconds: 3_665.9), "1:01:05")
        XCTAssertEqual(
            ClipsFormatting.clipDuration(CMTime(seconds: 65.99, preferredTimescale: 600)),
            "01:05"
        )
        XCTAssertEqual(
            ClipsFormatting.compactDuration(CMTime(seconds: 3_605, preferredTimescale: 600)),
            "1h5s"
        )
    }

    func testOrdinalsShotsAndReductionFollowClipsCopyRules() {
        XCTAssertEqual(ClipsFormatting.ordinal(4), "04")
        XCTAssertEqual(ClipsFormatting.ordinal(104), "104")
        XCTAssertEqual(ClipsFormatting.shots(1), "1 shot")
        XCTAssertEqual(ClipsFormatting.shots(0), "0 shots")
        XCTAssertEqual(
            ClipsFormatting.reviewReduction(
                original: CMTime(seconds: 100, preferredTimescale: 600),
                active: CMTime(seconds: 24.5, preferredTimescale: 600)
            ),
            76
        )
    }
}
