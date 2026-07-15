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

    func testCreditsCopyMatchesApprovedDesign() {
        XCTAssertEqual(CreditsView.Copy.navigationTitle, "Credits")
        XCTAssertEqual(CreditsView.Copy.summaryTitle, "Your Credits")
        XCTAssertEqual(
            CreditsView.Copy.descriptionLine1,
            "Earn credits by checking in daily and inviting friends."
        )
        XCTAssertEqual(
            CreditsView.Copy.descriptionLine2,
            "Spend them on premium features as they roll out."
        )
        XCTAssertEqual(CreditsView.Copy.cardTitle, "What credits unlock")
        XCTAssertEqual(CreditsView.Copy.historyTitle, "History")
    }

    func testCreditsMetricsMatchApprovedDesign() {
        XCTAssertEqual(CreditsView.Metrics.navigationHeight, 54)
        XCTAssertEqual(CreditsView.Metrics.navigationDividerHeight, 1)
        XCTAssertEqual(
            CreditsView.Metrics.navigationColor,
            .init(
                red: 18.0 / 255.0,
                green: 18.0 / 255.0,
                blue: 24.0 / 255.0,
                opacity: 0.90
            )
        )
        XCTAssertEqual(
            CreditsView.Metrics.dividerColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0.05)
        )
        XCTAssertEqual(
            CreditsView.Metrics.navigationFont,
            .init(role: .interRegular, size: 20)
        )
        XCTAssertEqual(CreditsView.Metrics.backHitSize, 44)
        XCTAssertEqual(CreditsView.Metrics.backIconSize, 20)
        XCTAssertEqual(CreditsView.Metrics.backVisualLeading, 24)
        XCTAssertEqual(CreditsView.Metrics.horizontalInset, 24)
        XCTAssertEqual(CreditsView.Metrics.letterSpacing, 0)
        XCTAssertEqual(CreditsView.Metrics.summaryTop, 16)
        XCTAssertEqual(CreditsView.Metrics.summaryTitleHeight, 15)
        XCTAssertEqual(
            CreditsView.Metrics.summaryFont,
            .init(role: .interMedium, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.balanceTop, 12)
        XCTAssertEqual(CreditsView.Metrics.balanceRowHeight, 40)
        XCTAssertEqual(CreditsView.Metrics.balanceIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.balanceSpacing, 6)
        XCTAssertEqual(
            CreditsView.Metrics.balanceFont,
            .init(role: .sansationBold, size: 36)
        )
        XCTAssertEqual(CreditsView.Metrics.descriptionTop, 12)
        XCTAssertEqual(CreditsView.Metrics.descriptionLineHeight, 16)
        XCTAssertEqual(
            CreditsView.Metrics.descriptionFont,
            .init(role: .interRegular, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.cardTop, 16)
        XCTAssertEqual(CreditsView.Metrics.cardHeight, 208)
        XCTAssertEqual(CreditsView.Metrics.cardOuterRadius, 12)
        XCTAssertEqual(CreditsView.Metrics.cardInnerRadius, 11)
        XCTAssertEqual(CreditsView.Metrics.cardBorderWidth, 1)
        XCTAssertEqual(
            CreditsView.Metrics.cardGradientStartColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0.05)
        )
        XCTAssertEqual(
            CreditsView.Metrics.cardGradientEndColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0)
        )
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartLocation, 0)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndLocation, 1)
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartX, 0.5)
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartY, 0)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndX, 1)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndY, 1)
        XCTAssertEqual(
            CreditsView.Metrics.cardFillColor,
            .init(red: 0.07, green: 0.07, blue: 0.09, opacity: 0.90)
        )
        XCTAssertEqual(CreditsView.Metrics.cardTitleTop, 12)
        XCTAssertEqual(CreditsView.Metrics.cardHorizontalInset, 16)
        XCTAssertEqual(CreditsView.Metrics.cardTitleHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.cardTitleFont,
            .init(role: .interSemibold, size: 14)
        )
        XCTAssertEqual(CreditsView.Metrics.firstBenefitTop, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitRowHeight, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitRowSpacing, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitIconTextSpacing, 8)
        XCTAssertEqual(
            CreditsView.Metrics.benefitFont,
            .init(role: .interRegular, size: 13)
        )
        XCTAssertEqual(CreditsView.Metrics.historyTop, 16)
        XCTAssertEqual(CreditsView.Metrics.historyTitleHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.historyTitleFont,
            .init(role: .interSemibold, size: 16)
        )
        XCTAssertEqual(CreditsView.Metrics.firstDateTop, 16)
        XCTAssertEqual(CreditsView.Metrics.dateHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.dateFont,
            .init(role: .interMedium, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.rowTop, 12)
        XCTAssertEqual(CreditsView.Metrics.rowHeight, 20)
        XCTAssertEqual(CreditsView.Metrics.nextDateTop, 24)
        XCTAssertEqual(CreditsView.Metrics.historyIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.historyIconTextSpacing, 8)
        XCTAssertEqual(
            CreditsView.Metrics.historyLabelFont,
            .init(role: .interRegular, size: 14)
        )
        XCTAssertEqual(
            CreditsView.Metrics.historyDeltaFont,
            .init(role: .sansationBold, size: 14)
        )
    }

    @MainActor
    func testInitialAndLoadedCreditsViewsHost() async {
        let calendar = Calendar.autoupdatingCurrent
        let source = CreditsDesignMockDataSource(calendar: calendar)
        let initialModel = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        )
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView(model: initialModel)
            }
        ).view)

        let loadedModel = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        )
        loadedModel.start()
        for _ in 0..<1_000 {
            if loadedModel.initialPhase == .loaded { break }
            await Task.yield()
        }
        XCTAssertEqual(loadedModel.initialPhase, .loaded)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView(model: loadedModel)
            }
        ).view)
    }
}
