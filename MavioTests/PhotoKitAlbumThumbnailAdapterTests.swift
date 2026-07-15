import Photos
import XCTest
@testable import Mavio

final class PhotoKitAlbumThumbnailAdapterTests: XCTestCase {
    func testGridConfigurationIsAsyncOpportunisticFastCurrentNetworkEnabledAspectFill() {
        let options = AlbumThumbnailRequestPolicy.makeOptions()

        XCTAssertFalse(options.isSynchronous)
        XCTAssertEqual(options.deliveryMode, .opportunistic)
        XCTAssertEqual(options.resizeMode, .fast)
        XCTAssertEqual(options.version, .current)
        XCTAssertTrue(options.isNetworkAccessAllowed)
        XCTAssertEqual(AlbumThumbnailRequestPolicy.contentMode, .aspectFill)
        XCTAssertEqual(AlbumThumbnailRequestPolicy.jpegCompressionQuality, 0.9)
    }
}
