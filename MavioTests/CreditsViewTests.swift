import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class CreditsViewTests: XCTestCase {
    private let assetNames = [
        MavioUI.Assets.creditBalanceSparkles,
        MavioUI.Assets.iconCreditUnlockAICoach,
        MavioUI.Assets.iconCreditUnlockHighlightReels,
        MavioUI.Assets.iconCreditUnlockCloudStorage,
        MavioUI.Assets.iconCreditUnlockSwagBox,
        MavioUI.Assets.iconCreditUnlockVolosMachine,
        MavioUI.Assets.iconCreditHistoryCheckIn,
        MavioUI.Assets.creditHistoryFriendJoined
    ]

    func testCreditsAssetNamesAreFeatureSpecific() {
        XCTAssertEqual(
            MavioUI.Assets.creditBalanceSparkles,
            "icon_credit_balance_sparkles"
        )
        XCTAssertEqual(
            MavioUI.Assets.creditHistoryFriendJoined,
            "icon_credit_history_friend_joined"
        )
        XCTAssertEqual(
            MavioUI.Assets.iconCreditHistoryCheckIn,
            "icon_credit_history_check_in"
        )
        XCTAssertNotEqual(
            MavioUI.Assets.creditBalanceSparkles,
            MavioUI.Assets.iconCreditsSparkles
        )
        XCTAssertNotEqual(
            MavioUI.Assets.creditHistoryFriendJoined,
            MavioUI.Assets.iconGiftMuted
        )
    }

    func testCreditsAssetsAreBundledAtSixteenPointLogicalSize() throws {
        for assetName in assetNames {
            let image = try XCTUnwrap(
                UIImage(named: assetName),
                "\(assetName) should be bundled"
            )
            XCTAssertEqual(image.size, CGSize(width: 16, height: 16))
        }
    }
}
