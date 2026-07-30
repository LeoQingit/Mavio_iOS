import XCTest
import UIKit
import SwiftUI
import CoreMedia
@testable import Mavio

final class MavioUITests: XCTestCase {
    private let designAssetNames = [
        MavioUI.Assets.loginRegistrationBackground,
        MavioUI.Assets.logo,
        MavioUI.Assets.iconNavBack,
        MavioUI.Assets.iconNavBackNavigation,
        MavioUI.Assets.iconInputUser,
        MavioUI.Assets.iconInputEmail,
        MavioUI.Assets.iconInputPassword,
        MavioUI.Assets.iconPasswordHidden,
        MavioUI.Assets.iconPasswordVisible,
        MavioUI.Assets.logoApple,
        MavioUI.Assets.iconGift,
        MavioUI.Assets.iconGiftMuted,
        MavioUI.Assets.iconClose,
        MavioUI.Assets.iconFullScreenClose,
        MavioUI.Assets.iconCheck,
        MavioUI.Assets.iconSuccessCheck,
        MavioUI.Assets.homeDefaultHeroPreview,
        MavioUI.Assets.iconUploadMuted,
        MavioUI.Assets.iconCamera,
        MavioUI.Assets.iconRetry,
        MavioUI.Assets.iconAnalysisWarning,
        MavioUI.Assets.iconAnalysisStepDetectingBallHitsComplete,
        MavioUI.Assets.iconAnalysisStepCreatingClipsComplete,
        MavioUI.Assets.iconAnalysisStepGeneratingSummaryComplete,
        MavioUI.Assets.iconAnalysisStepFinalizingResultsComplete,
        MavioUI.Assets.iconToastSuccess,
        MavioUI.Assets.iconTabHomeSelected,
        MavioUI.Assets.iconTabProfile,
        MavioUI.Assets.logoVolosophyWordmark,
        MavioUI.Assets.iconSparkles,
        MavioUI.Assets.avatarDefault,
        MavioUI.Assets.iconBetaMember,
        MavioUI.Assets.iconInfoMuted,
        MavioUI.Assets.iconCreditsSparkles,
        MavioUI.Assets.iconInviteCodeGiftMuted,
        MavioUI.Assets.iconRecordingTips,
        MavioUI.Assets.iconAboutInfo,
        MavioUI.Assets.iconTabHome,
        MavioUI.Assets.iconTabProfileSelected,
        MavioUI.Assets.signupSuccessBackground,
        MavioUI.Assets.iconRowDisclosure,
        MavioUI.Assets.iconCopy,
        MavioUI.Assets.iconLogout,
        MavioUI.Assets.iconClipPlay,
        MavioUI.Assets.iconClipPause,
        MavioUI.Assets.iconWatchOriginal,
        MavioUI.Assets.iconClipEmptyVideo,
        MavioUI.Assets.iconClipDownload,
        MavioUI.Assets.iconClipDownloadDisabled,
        MavioUI.Assets.iconClipStitch,
        MavioUI.Assets.iconClipStitchDisabled,
        MavioUI.Assets.iconClipDelete,
        MavioUI.Assets.iconClipDeleteDisabled,
        MavioUI.Assets.iconClipSelect,
        MavioUI.Assets.iconClipSelected,
        MavioUI.Assets.iconAlbumSelected,
        MavioUI.Assets.iconAlbumCloud,
        MavioUI.Assets.iconClipCancel,
        MavioUI.Assets.iconPlaybackSpeedSelected
    ]

    private let sansationFontFiles = [
        "Sansation-Regular.ttf",
        "Sansation-Bold.ttf",
        "Sansation-Italic.ttf",
        "Sansation-BoldItalic.ttf",
        "Sansation-Light.ttf",
        "Sansation-LightItalic.ttf"
    ]

    private let interFontFiles = [
        "Inter-VariableFont_opsz,wght.ttf",
        "Inter-Italic-VariableFont_opsz,wght.ttf"
    ]

    private var appFontFiles: [String] {
        sansationFontFiles + interFontFiles
    }

    func testClipsFeedbackLayerOrder() {
        XCTAssertLessThan(ClipsLayer.content.rawValue, ClipsLayer.feedback.rawValue)
        XCTAssertLessThan(ClipsLayer.feedback.rawValue, ClipsLayer.fullScreenPlayer.rawValue)
        XCTAssertLessThan(ClipsLayer.fullScreenPlayer.rawValue, ClipsLayer.confirmation.rawValue)
    }

    @MainActor
    func testCreditsNoticePollingIsActiveOnlyInAuthenticatedForegroundBranch() {
        XCTAssertEqual(
            ContentView.noticeSceneActivity(.active, branch: .networkWiring),
            .active
        )
        XCTAssertEqual(
            ContentView.noticeSceneActivity(.active, branch: .loginRequired),
            .inactive
        )
        XCTAssertEqual(
            ContentView.noticeSceneActivity(.background, branch: .networkWiring),
            .background
        )
    }

    func testEnteringClipsDismissesParentRecordingToast() {
        let sessionID = UUID()

        XCTAssertTrue(
            MainTabToastRoutePolicy.shouldDismissRecordingToast(
                entering: [.clips(sessionID)]
            )
        )
        XCTAssertFalse(
            MainTabToastRoutePolicy.shouldDismissRecordingToast(
                entering: [.analysis(sessionID)]
            )
        )
        XCTAssertFalse(
            MainTabToastRoutePolicy.shouldDismissRecordingToast(entering: [])
        )
    }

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
        XCTAssertEqual(MavioUI.Typography.FontName.interRegular, "Inter-Regular")
        XCTAssertEqual(MavioUI.Typography.FontName.interMedium, "Inter-Regular_Medium")
        XCTAssertEqual(MavioUI.Typography.FontName.interSemiBold, "Inter-Regular_SemiBold")
        XCTAssertEqual(MavioUI.Typography.FontName.interBold, "Inter-Regular_Bold")
        XCTAssertEqual(MavioUI.Typography.FontName.sansation, "Sansation")
        XCTAssertEqual(MavioUI.Typography.Size.display, 26)
        XCTAssertEqual(MavioUI.Typography.Size.largeTitle, 24)
        XCTAssertEqual(MavioUI.Typography.Size.title, 20)
        XCTAssertEqual(MavioUI.Typography.Size.headline, 18)
        XCTAssertEqual(MavioUI.Typography.Size.body, 16)
        XCTAssertEqual(MavioUI.Typography.Size.callout, 15)
        XCTAssertEqual(MavioUI.Typography.Size.subheadline, 14)
        XCTAssertEqual(MavioUI.Typography.Size.footnote, 13)
        XCTAssertEqual(MavioUI.Typography.Size.caption, 12)
        XCTAssertEqual(MavioUI.Typography.Size.overline, 11)
        XCTAssertEqual(MavioUI.Typography.Size.micro, 10)
        XCTAssertEqual(MavioUI.Typography.Size.nano, 9)
    }

    func testInterTypographyUsesPostScriptFontNames() {
        XCTAssertEqual(MavioUI.Typography.interFontName(), "Inter-Regular")
        XCTAssertEqual(MavioUI.Typography.interFontName(for: .regular), "Inter-Regular")
        XCTAssertEqual(MavioUI.Typography.interFontName(for: .medium), "Inter-Regular_Medium")
        XCTAssertEqual(MavioUI.Typography.interFontName(for: .semibold), "Inter-Regular_SemiBold")
        XCTAssertEqual(MavioUI.Typography.interFontName(for: .bold), "Inter-Regular_Bold")
    }

    func testDesignAssetsAreNamedForReuse() {
        XCTAssertEqual(MavioUI.Assets.loginRegistrationBackground, "login_registration_background")
        XCTAssertEqual(MavioUI.Assets.logo, "mavio_logo")
        XCTAssertEqual(MavioUI.Assets.iconNavBack, "icon_nav_back")
        XCTAssertEqual(MavioUI.Assets.iconNavBackNavigation, "icon_nav_back_navigation")
        XCTAssertNotEqual(MavioUI.Assets.iconNavBack, MavioUI.Assets.iconNavBackNavigation)
        XCTAssertEqual(
            UIImage(named: MavioUI.Assets.iconNavBackNavigation)?.size,
            CGSize(width: 20, height: 20)
        )
        XCTAssertEqual(MavioUI.Assets.iconInputUser, "icon_input_user")
        XCTAssertEqual(MavioUI.Assets.iconInputEmail, "icon_input_email")
        XCTAssertEqual(MavioUI.Assets.iconInputPassword, "icon_input_password")
        XCTAssertEqual(MavioUI.Assets.iconPasswordHidden, "icon_password_hidden")
        XCTAssertEqual(MavioUI.Assets.iconPasswordVisible, "icon_password_visible")
        XCTAssertEqual(MavioUI.Assets.logoApple, "logo_apple")
        XCTAssertEqual(MavioUI.Assets.iconGift, "icon_gift")
        XCTAssertEqual(MavioUI.Assets.iconGiftMuted, "icon_gift_muted")
        XCTAssertEqual(MavioUI.Assets.iconClose, "icon_close")
        XCTAssertEqual(MavioUI.Assets.iconFullScreenClose, "icon_full_screen_close")
        XCTAssertEqual(MavioUI.Assets.iconCheck, "icon_check")
        XCTAssertEqual(MavioUI.Assets.iconSuccessCheck, "icon_success_check")
        XCTAssertEqual(MavioUI.Assets.homeDefaultHeroPreview, "home_default_hero_preview")
        XCTAssertEqual(MavioUI.Assets.iconUploadMuted, "icon_upload_muted")
        XCTAssertEqual(MavioUI.Assets.iconCamera, "icon_camera")
        XCTAssertEqual(MavioUI.Assets.iconRetry, "icon_retry")
        XCTAssertEqual(MavioUI.Assets.iconAnalysisWarning, "icon_analysis_warning")
        XCTAssertEqual(MavioUI.Assets.iconToastSuccess, "icon_toast_success")
        XCTAssertEqual(MavioUI.Assets.iconTabHomeSelected, "icon_tab_home_selected")
        XCTAssertEqual(MavioUI.Assets.iconTabProfile, "icon_tab_profile")
        XCTAssertEqual(MavioUI.Assets.logoVolosophyWordmark, "logo_volosophy_wordmark")
        XCTAssertEqual(MavioUI.Assets.iconSparkles, "icon_sparkles")
        XCTAssertEqual(MavioUI.Assets.iconBetaMember, "icon_beta_member")
        XCTAssertEqual(MavioUI.Assets.iconInfoMuted, "icon_info_muted")
        XCTAssertEqual(MavioUI.Assets.iconCreditsSparkles, "icon_credits_sparkles")
        XCTAssertEqual(MavioUI.Assets.iconInviteCodeGiftMuted, "icon_invite_code_gift_muted")
        XCTAssertEqual(MavioUI.Assets.iconRecordingTips, "icon_recording_tips")
        XCTAssertEqual(MavioUI.Assets.iconAboutInfo, "icon_about_info")
        XCTAssertEqual(MavioUI.Assets.iconTabHome, "icon_tab_home")
        XCTAssertEqual(MavioUI.Assets.iconTabProfileSelected, "icon_tab_profile_selected")
        XCTAssertEqual(MavioUI.Assets.signupSuccessBackground, "signup_success_background")
        XCTAssertEqual(MavioUI.Assets.iconRowDisclosure, "icon_row_disclosure")
        XCTAssertEqual(MavioUI.Assets.iconCopy, "icon_copy")
        XCTAssertEqual(MavioUI.Assets.iconLogout, "icon_logout")
        XCTAssertEqual(MavioUI.Assets.iconClipPause, "icon_clip_pause")
        XCTAssertEqual(MavioUI.Assets.iconAlbumSelected, "icon_album_selected")
        XCTAssertEqual(MavioUI.Assets.iconAlbumCloud, "icon_album_cloud")
        XCTAssertEqual(MavioUI.Assets.iconClipCancel, "icon_clip_cancel")
    }

    func testClipPauseAssetContract() {
        XCTAssertNotNil(UIImage(named: MavioUI.Assets.iconClipPause))
        XCTAssertEqual(ClipVideoControlMetrics.iconSize, 14)
        XCTAssertEqual(ClipVideoControlMetrics.hitSize, 22)
    }

    func testDesignAssetsAreBundled() {
        for assetName in designAssetNames {
            XCTAssertNotNil(UIImage(named: assetName), "\(assetName) should be available in Assets.xcassets")
        }
    }

    func testToastLayoutMatchesApprovedGeometry() {
        XCTAssertEqual(MavioToastLayout.height, 36)
        XCTAssertEqual(MavioToastLayout.cornerRadius, 6)
        XCTAssertEqual(MavioToastLayout.iconSize, 16)
        XCTAssertEqual(MavioToastLayout.horizontalPadding, 12)
        XCTAssertEqual(MavioToastLayout.iconTextSpacing, 4)
        XCTAssertEqual(MavioToastLayout.fontSize, 14)
        XCTAssertEqual(MavioToastLayout.lineHeight, 16)
        XCTAssertEqual(MavioToastLayout.width(for: 100), 144)
    }

    func testToastDefaultAnchorIgnoresSafeArea() {
        let frame = MavioToastLayout.frame(
            screenSize: CGSize(width: 430, height: 932),
            textWidth: 100
        )

        XCTAssertEqual(frame.midX, 215)
        XCTAssertEqual(frame.maxY, 898)
    }

    func testGlobalToastTracksKeyboardAndKeepsTenPointGap() throws {
        let toastSource = try source(at: "Mavio/Design/MavioToast.swift")
        let rootSource = try source(at: "Mavio/App/ContentView.swift")

        XCTAssertTrue(rootSource.contains("keyboardWillChangeFrameNotification"))
        XCTAssertTrue(rootSource.contains("keyboardWillHideNotification"))
        XCTAssertTrue(rootSource.contains(".environment(\\.mavioKeyboardFrame, keyboardFrame)"))
        XCTAssertTrue(toastSource.contains("static let keyboardSpacing: CGFloat = 10"))
        XCTAssertTrue(toastSource.contains("@Environment(\\.mavioKeyboardFrame)"))
        let center = MavioToastLayout.center(
            screenSize: CGSize(width: 430, height: 932),
            anchor: .screenBottom,
            keyboardTopY: 600
        )
        XCTAssertEqual(center.y + MavioToastLayout.height / 2, 590)
    }

    @MainActor
    func testHostedToastMountedAfterKeyboardStillRendersTenPointsAboveIt() throws {
        let screenSize = CGSize(width: 430, height: 932)
        let keyboardFrame = CGRect(x: 0, y: 600, width: 430, height: 332)
        let overlay = MavioToastOverlay(text: "Invalid password", style: .warning)
            .environment(\.mavioKeyboardFrame, keyboardFrame)
        let host = UIHostingController(rootView: overlay)
        let window = UIWindow(frame: CGRect(origin: .zero, size: screenSize))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()

        let icon = try XCTUnwrap(imageView(
            withAccessibilityIdentifier: "mavio.toast.icon.\(MavioToastStyle.warning.assetName)",
            in: host.view
        ))
        let iconFrame = icon.convert(icon.bounds, to: host.view)
        let toastMaxY = iconFrame.midY + MavioToastLayout.height / 2

        XCTAssertEqual(toastMaxY, keyboardFrame.minY - MavioToastLayout.keyboardSpacing, accuracy: 0.5)
    }

    func testToastFailedTaskAnchorUsesEightPointGap() {
        let taskCard = CGRect(x: 24, y: 700, width: 382, height: 80)
        let frame = MavioToastLayout.frame(
            screenSize: CGSize(width: 430, height: 932),
            textWidth: 100,
            anchor: .aboveTaskCard(taskCard)
        )

        XCTAssertEqual(frame.maxY, taskCard.minY - 8)
    }

    func testClipsTaskCardLayout() {
        XCTAssertEqual(ClipsTaskFeedbackLayout.horizontalInset, 16)
        XCTAssertEqual(ClipsTaskFeedbackLayout.screenBottomInset, 32)
        XCTAssertEqual(ClipsTaskFeedbackLayout.cardHeight, 78)
        XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailSize, CGSize(width: 62, height: 46))
        XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailLeading, 16)
        XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailTop, 16)
        XCTAssertEqual(ClipsTaskFeedbackLayout.contentLeading, 94)
        XCTAssertEqual(ClipsTaskFeedbackLayout.progressTop, 58)
        XCTAssertEqual(ClipsTaskFeedbackLayout.progressHeight, 4)
        XCTAssertEqual(ClipsTaskFeedbackLayout.closeHitSize, 18)
        XCTAssertEqual(MavioToastLayout.taskCardSpacing, 8)
    }

    func testClipsTaskCardUsesPhysicalScreenAnchorFromLanhu() {
        let frame = ClipsTaskFeedbackLayout.cardFrame(
            in: CGSize(width: 375, height: 812)
        )

        XCTAssertEqual(frame, CGRect(x: 16, y: 702, width: 343, height: 78))
    }

    func testClipsFeedbackOpacityMapsLifecycleEndpoints() {
        XCTAssertEqual(ClipsTaskFeedbackLayout.opacity(for: .hidden), 0)
        XCTAssertEqual(ClipsTaskFeedbackLayout.opacity(for: .appearing), 1)
        XCTAssertEqual(ClipsTaskFeedbackLayout.opacity(for: .visible), 1)
        XCTAssertEqual(ClipsTaskFeedbackLayout.opacity(for: .disappearing), 0)
    }

    func testClipsTaskCardUsesApprovedActionAssets() throws {
        XCTAssertEqual(ClipsTaskFeedbackLayout.closeAssetName, MavioUI.Assets.iconClipCancel)
        XCTAssertEqual(ClipsTaskFeedbackLayout.retryAssetName, MavioUI.Assets.iconRetry)
        XCTAssertEqual(ClipsTaskFeedbackLayout.closeVisualSize, 16)
        XCTAssertEqual(ClipsTaskFeedbackLayout.retryVisualSize, 16)
        XCTAssertEqual(
            try XCTUnwrap(UIImage(named: ClipsTaskFeedbackLayout.closeAssetName)).size,
            CGSize(width: 18, height: 18)
        )
        XCTAssertEqual(
            try XCTUnwrap(UIImage(named: ClipsTaskFeedbackLayout.retryAssetName)).size,
            CGSize(width: 16, height: 16)
        )
    }

    func testClipsTaskCardKeepsProgressVisibleAfterFailure() {
        XCTAssertTrue(ClipsTaskFeedbackLayout.showsProgress(for: .active))
        XCTAssertTrue(ClipsTaskFeedbackLayout.showsProgress(for: .failed))
    }

    func testClipsTaskOutcomeCopyUsesSharedToastStyles() {
        XCTAssertEqual(ClipsTaskCopy.success(for: .download), "Saved to Photos")
        XCTAssertEqual(ClipsTaskCopy.success(for: .stitch), "Saved to Photos")
        XCTAssertEqual(ClipsTaskCopy.success(for: .delete), "Deleted")
        XCTAssertEqual(ClipsTaskCopy.failure(for: .stitch), "Create Video Failed")
        XCTAssertEqual(ClipsToastState.success("Deleted").style, .success)
        XCTAssertEqual(ClipsToastState.failure("Delete Failed").style, .warning)
    }

    @MainActor
    func testHostedToastOverlayRendersCurrentHomeFailureCopiesAtProductionAnchors() throws {
        let screenSize = CGSize(width: 430, height: 932)
        let taskCard = CGRect(x: 24, y: 700, width: 382, height: 80)
        let anchors: [MavioToastAnchor] = [.screenBottom, .aboveTaskCard(taskCard)]

        for text in [
            "Recording Failed",
            "Not Enough Storage",
            "Camera Unavailable",
            "Microphone Unavailable"
        ] {
            let intrinsicHost = UIHostingController(rootView: MavioToastView(text: text, style: .warning))
            let intrinsicSize = intrinsicHost.sizeThatFits(in: screenSize)
            let textWidth = intrinsicSize.width
                - MavioToastLayout.horizontalPadding * 2
                - MavioToastLayout.iconSize
                - MavioToastLayout.iconTextSpacing

            XCTAssertEqual(intrinsicSize.height, MavioToastLayout.height, "\(text) should remain one line")
            XCTAssertEqual(
                intrinsicSize.width,
                MavioToastLayout.width(for: textWidth),
                accuracy: 0.5,
                "\(text) should use Toast content geometry"
            )

            for anchor in anchors {
                let overlay = MavioToastOverlay(text: text, style: .warning, anchor: anchor)
                let host = UIHostingController(rootView: overlay)
                host.additionalSafeAreaInsets = UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
                let window = UIWindow(frame: CGRect(origin: .zero, size: screenSize))
                window.rootViewController = host
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                host.view.frame = window.bounds
                window.layoutIfNeeded()
                host.view.layoutIfNeeded()

                let icon = try XCTUnwrap(
                    imageView(
                        withAccessibilityIdentifier: "mavio.toast.icon.\(MavioToastStyle.warning.assetName)",
                        in: host.view
                    )
                )
                let iconFrame = icon.convert(icon.bounds, to: host.view)
                let renderedToastFrame = CGRect(
                    x: iconFrame.minX - MavioToastLayout.horizontalPadding,
                    y: iconFrame.midY - MavioToastLayout.height / 2,
                    width: intrinsicSize.width,
                    height: MavioToastLayout.height
                )
                let expectedFrame = MavioToastLayout.frame(
                    screenSize: screenSize,
                    textWidth: textWidth,
                    anchor: anchor
                )

                XCTAssertEqual(
                    renderedToastFrame.minX,
                    expectedFrame.minX,
                    accuracy: 1.001,
                    "\(text) should render at the approved horizontal anchor"
                )
                XCTAssertEqual(renderedToastFrame.maxY, expectedFrame.maxY, accuracy: 0.5)
                XCTAssertEqual(
                    renderedToastFrame.width,
                    expectedFrame.width,
                    accuracy: 0.5,
                    "\(text) should use Toast content geometry"
                )
                XCTAssertGreaterThan(host.view.safeAreaInsets.bottom, 0)
            }
        }
    }

    func testToastStylesUseSemanticAssets() {
        XCTAssertEqual(MavioToastStyle.warning.assetName, MavioUI.Assets.iconAnalysisWarning)
        XCTAssertEqual(MavioToastStyle.success.assetName, MavioUI.Assets.iconToastSuccess)
    }

    @MainActor
    func testHostedToastsExposeStyleSpecificSemanticIconAssets() throws {
        for style in [MavioToastStyle.warning, .success] {
            let toast = MavioToastView(text: "Recording Failed", style: style)
            let host = UIHostingController(rootView: toast)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 430, height: 100))
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            host.view.layoutIfNeeded()

            let icon = try XCTUnwrap(
                imageView(
                    withAccessibilityIdentifier: "mavio.toast.icon.\(style.assetName)",
                    in: host.view
                )
            )
            let actualImage = try XCTUnwrap(icon.image)
            let expectedImage = try XCTUnwrap(UIImage(named: style.assetName))

            XCTAssertEqual(actualImage.pngData(), expectedImage.pngData())
        }
    }

    @MainActor
    func testToastPresentationEnforcesOneLineAndFixedStyleContract() {
        let presentation = MavioToastView(text: "Recording Failed", style: .warning).presentation

        XCTAssertEqual(presentation.fillHex, 0x212126)
        XCTAssertEqual(presentation.borderWidth, 1)
        XCTAssertEqual(presentation.borderOpacity, 0.05)
        XCTAssertEqual(presentation.shadowOpacity, 0.16)
        XCTAssertEqual(presentation.shadowOffset, CGSize(width: 0, height: 8))
        XCTAssertEqual(presentation.shadowRadius, 16)
        XCTAssertEqual(presentation.textLineHeight, 16)
        XCTAssertEqual(presentation.textLineLimit, 1)
    }

    func testAlbumSelectedIconUsesTheLanhuSolidBlackCheckmark() throws {
        let image = try XCTUnwrap(UIImage(named: MavioUI.Assets.iconAlbumSelected))

        XCTAssertEqual(image.size, CGSize(width: 24, height: 24))
        XCTAssertGreaterThan(try opaqueBlackPixelCount(in: image), 0)
    }

    func testLoginRegistrationMetricsMatchDesignSpec() throws {
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonHorizontalPadding, 24)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonHeight, 56)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonCornerRadius, 30)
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
        XCTAssertEqual(LoginRegistrationView.Metrics.orHeight, 16)
        XCTAssertEqual(LoginRegistrationView.Metrics.orVerticalSpacing, 16)
        XCTAssertEqual(LoginRegistrationView.Metrics.orDividerTextSpacing, 9)
        XCTAssertEqual(LoginRegistrationView.Metrics.orDividerHeight, 1)
        XCTAssertEqual(LoginRegistrationView.Metrics.orDividerOpacity, 0.05)
        XCTAssertEqual(LoginRegistrationView.Metrics.appleButtonHeight, 56)
        XCTAssertEqual(LoginRegistrationView.Metrics.appleButtonBottomPadding, 26)
        XCTAssertEqual(LoginRegistrationView.Metrics.appleButtonCornerRadius, 32)
        XCTAssertEqual(LoginRegistrationView.Metrics.appleIconSize, 16)
        XCTAssertEqual(LoginRegistrationView.Metrics.appleIconTextSpacing, 12)
        XCTAssertEqual(LoginRegistrationView.Metrics.buttonWidth(in: 375), 327)

        let source = try source(at: "Mavio/App/LoginRegistrationView.swift")
        XCTAssertTrue(source.contains("HStack(spacing: Metrics.orDividerTextSpacing)"))
        XCTAssertTrue(source.contains(".fill(MavioUI.Colors.textPrimary.opacity(Metrics.orDividerOpacity))"))
        XCTAssertEqual(
            source.components(separatedBy: ".padding(.bottom, Metrics.orVerticalSpacing)").count - 1,
            2
        )
        XCTAssertTrue(source.contains(".padding(.bottom, Metrics.appleButtonBottomPadding)"))
    }

    @MainActor
    func testInitialChoiceScrollsInSmallLandscapeAtAccessibilitySize() throws {
        let host = UIHostingController(
            rootView: LoginRegistrationView()
                .environment(\.sizeCategory, .accessibilityExtraExtraExtraLarge)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 667, height: 320))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()

        let scrollView = try XCTUnwrap(firstScrollView(in: host.view))
        XCTAssertGreaterThan(scrollView.contentSize.height, scrollView.bounds.height)

        let source = try source(at: "Mavio/App/LoginRegistrationView.swift")
        XCTAssertTrue(source.contains("ScrollView"))
        XCTAssertTrue(source.contains(".frame(minHeight: geometry.size.height"))
        XCTAssertTrue(source.contains(".frame(minHeight: Metrics.appleButtonHeight)"))
        XCTAssertFalse(source.contains(".frame(height: Metrics.appleButtonHeight)"))
    }

    func testAlbumMetrics() {
        XCTAssertEqual(VideoPickerView.Metrics.navigationHeight, 54)
        XCTAssertEqual(VideoPickerView.Metrics.columnCount, 3)
        XCTAssertEqual(VideoPickerView.Metrics.selectionSize, 24)
        XCTAssertEqual(VideoPickerView.Metrics.selectionInset, 6)
        XCTAssertEqual(VideoPickerView.Metrics.cloudSize, 24)
        XCTAssertEqual(VideoPickerView.Metrics.cloudInset, 4)
        XCTAssertEqual(VideoPickerView.Metrics.durationInset, 6)
        XCTAssertEqual(VideoPickerView.Metrics.actionHorizontalMargin, 32)
        XCTAssertEqual(VideoPickerView.Metrics.actionHeight, 56)
        XCTAssertEqual(VideoPickerView.Metrics.actionBottomGap, 10)
        XCTAssertEqual(VideoPickerView.Metrics.actionCornerRadius, 30)
    }

    func testBackNavigationMetricsMatchDesignSpec() {
        XCTAssertEqual(VideoPickerView.Metrics.backIconSize, 20)
        XCTAssertEqual(UploadAnalysisView.Metrics.backIconSize, 20)
        XCTAssertEqual(ClipsMetrics.backIconSize, 20)
    }

    func testMultiSelectCancelResistsHorizontalCompression() throws {
        let compact = try source(at: "Mavio/Features/Clips/ClipsListViews.swift")
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()

        XCTAssertTrue(
            compact.contains(
                "Text(\"Cancel\").font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))"
                    + ".foregroundStyle(ClipsPalette.secondary).frame(height:15)"
                    + ".fixedSize(horizontal:true,vertical:false)"
            )
        )
    }

    func testSharedTopContentEdgeUsesScreenCoordinates() {
        XCTAssertEqual(MavioUI.Layout.topContentEdge, 68)
        XCTAssertEqual(MavioUI.Layout.topPadding(safeAreaTop: 59), 9)
        XCTAssertEqual(MavioUI.Layout.topPadding(safeAreaTop: 20), 48)
        XCTAssertEqual(MavioUI.Layout.topPadding(safeAreaTop: 80), 0)
    }

    func testAuthenticationBackButtonsKeepAuthAssetSpacingSizingAndCircularFill() throws {
        for path in [
            "Mavio/App/SignUpView.swift",
            "Mavio/App/LoginView.swift",
            "Mavio/App/ForgotPasswordView.swift",
            "Mavio/App/VerificationCodeView.swift"
        ] {
            let source = try source(at: path)

            XCTAssertTrue(
                source.contains("MavioUI.Layout.topPadding(safeAreaTop: geometry.safeAreaInsets.top)"),
                "\(path) must align its back button to the shared screen-top edge"
            )
            XCTAssertTrue(
                source.contains(".background(MavioUI.Colors.inputFill, in: Circle())"),
                "\(path) must keep the circular back-button fill"
            )
            XCTAssertTrue(
                source.contains("Image(MavioUI.Assets.iconNavBack)"),
                "\(path) must keep the authentication back asset"
            )
            XCTAssertFalse(
                source.contains("Image(MavioUI.Assets.iconNavBackNavigation)"),
                "\(path) must not use the non-authentication back asset"
            )
            XCTAssertTrue(
                source.contains(".frame(width: Metrics.backIconSize, height: Metrics.backIconSize)"),
                "\(path) must wire its 18-point icon metric to the image frame"
            )
            XCTAssertTrue(
                source.contains(".frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)"),
                "\(path) must wire its 44-point button metric to the label frame"
            )
        }
    }

    func testNonAuthenticationBackButtonsUseNavigationAssetAndBackIconSize() throws {
        let fixtures: [(path: String, frameFragments: [String])] = [
            (
                "Mavio/Features/Analysis/VideoPickerView.swift",
                [".frame(width: Metrics.backIconSize, height: Metrics.backIconSize)"]
            ),
            (
                "Mavio/Features/Analysis/UploadAnalysisView.swift",
                [".frame(width: Metrics.backIconSize, height: Metrics.backIconSize)"]
            ),
            (
                "Mavio/Features/Clips/ClipsView.swift",
                [".frame(width: ClipsMetrics.backIconSize, height: ClipsMetrics.backIconSize)"]
            )
        ]

        for (path, frameFragments) in fixtures {
            let source = try source(at: path)

            XCTAssertTrue(
                source.contains("Image(MavioUI.Assets.iconNavBackNavigation)"),
                "\(path) must use the non-authentication back asset"
            )
            for fragment in frameFragments {
                XCTAssertTrue(
                    source.contains(fragment),
                    "\(path) must wire its 20-point back-icon metric to the image frame"
                )
            }
        }
    }

    // Regression guard for the "tap area only covered the text/icon" bug: every control
    // fixed there must carry a .contentShape immediately after the frame that defines its
    // visible bounds, so the whole button — not just its label — receives touches.
    func testInteractiveControlsExtendHitAreaToVisualBounds() throws {
        func compactSource(at path: String) throws -> String {
            try source(at: path)
                .components(separatedBy: .whitespacesAndNewlines)
                .joined()
        }

        let hitAreaContracts: [(path: String, fragment: String, label: String)] = [
            // Solid pill buttons: fill frame -> contentShape (previously only the text tapped).
            ("Mavio/Design/MavioDialog.swift",
             ".frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())",
             "dialog primary button"),
            ("Mavio/Features/Clips/ClipDeleteConfirmationView.swift",
             ".frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())",
             "delete confirmation button"),
            ("Mavio/Features/Clips/ClipStopConfirmationView.swift",
             ".frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())",
             "stop confirmation continue button"),
            ("Mavio/Features/Analysis/VideoPickerView.swift",
             ".frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())",
             "upload button"),
            // Icon buttons: enlarged hit frame -> contentShape (previously only the glyph tapped).
            ("Mavio/Features/Clips/ClipsView.swift",
             ".frame(width:ClipsMetrics.backButtonSize,height:ClipsMetrics.backButtonSize).contentShape(Rectangle())",
             "clips back button"),
            ("Mavio/Features/Analysis/VideoPickerView.swift",
             ".frame(width:Metrics.backButtonSize,height:Metrics.backButtonSize).contentShape(Rectangle())",
             "video picker back button"),
            ("Mavio/Features/Analysis/UploadAnalysisView.swift",
             ".frame(width:Metrics.backButtonSize,height:Metrics.backButtonSize).contentShape(Rectangle())",
             "upload analysis back button"),
            ("Mavio/Features/Credits/CreditsView.swift",
             ".frame(width:Metrics.backHitSize,height:Metrics.backHitSize).contentShape(Rectangle())",
             "credits back button"),
            ("Mavio/Features/Clips/ClipsTaskCardView.swift",
             ".frame(width:ClipsTaskFeedbackLayout.closeHitSize,height:ClipsTaskFeedbackLayout.closeHitSize).contentShape(Rectangle())",
             "task card close button"),
            ("Mavio/Features/Clips/ClipsTaskCardView.swift",
             ".frame(width:ClipsTaskFeedbackLayout.retryHitSize,height:ClipsTaskFeedbackLayout.retryHitSize).contentShape(Rectangle())",
             "task card retry button"),
            // Text-link / row controls that reserved a larger target than their label.
            ("Mavio/Features/Clips/ClipsPlayerViews.swift",
             ".frame(width:44,height:44,alignment:.trailing).contentShape(Rectangle())",
             "playback speed control"),
            ("Mavio/App/MainTabView.swift",
             "title:Copy.recordingTips).contentShape(Rectangle())",
             "recording tips settings row"),
            ("Mavio/App/LoginView.swift",
             ".frame(height:Metrics.forgotPasswordHeight).contentShape(Rectangle())",
             "forgot password link"),
        ]

        for contract in hitAreaContracts {
            XCTAssertTrue(
                try compactSource(at: contract.path).contains(contract.fragment),
                "\(contract.label) (\(contract.path)) must extend its hit area to the visible control via contentShape"
            )
        }
    }

    @MainActor
    func testAlbumDependenciesAreLazyAndStableAcrossViewReconstruction() async throws {
        let counter = MavioUIFactoryCounter()
        let service = MavioUILifecycleService()
        let loader = MavioUIImmediateLoader()
        let coordinator = AnalysisSessionCoordinator()
        let flow = HomeAnalysisFlow()
        let views = (0..<20).map { _ in
            VideoPickerView(
                coordinator: coordinator,
                flow: flow,
                modelFactory: {
                    counter.increment()
                    return AlbumPickerModel(
                        service: service,
                        thumbnailLoader: loader
                    )
                }
            )
        }

        XCTAssertEqual(counter.count, 0)
        let controller = UIHostingController(rootView: views[0])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        defer { window.isHidden = true }
        window.rootViewController = controller
        window.isHidden = false
        controller.loadViewIfNeeded()
        controller.view.layoutIfNeeded()
        try await waitUntil { counter.count == 1 }

        controller.rootView = views[1]
        controller.view.layoutIfNeeded()
        await Task.yield()
        XCTAssertEqual(counter.count, 1)
    }

    func testAlbumGridBottomClearanceIsSelectionIndependent() {
        XCTAssertEqual(VideoPickerView.Metrics.actionBottomPadding(safeAreaInset: 0), 10)
        XCTAssertEqual(VideoPickerView.Metrics.gridBottomClearance(safeAreaInset: 0), 76)
        XCTAssertEqual(VideoPickerView.Metrics.actionBottomPadding(safeAreaInset: 34), 10)
        XCTAssertEqual(VideoPickerView.Metrics.gridBottomClearance(safeAreaInset: 34), 76)
    }

    @MainActor
    func testAlbumReloadWaitsForDisappearanceTeardown() async throws {
        let service = MavioUILifecycleService()
        let loader = MavioUISuspendingResetLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()
        XCTAssertEqual(model.videos.map(\.id), ["album-video"])

        let endingCompletion = MavioUITaskCompletion()
        let ending = Task {
            await model.endAlbum()
            await endingCompletion.finish()
        }
        addTeardownBlock {
            ending.cancel()
            await loader.completeReset()
        }
        try await waitUntil { await loader.isResetStarted }
        let reloadingCompletion = MavioUITaskCompletion()
        let reloading = Task {
            await model.loadForAlbumPresentation()
            await reloadingCompletion.finish()
        }
        addTeardownBlock { reloading.cancel() }
        await Task.yield()

        let callsDuringTeardown = await service.videoCallCount
        XCTAssertEqual(callsDuringTeardown, 1)
        XCTAssertTrue(model.videos.isEmpty)

        await loader.completeReset()
        try await waitUntil {
            guard await endingCompletion.isFinished else { return false }
            return await reloadingCompletion.isFinished
        }

        let finalCallCount = await service.videoCallCount
        XCTAssertEqual(finalCallCount, 2)
        XCTAssertEqual(model.videos.map(\.id), ["album-video"])
    }

    @MainActor
    func testAlbumLoadRetriesWhenTeardownStartsDuringItsFetch() async throws {
        let service = MavioUILifecycleService()
        await service.suspendNextVideoRequest()
        let loader = MavioUISuspendingResetLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        let loadingCompletion = MavioUITaskCompletion()
        let loading = Task {
            await model.loadForAlbumPresentation()
            await loadingCompletion.finish()
        }
        addTeardownBlock {
            loading.cancel()
            await service.completeVideoRequest()
            await loader.completeReset()
        }
        try await waitUntil { await service.videoCallCount == 1 }
        let endingCompletion = MavioUITaskCompletion()
        let ending = Task {
            await model.endAlbum()
            await endingCompletion.finish()
        }
        addTeardownBlock { ending.cancel() }

        try await waitUntil { await loader.isResetStarted }
        await service.completeVideoRequest()
        await loader.completeReset()

        try await waitUntil {
            guard await loadingCompletion.isFinished else { return false }
            return await endingCompletion.isFinished
        }
        let videoCallCount = await service.videoCallCount
        XCTAssertEqual(videoCallCount, 2)
        XCTAssertEqual(model.videos.map(\.id), ["album-video"])
    }

    @MainActor
    func testCancelledAlbumReloadStopsWaitingForTeardown() async throws {
        let service = MavioUILifecycleService()
        let loader = MavioUISuspendingResetLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        let ending = Task { await model.endAlbum() }
        addTeardownBlock {
            ending.cancel()
            await loader.completeReset()
        }
        try await waitUntil { await loader.isResetStarted }
        let loadingCompletion = MavioUITaskCompletion()
        let loading = Task {
            await model.loadForAlbumPresentation()
            await loadingCompletion.finish()
        }
        addTeardownBlock { loading.cancel() }

        await Task.yield()
        loading.cancel()

        try await waitUntil { await loadingCompletion.isFinished }
        let videoCallCount = await service.videoCallCount
        XCTAssertEqual(videoCallCount, 0)
        await loader.completeReset()
    }

    @MainActor
    func testRepeatedAlbumDisappearFinishesOneTeardown() async throws {
        let service = MavioUILifecycleService()
        let loader = MavioUISuspendingResetLoader()
        let model = AlbumPickerModel(service: service, thumbnailLoader: loader)
        await model.load()

        let first = model.beginAlbumTeardown()
        let second = model.beginAlbumTeardown()
        XCTAssertNotNil(first)
        XCTAssertNil(second)
        let completion = MavioUITaskCompletion()
        let finishing = Task {
            await model.finishAlbumTeardown(first)
            await completion.finish()
        }
        addTeardownBlock {
            finishing.cancel()
            await loader.completeReset()
        }

        try await waitUntil { await loader.isResetStarted }
        await model.finishAlbumTeardown(second)
        await loader.completeReset()
        try await waitUntil { await completion.isFinished }

        let resetCallCount = await loader.resetCallCount
        XCTAssertEqual(resetCallCount, 1)
        XCTAssertTrue(model.videos.isEmpty)
    }

    func testLoginRegistrationCopyMatchesDesignSpec() {
        XCTAssertEqual(LoginRegistrationView.Copy.title, "Skip the dead time.\nReview every clip faster.")
        XCTAssertEqual(
            LoginRegistrationView.Copy.subtitle,
            "Turn long tennis videos into easy-to-review clips, automatically."
        )
        XCTAssertEqual(LoginRegistrationView.Copy.or, "or")
        XCTAssertEqual(LoginRegistrationView.Copy.continueWithApple, "Continue with Apple")
    }

    func testProjectEnablesOnlySignInWithAppleCapabilityForTheAppTarget() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let entitlementURL = root.appendingPathComponent("Mavio/Mavio.entitlements")
        let data = try Data(contentsOf: entitlementURL)
        let values = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(Set(values.keys), ["com.apple.developer.applesignin"])
        XCTAssertEqual(values["com.apple.developer.applesignin"] as? [String], ["Default"])

        let project = try String(
            contentsOf: root.appendingPathComponent("Mavio.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        XCTAssertEqual(
            project.components(separatedBy: "CODE_SIGN_ENTITLEMENTS = Mavio/Mavio.entitlements;").count - 1,
            2
        )
        XCTAssertTrue(project.contains("com.apple.SignInWithApple = {"))
        XCTAssertTrue(project.contains("enabled = 1;"))
        XCTAssertFalse(project.contains("com.apple.Push"))
        XCTAssertFalse(project.contains("com.apple.BackgroundModes"))
    }

    func testSignUpMetricsMatchDesignSpec() {
        XCTAssertEqual(SignUpView.Metrics.backButtonLeading, 32)
        XCTAssertEqual(SignUpView.Metrics.backButtonSize, 44)
        XCTAssertEqual(SignUpView.Metrics.backIconSize, 18)
        XCTAssertEqual(SignUpView.Metrics.titleTopPadding, 32)
        XCTAssertEqual(SignUpView.Metrics.titleHorizontalPadding, 32)
        XCTAssertEqual(SignUpView.Metrics.titleHeight, 27)
        XCTAssertEqual(SignUpView.Metrics.titleBottomPadding, 32)
        XCTAssertEqual(SignUpView.Metrics.fieldHorizontalPadding, 32)
        XCTAssertEqual(SignUpView.Metrics.fieldHeight, 56)
        XCTAssertEqual(SignUpView.Metrics.fieldCornerRadius, 32)
        XCTAssertEqual(SignUpView.Metrics.fieldSpacing, 16)
        XCTAssertEqual(SignUpView.Metrics.fieldIconSize, 18)
        XCTAssertEqual(SignUpView.Metrics.fieldLeadingPadding, 24)
        XCTAssertEqual(SignUpView.Metrics.fieldIconTextSpacing, 12)
        XCTAssertEqual(SignUpView.Metrics.passwordToggleSize, 16)
        XCTAssertEqual(SignUpView.Metrics.passwordToggleTrailingPadding, 24)
        XCTAssertEqual(SignUpView.Metrics.privacyTopPadding, 19)
        XCTAssertEqual(SignUpView.Metrics.privacyHeight, 32)
        XCTAssertEqual(SignUpView.Metrics.privacyLineSpacing, 4)
        XCTAssertEqual(SignUpView.Metrics.createButtonTopPadding, 26)
        XCTAssertEqual(SignUpView.Metrics.createButtonHorizontalPadding, 32)
        XCTAssertEqual(SignUpView.Metrics.createButtonHeight, 56)
        XCTAssertEqual(SignUpView.Metrics.createButtonCornerRadius, 30)
    }

    func testSignUpCopyMatchesDesignSpec() {
        XCTAssertEqual(SignUpView.Copy.title, "Sign up to Volosophy")
        XCTAssertEqual(SignUpView.Copy.emailPlaceholder, "Email")
        XCTAssertEqual(SignUpView.Copy.passwordPlaceholder, "Password")
        XCTAssertEqual(SignUpView.Copy.confirmPasswordPlaceholder, "Confirm Password")
        XCTAssertEqual(
            SignUpView.Copy.privacy,
            "By continuing you agree to our Terms & Conditions and Privacy Policy."
        )
        XCTAssertEqual(SignUpView.Copy.terms, "Terms & Conditions")
        XCTAssertEqual(SignUpView.Copy.privacyPolicy, "Privacy Policy")
        XCTAssertEqual(
            SignUpView.Copy.privacyPolicyURL,
            URL(string: "https://volosophy.ai/terms-of-service")
        )
        XCTAssertEqual(SignUpView.Copy.createAccount, "Create account")
        let source = try? source(at: "Mavio/App/SignUpView.swift")
        XCTAssertTrue(source?.contains("text[range].link = Copy.privacyPolicyURL") == true)
        XCTAssertFalse(source?.contains("logoApple") == true)
        XCTAssertFalse(source?.contains("Sign up with Apple") == true)
    }

    func testSignUpIncludesMatchingConfirmPasswordFieldWithApprovedSpacing() throws {
        let source = try source(at: "Mavio/App/SignUpView.swift")

        XCTAssertTrue(source.contains("$flowModel.registrationPasswordConfirmation"))
        XCTAssertTrue(source.contains("\"mavio.auth.signup.password-confirmation\""))
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: ".padding(.top, Metrics.fieldSpacing)").count - 1,
            2
        )
    }

    func testLoginMetricsMatchDesignSpec() {
        XCTAssertEqual(LoginView.Metrics.backButtonLeading, 32)
        XCTAssertEqual(LoginView.Metrics.backButtonSize, 44)
        XCTAssertEqual(LoginView.Metrics.backIconSize, 18)
        XCTAssertEqual(LoginView.Metrics.titleTopPadding, 32)
        XCTAssertEqual(LoginView.Metrics.titleHorizontalPadding, 32)
        XCTAssertEqual(LoginView.Metrics.titleHeight, 27)
        XCTAssertEqual(LoginView.Metrics.subtitleTopPadding, 8)
        XCTAssertEqual(LoginView.Metrics.subtitleHeight, 16)
        XCTAssertEqual(LoginView.Metrics.subtitleBottomPadding, 32)
        XCTAssertEqual(LoginView.Metrics.fieldHorizontalPadding, 32)
        XCTAssertEqual(LoginView.Metrics.fieldHeight, 56)
        XCTAssertEqual(LoginView.Metrics.fieldCornerRadius, 32)
        XCTAssertEqual(LoginView.Metrics.fieldSpacing, 16)
        XCTAssertEqual(LoginView.Metrics.fieldIconSize, 18)
        XCTAssertEqual(LoginView.Metrics.fieldLeadingPadding, 24)
        XCTAssertEqual(LoginView.Metrics.fieldIconTextSpacing, 12)
        XCTAssertEqual(LoginView.Metrics.passwordToggleSize, 16)
        XCTAssertEqual(LoginView.Metrics.passwordToggleTrailingPadding, 24)
        XCTAssertEqual(LoginView.Metrics.loginButtonTopPadding, 32)
        XCTAssertEqual(LoginView.Metrics.loginButtonHorizontalPadding, 32)
        XCTAssertEqual(LoginView.Metrics.loginButtonHeight, 56)
        XCTAssertEqual(LoginView.Metrics.loginButtonCornerRadius, 30)
        XCTAssertEqual(LoginView.Metrics.forgotPasswordTopPadding, 34)
        XCTAssertEqual(LoginView.Metrics.forgotPasswordHeight, 20)
    }

    func testLoginCopyMatchesDesignSpec() {
        XCTAssertEqual(LoginView.Copy.title, "Welcome back")
        XCTAssertEqual(LoginView.Copy.subtitle, "Sign in to review your clipped sessions.")
        XCTAssertEqual(LoginView.Copy.emailPlaceholder, "Email")
        XCTAssertEqual(LoginView.Copy.passwordPlaceholder, "Password")
        XCTAssertEqual(LoginView.Copy.login, "Log In")
        XCTAssertEqual(LoginView.Copy.forgotPassword, "Forgot password?")
    }

    func testForgotPasswordMetricsMatchDesignSpec() {
        XCTAssertEqual(ForgotPasswordView.Metrics.backButtonLeading, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.backButtonSize, 44)
        XCTAssertEqual(ForgotPasswordView.Metrics.backIconSize, 18)
        XCTAssertEqual(ForgotPasswordView.Metrics.titleTopPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.titleHorizontalPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.titleHeight, 27)
        XCTAssertEqual(ForgotPasswordView.Metrics.subtitleTopPadding, 8)
        XCTAssertEqual(ForgotPasswordView.Metrics.subtitleHeight, 16)
        XCTAssertEqual(ForgotPasswordView.Metrics.subtitleBottomPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.fieldHorizontalPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.resetButtonTopPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.resetButtonHorizontalPadding, 32)
        XCTAssertEqual(ForgotPasswordView.Metrics.resetButtonHeight, 56)
        XCTAssertEqual(ForgotPasswordView.Metrics.resetButtonCornerRadius, 30)
    }

    func testForgotPasswordCopyMatchesDesignSpec() {
        XCTAssertEqual(ForgotPasswordView.Copy.title, "Reset your password")
        XCTAssertEqual(ForgotPasswordView.Copy.subtitle, "Enter your email and we'll send a reset link. ")
        XCTAssertEqual(ForgotPasswordView.Copy.emailPlaceholder, "Email")
        XCTAssertEqual(ForgotPasswordView.Copy.sendResetLink, "Send Reset Link")
    }

    func testSignUpSuccessMetricsMatchDesignSpec() {
        XCTAssertEqual(SignUpSuccessView.Metrics.horizontalPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.successIconTopPadding, 120)
        XCTAssertEqual(SignUpSuccessView.Metrics.successIconSize, 64)
        XCTAssertEqual(SignUpSuccessView.Metrics.titleTopPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.titleFontSize, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.titleLineSpacing, 6)
        XCTAssertEqual(SignUpSuccessView.Metrics.subtitleTopPadding, 16)
        XCTAssertEqual(SignUpSuccessView.Metrics.subtitleLineSpacing, 4)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonBottomPadding, 18)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonTopPadding, 12)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonHeight, 56)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonCornerRadius, 32)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonIconSize, 16)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralButtonIconTextSpacing, 12)
        XCTAssertEqual(SignUpSuccessView.Metrics.getStartedHeight, 56)
        XCTAssertEqual(SignUpSuccessView.Metrics.getStartedCornerRadius, 30)
        XCTAssertEqual(SignUpSuccessView.Metrics.emailOptInBottomPadding, 32)
        XCTAssertEqual(SignUpSuccessView.Metrics.checkboxSize, 20)
        XCTAssertEqual(SignUpSuccessView.Metrics.checkboxCornerRadius, 6)
        XCTAssertEqual(SignUpSuccessView.Metrics.checkboxIconSize, 18)
        XCTAssertEqual(SignUpSuccessView.Metrics.checkboxTextSpacing, 12)
        XCTAssertEqual(SignUpSuccessView.Metrics.emailOptInLineSpacing, 4)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalCornerRadius, 32)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalBorderWidth, 1)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalHorizontalPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalTopPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalTitleHeight, 27)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalCloseSize, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalSubtitleTopPadding, 14)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalSubtitleHeight, 32)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalSubtitleLineSpacing, 4)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputTopPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputHeight, 56)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputCornerRadius, 32)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputIconSize, 18)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputLeadingPadding, 24)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalInputIconTextSpacing, 12)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalVerifyTopPadding, 16)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalVerifyHeight, 56)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalVerifyBottomPadding, 10)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralBackdropBlurRadius, 8)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralBackdropScrimOpacity, 0.45)
        XCTAssertEqual(SignUpSuccessView.Metrics.referralModalAnimationDuration, 0.2)
        XCTAssertEqual(SignUpSuccessView.Metrics.backgroundImageAspectRatio, 330.0 / 375.0)
    }

    func testSignUpSuccessCopyMatchesDesignSpec() {
        XCTAssertEqual(SignUpSuccessView.Copy.title, "Welcome to the club,\nVolosophy.")
        XCTAssertEqual(
            SignUpSuccessView.Copy.subtitle,
            "Clip your sessions, skip the dead time, and review every rally in a fraction of the time."
        )
        XCTAssertEqual(
            SignUpSuccessView.Copy.emailOptIn,
            "Join our email list for tips, product updates and early features."
        )
        XCTAssertEqual(SignUpSuccessView.Copy.getStarted, "Get started")
        XCTAssertEqual(SignUpSuccessView.Copy.enterReferralCode, "Enter referral code")
        XCTAssertEqual(SignUpSuccessView.Copy.referralModalTitle, "Enter your code")
        XCTAssertEqual(
            SignUpSuccessView.Copy.referralModalSubtitle,
            "Enter a valid referral code to unlock free weeks of Volosophy."
        )
        XCTAssertEqual(SignUpSuccessView.Copy.referralCodePlaceholder, "REFERRAL CODE")
        XCTAssertEqual(SignUpSuccessView.Copy.verify, "Verify")
    }

    func testMainTabMetricsMatchDesignSpec() {
        XCTAssertEqual(MainTabView.Metrics.tabBarHeight, 56)
        XCTAssertEqual(MainTabView.Metrics.tabIconSize, 18)
        XCTAssertEqual(MainTabView.Metrics.tabLabelTopPadding, 5)
        XCTAssertEqual(MainTabView.Metrics.tabLabelHeight, 12)
        XCTAssertEqual(MainTabView.Metrics.tabBorderOpacity, 0.05)
        XCTAssertEqual(MainTabView.Metrics.tabFillOpacity, 0.9)
        XCTAssertEqual(MainTabView.Metrics.tabBarTotalHeight(safeAreaBottom: 34), 90)
        XCTAssertEqual(MainTabView.Metrics.analysisCompletionHold, .milliseconds(600))
    }

    func testAnalysisProgressRingMetricsMatchDesignSpec() {
        XCTAssertEqual(AnalysisProgressRing.size, 210)
        XCTAssertEqual(AnalysisProgressRing.lineWidth, 12)
        XCTAssertEqual(AnalysisProgressRing.progressDotSize, 10)
        XCTAssertEqual(AnalysisProgressRing.progressDotOrbitRadius, 105)
        XCTAssertEqual(AnalysisProgressRing.progressCenterlineRadius(for: 180), 90)
        XCTAssertEqual(AnalysisProgressRing.gradientStopLocations, [0, 0.5, 1])
    }

    func testCompletedAnalysisStageIconsAreBundledAtSixteenPointLogicalSize() throws {
        let completedStageIcons = [
            (
                MavioUI.Assets.iconAnalysisStepDetectingBallHitsComplete,
                "icon_analysis_step_detecting_ball_hits_complete"
            ),
            (
                MavioUI.Assets.iconAnalysisStepCreatingClipsComplete,
                "icon_analysis_step_creating_clips_complete"
            ),
            (
                MavioUI.Assets.iconAnalysisStepGeneratingSummaryComplete,
                "icon_analysis_step_generating_summary_complete"
            ),
            (
                MavioUI.Assets.iconAnalysisStepFinalizingResultsComplete,
                "icon_analysis_step_finalizing_results_complete"
            )
        ]

        for (assetName, expectedName) in completedStageIcons {
            XCTAssertEqual(assetName, expectedName)
            let image = try XCTUnwrap(
                UIImage(named: assetName),
                "\(assetName) should be available in Assets.xcassets"
            )
            XCTAssertEqual(image.size, CGSize(width: 16, height: 16))
        }
    }

    func testAnalysisProgressRingEndpointDotVisibility() {
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: -1))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0.5))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0.999))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 1))
        XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 2))
    }

    func testAnalysisStatusVisualMetricsMatchDesignSpec() {
        XCTAssertEqual(AnalysisSessionCard.Metrics.spinnerSize, 16)
        XCTAssertEqual(AnalysisSessionCard.Metrics.retryVisualSize, 16)
        XCTAssertEqual(AnalysisSessionCard.Metrics.retryHitSize, 22)
        XCTAssertEqual(AnalysisSessionCard.Metrics.retryOpacity, 0.5)
        XCTAssertEqual(AnalysisSessionCard.Metrics.completionSize, 18)
        XCTAssertEqual(AnalysisSessionCard.Metrics.transitionDuration, 0.2)
        XCTAssertEqual(AnalysisSessionSpinner.cycleDuration, 1)
        XCTAssertEqual(AnalysisStageList.warningSize, 18)
    }

    func testMiniAnalysisSpinnerTrimBoundsFillThenEraseClockwise() {
        assertMiniSpinnerBounds(phase: 0, from: 0, to: 0)
        assertMiniSpinnerBounds(phase: 0.25, from: 0, to: 0.5)
        assertMiniSpinnerBounds(phase: 0.5, from: 0, to: 1)
        assertMiniSpinnerBounds(phase: 0.75, from: 0.5, to: 1)
        assertMiniSpinnerBounds(phase: 1, from: 1, to: 1)
    }

    private func assertMiniSpinnerBounds(
        phase: Double,
        from expectedFrom: CGFloat,
        to expectedTo: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let bounds = MiniAnalysisSpinner.trimBounds(for: phase)
        XCTAssertEqual(bounds.from, expectedFrom, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(bounds.to, expectedTo, accuracy: 0.0001, file: file, line: line)
    }

    func testMainTabCopyMatchesDesignSpec() {
        XCTAssertEqual(MainTabView.Copy.home, "Home")
        XCTAssertEqual(MainTabView.Copy.profile, "Profile")
    }

    func testProfileMetricsMatchDesignSpec() {
        XCTAssertEqual(ProfileView.Metrics.horizontalPadding, 24)
        XCTAssertEqual(ProfileView.Metrics.avatarOuterSize, 48)
        XCTAssertEqual(ProfileView.Metrics.avatarInnerSize, 40)
        XCTAssertEqual(ProfileView.Metrics.avatarStrokeWidth, 1)
        XCTAssertEqual(ProfileView.Metrics.headerTextLeadingPadding, 12)
        XCTAssertEqual(ProfileView.Metrics.headerTextVerticalSpacing, 6)
        XCTAssertEqual(ProfileView.Metrics.betaIconSize, 12)
        XCTAssertEqual(ProfileView.Metrics.betaIconTextSpacing, 4)
        XCTAssertEqual(ProfileView.Metrics.statsTopPadding, 24)
        XCTAssertEqual(ProfileView.Metrics.cardCornerRadius, 12)
        XCTAssertEqual(ProfileView.Metrics.statsCardHeight, 84)
        XCTAssertEqual(ProfileView.Metrics.cardSpacing, 12)
        XCTAssertEqual(ProfileView.Metrics.statsDividerHeight, 30)
        XCTAssertEqual(ProfileView.Metrics.creditsTopContentPadding, 12)
        XCTAssertEqual(ProfileView.Metrics.creditsHorizontalContentPadding, 16)
        XCTAssertEqual(ProfileView.Metrics.creditsInfoIconSize, 14)
        XCTAssertEqual(ProfileView.Metrics.creditsSparklesIconSize, 16)
        XCTAssertEqual(ProfileView.Metrics.creditsValueHeight, 27)
        XCTAssertEqual(ProfileView.Metrics.creditsHitHeight, 44)
        XCTAssertEqual(
            ProfileView.Metrics.creditsHitHorizontalExpansion,
            10
        )
        XCTAssertEqual(ProfileView.Metrics.creditsHitVerticalExpansion, 8.5)
        XCTAssertEqual(ProfileView.Metrics.inviteCardTopPadding, 12)
        XCTAssertEqual(ProfileView.Metrics.inviteCardHeight, 68)
        XCTAssertEqual(ProfileView.Metrics.inviteCardCornerRadius, 12)
        XCTAssertEqual(ProfileView.Metrics.inviteIconSize, 16)
        XCTAssertEqual(ProfileView.Metrics.inviteIconTextSpacing, 6)
        XCTAssertEqual(ProfileView.Metrics.inviteTopPadding, 13)
        XCTAssertEqual(ProfileView.Metrics.inviteCodeTopPadding, 8)
        XCTAssertEqual(ProfileView.Metrics.inviteButtonWidth, 72)
        XCTAssertEqual(ProfileView.Metrics.inviteButtonHeight, 32)
        XCTAssertEqual(ProfileView.Metrics.inviteButtonIconSize, 12)
        XCTAssertEqual(ProfileView.Metrics.inviteButtonIconTextSpacing, 6)
        XCTAssertEqual(ProfileView.Metrics.creditsDescriptionTopPadding, 12)
        XCTAssertEqual(ProfileView.Metrics.creditsBottomPadding, 16)
        XCTAssertEqual(ProfileView.Metrics.settingsCardHeight, 116)
        XCTAssertEqual(ProfileView.Metrics.settingsRowHeight, 58)
        XCTAssertEqual(ProfileView.Metrics.settingsIconContainerSize, 30)
        XCTAssertEqual(ProfileView.Metrics.settingsIconContainerCornerRadius, 8)
        XCTAssertEqual(ProfileView.Metrics.settingsIconSize, 18)
        XCTAssertEqual(ProfileView.Metrics.settingsIconTitleSpacing, 12)
        XCTAssertEqual(ProfileView.Metrics.disclosureSize, 14)
        XCTAssertEqual(ProfileView.Metrics.logoutButtonHeight, 48)
        XCTAssertEqual(ProfileView.Metrics.logoutButtonCornerRadius, 12)
        XCTAssertEqual(ProfileView.Metrics.logoutIconSize, 16)
        XCTAssertEqual(ProfileView.Metrics.logoutIconTextSpacing, 6)
        XCTAssertEqual(ProfileView.Metrics.deleteAccountTitleLineHeight, 16)
        XCTAssertEqual(ProfileView.Metrics.deleteAccountHitPadding, 8)
        XCTAssertEqual(ProfileView.Metrics.deleteAccountTopSpacing, 24)
        XCTAssertEqual(ProfileView.Metrics.tabBarBottomPadding, 56)
    }

    func testProfileCopyMatchesDesignSpec() {
        XCTAssertEqual(ProfileView.Copy.betaMember, "Beta Member")
        XCTAssertEqual(ProfileView.Copy.avatarAccessibility, "Profile avatar")
        XCTAssertEqual(ProfileView.Copy.copyInviteAccessibility, "Copy invite code")
        XCTAssertEqual(ProfileView.Copy.sessionsLabel, "Sessions")
        XCTAssertEqual(ProfileView.Copy.clipsLabel, "Clips made")
        XCTAssertEqual(ProfileView.Copy.reviewLabel, "Review saved")
        XCTAssertEqual(ProfileView.Copy.creditsTitle, "Your Credits")
        XCTAssertEqual(ProfileView.Copy.inviteLabel, "INVITE CODE")
        XCTAssertEqual(ProfileView.Copy.copy, "Copy")
        XCTAssertEqual(ProfileView.Copy.creditsDescription, "Earn 100 credits for every friend who joins with your code.")
        XCTAssertEqual(ProfileView.Copy.highlightedCreditsText, "100 credits")
        XCTAssertEqual(ProfileView.Copy.recordingTips, "Recording tips")
        XCTAssertEqual(ProfileView.Copy.about, "About Volosophy")
        XCTAssertEqual(
            ProfileView.Copy.aboutURL,
            URL(string: "https://volosophy.ai")
        )
        XCTAssertEqual(ProfileView.Copy.version, "v0.1")
        XCTAssertEqual(ProfileView.Copy.logout, "Log out")
        XCTAssertEqual(ProfileView.Copy.logoutConfirmationTitle, "Log out?")
        XCTAssertEqual(
            ProfileView.Copy.logoutConfirmationMessage,
            "Are you sure you want to log out?"
        )
        XCTAssertEqual(ProfileView.Copy.logoutConfirmationAction, "Log out")
        XCTAssertEqual(ProfileView.Copy.deleteAccount, "Delete Account")
        XCTAssertEqual(ProfileView.Copy.deleteConfirmationTitle, "Delete Account?")
        XCTAssertEqual(
            ProfileView.Copy.deleteConfirmationMessage,
            "This permanently deletes your account and app-owned account data."
        )
        XCTAssertEqual(ProfileView.Copy.deleteConfirmationAction, "Delete")
    }

    func testLogoutUsesTheSharedSecondLevelConfirmationLayer() throws {
        let source = try source(at: "Mavio/App/MainTabView.swift")

        XCTAssertTrue(source.contains("struct LogoutConfirmationLayer"))
        XCTAssertTrue(source.contains("logoutConfirmation.present(identity: identity)"))
        XCTAssertTrue(source.contains("logoutConfirmation.confirm("))
    }

    @MainActor
    func testLogoutConfirmationIsIdentityFencedCancelableAndSingleShot() {
        let confirmation = MainTabLogoutConfirmation()
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let replacement = UserSessionIdentity(userID: "replacement", generation: 2)
        var loggedOut: [UserSessionIdentity] = []

        confirmation.present(identity: identity)
        confirmation.cancel()
        confirmation.confirm(currentIdentity: identity, isLoggingOut: false) {
            loggedOut.append($0)
        }
        XCTAssertTrue(loggedOut.isEmpty)

        confirmation.present(identity: identity)
        confirmation.confirm(currentIdentity: replacement, isLoggingOut: false) {
            loggedOut.append($0)
        }
        XCTAssertTrue(loggedOut.isEmpty)

        confirmation.present(identity: identity)
        confirmation.confirm(currentIdentity: identity, isLoggingOut: false) {
            loggedOut.append($0)
        }
        confirmation.confirm(currentIdentity: identity, isLoggingOut: false) {
            loggedOut.append($0)
        }
        XCTAssertEqual(loggedOut, [identity])
    }

    func testProfileAboutRowUsesExternalLinkContract() throws {
        let source = try source(at: "Mavio/App/MainTabView.swift")

        XCTAssertTrue(source.contains("Link(destination: Copy.aboutURL)"))
        XCTAssertTrue(source.contains(
            ".accessibilityIdentifier(\"mavio.profile.main.about\")"
        ))
    }

    func testHomeMetricsMatchDesignSpec() {
        XCTAssertEqual(HomeView.Metrics.navBarHeight, 50)
        XCTAssertEqual(HomeView.Metrics.navHorizontalPadding, 24)
        XCTAssertEqual(HomeView.Metrics.logoWidth, 118)
        XCTAssertEqual(HomeView.Metrics.logoHeight, 18)
        XCTAssertEqual(HomeView.Metrics.betaBadgeWidth, 58)
        XCTAssertEqual(HomeView.Metrics.betaBadgeHeight, 16)
        XCTAssertEqual(HomeView.Metrics.betaBadgeCornerRadius, 9)
        XCTAssertEqual(HomeView.Metrics.creditIconSize, 14)
        XCTAssertEqual(HomeView.Metrics.creditIconTextSpacing, 4)
        XCTAssertEqual(HomeView.Metrics.creditHitHeight, 22)
        XCTAssertEqual(HomeView.Metrics.creditHitHorizontalExpansion, 10)
        XCTAssertEqual(HomeView.Metrics.creditFontSize, 14)
        XCTAssertEqual(HomeView.Metrics.heroAspectRatio, 168.0 / 375.0)
        XCTAssertEqual(HomeView.Metrics.titleFontSize, 26)
        XCTAssertEqual(HomeView.Metrics.heroTitleTopPadding, 10)
        XCTAssertEqual(HomeView.Metrics.contentTitleTopPadding, 32)
        XCTAssertEqual(HomeView.Metrics.taglineTopPadding, 14)
        XCTAssertEqual(HomeView.Metrics.subtitleTopPadding, 14)
        XCTAssertEqual(HomeView.Metrics.buttonTopPadding, 44)
        XCTAssertEqual(HomeView.Metrics.contentButtonTopPadding, 30)
        XCTAssertEqual(HomeView.Metrics.buttonSpacing, 16)
        XCTAssertEqual(HomeView.Metrics.horizontalPadding, 24)
        XCTAssertEqual(HomeView.Metrics.buttonHeight, 56)
        XCTAssertEqual(HomeView.Metrics.primaryButtonCornerRadius, 30)
        XCTAssertEqual(HomeView.Metrics.secondaryButtonCornerRadius, 32)
        XCTAssertEqual(HomeView.Metrics.sessionsTopPadding, 24)
        XCTAssertEqual(HomeView.Metrics.sessionRowHeight, 70)
        XCTAssertEqual(HomeView.Metrics.sessionThumbnailWidth, 80)
        XCTAssertEqual(HomeView.Metrics.sessionThumbnailHeight, 58)
        XCTAssertEqual(HomeView.Metrics.sessionDisclosureSize, 14)
        XCTAssertEqual(HomeView.Metrics.footerTopPaddingWithSessions, 16)
        XCTAssertEqual(HomeView.Metrics.footerTopPaddingWithoutSessions, 32)
        XCTAssertEqual(HomeView.Metrics.footerTopPadding(hasSessions: true), 16)
        XCTAssertEqual(HomeView.Metrics.footerTopPadding(hasSessions: false), 32)
        XCTAssertEqual(HomeView.Metrics.footerBottomPadding, 24)
        XCTAssertEqual(HomeView.Metrics.tabBarBottomPadding, 56)
    }

    func testHomeCopyMatchesDesignSpec() throws {
        XCTAssertEqual(HomeView.Copy.beta, "Beta v1.0")
        XCTAssertEqual(HomeView.Copy.title, "Skip the dead time\nReview every clip faster")
        XCTAssertEqual(HomeView.Copy.taglinePrefix, "Volosophy Rally Clipping")
        XCTAssertEqual(HomeView.Copy.taglineHighlight, "Free Forever")
        XCTAssertEqual(
            HomeView.Copy.subtitle,
            "Upload a tennis video.\nWe will remove the empty space between each point."
        )
        XCTAssertEqual(HomeView.Copy.upload, "Upload a video")
        XCTAssertEqual(HomeView.Copy.record, "Record now")
        XCTAssertEqual(HomeView.Copy.sessionsTitle, "Your Sessions")
        XCTAssertTrue(HomeView.Copy.footer.contains(HomeView.Copy.contactUs))
        XCTAssertTrue(HomeView.Copy.footer.contains(HomeView.Copy.joinCommunity))
        XCTAssertEqual(HomeView.Copy.contactURL, URL(string: "https://volosophy.ai/contact"))
        XCTAssertEqual(
            HomeView.Copy.joinCommunityURL,
            URL(string: "https://volosophy.ai/contact")
        )

        let source = try source(at: "Mavio/App/HomeView.swift")
        XCTAssertTrue(source.contains("text[range].link = Copy.contactURL"))
        XCTAssertTrue(source.contains("text[range].link = Copy.joinCommunityURL"))
    }

    func testHomeSessionSwipeAndDeletionCopyMatchesApprovedPolicy() {
        let policy = HomeSessionSwipePolicy.approved
        XCTAssertEqual(policy.edge, .trailing)
        XCTAssertTrue(policy.allowsFullSwipe)
        XCTAssertEqual(policy.actionTitle, "Delete")
        XCTAssertEqual(policy.systemImage, "trash")
        XCTAssertEqual(UIColor(policy.tint), UIColor(MavioUI.Colors.primary))
        XCTAssertEqual(MainTabSessionDeletionConfirmation.Copy.title, "Delete this session?")
        XCTAssertEqual(
            MainTabSessionDeletionConfirmation.Copy.message,
            "This permanently deletes this session and all its clips."
        )
        XCTAssertEqual(MainTabSessionDeletionConfirmation.Copy.confirm, "Delete")
        XCTAssertEqual(MainTabSessionDeletionConfirmation.Copy.cancel, "Cancel")
        XCTAssertEqual(
            MainTabSessionDeletionConfirmation.Copy.failureToast,
            "Couldn't delete session. Try again."
        )
    }

    func testHomeSessionsListIsFixedHeight() {
        XCTAssertEqual(HomeView.Metrics.sessionsListHeight(sessionCount: 0), 0)
        XCTAssertEqual(HomeView.Metrics.sessionsListHeight(sessionCount: 3), 210)
        XCTAssertFalse(HomeView.shouldShowSessions(sessionCount: 0))
        XCTAssertTrue(HomeView.shouldShowSessions(sessionCount: 1))
    }

    func testHomeHeaderLayoutKeepsEmptyStateAndMatchesContentStateDesign() throws {
        XCTAssertEqual(
            HomeView.headerLayout(sessionCount: 0),
            HomeView.HeaderLayout(
                showsHero: true,
                showsTagline: true,
                titleTopPadding: HomeView.Metrics.heroTitleTopPadding,
                titleHorizontalPadding: 0,
                titleLineSpacing: HomeView.Metrics.titleLineSpacing,
                subtitleTopPadding: HomeView.Metrics.subtitleTopPadding,
                subtitleLineSpacing: HomeView.Metrics.subtitleLineSpacing,
                buttonTopPadding: HomeView.Metrics.buttonTopPadding,
                textAlignment: .center,
                frameAlignment: .center
            )
        )

        XCTAssertEqual(
            HomeView.headerLayout(sessionCount: 1),
            HomeView.HeaderLayout(
                showsHero: false,
                showsTagline: false,
                titleTopPadding: HomeView.Metrics.contentTitleTopPadding,
                titleHorizontalPadding: HomeView.Metrics.horizontalPadding,
                titleLineSpacing: 0,
                subtitleTopPadding: HomeView.Metrics.subtitleTopPadding,
                subtitleLineSpacing: 0,
                buttonTopPadding: HomeView.Metrics.contentButtonTopPadding,
                textAlignment: .leading,
                frameAlignment: .leading
            )
        )

        let source = try source(at: "Mavio/App/HomeView.swift")
        XCTAssertTrue(source.contains(
            "let headerLayout = Self.headerLayout(sessionCount: sessions.count)"
        ))
        XCTAssertTrue(source.contains("title(layout: headerLayout)"))
        XCTAssertTrue(source.contains("if headerLayout.showsHero"))
        XCTAssertTrue(source.contains("if headerLayout.showsTagline"))
        for fragment in [
            ".padding(.top, headerLayout.titleTopPadding)",
            ".padding(.horizontal, headerLayout.titleHorizontalPadding)",
            ".lineSpacing(headerLayout.subtitleLineSpacing)",
            ".multilineTextAlignment(headerLayout.textAlignment)",
            "alignment: headerLayout.frameAlignment",
            ".padding(.top, headerLayout.subtitleTopPadding)",
            ".padding(.top, headerLayout.buttonTopPadding)",
            ".lineSpacing(layout.titleLineSpacing)",
            ".multilineTextAlignment(layout.textAlignment)",
            "alignment: layout.frameAlignment"
        ] {
            XCTAssertTrue(source.contains(fragment), "Missing header layout binding: \(fragment)")
        }
    }

    @MainActor
    func testHostedHomeSessionsListOffersOneDeleteActionForEveryRuntimeState() async throws {
        let sessions = [
            makeHomeSession(state: .active, phase: .downloadingSource),
            makeHomeSession(state: .active, phase: .detectingBallHits),
            makeHomeSession(state: .paused, phase: .preparingVideo),
            makeHomeSession(state: .failed, phase: .creatingClips),
            makeHomeSession(state: .completed, phase: .finalizingResults)
        ]
        var requestedIDs: [UUID] = []
        let list = HomeSessionsList(
            sessions: sessions,
            thumbnailURL: { _ in nil },
            thumbnailRevision: { _ in 0 },
            onOpenSession: { _ in },
            onRequestDeleteSession: { requestedIDs.append($0.id) }
        )
        let height = HomeView.Metrics.sessionsListHeight(sessionCount: sessions.count)
        let host = UIHostingController(rootView: list.frame(width: 342, height: height))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 342, height: height))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        await Task.yield()
        host.view.layoutIfNeeded()

        for session in sessions {
            let row = try XCTUnwrap(automationElement(
                withIdentifier: "mavio.home.session-row.\(session.id.uuidString)",
                in: host.view
            ))
            let deleteActions = row.accessibilityCustomActions?.filter {
                $0.name == "Delete"
            } ?? []
            XCTAssertEqual(deleteActions.count, 1)
            XCTAssertTrue(performAccessibilityAction(try XCTUnwrap(deleteActions.first)))
            XCTAssertEqual(requestedIDs.last, session.id)
        }
        XCTAssertEqual(requestedIDs, sessions.map(\.id))
    }

    func testHomeSessionListRendersApprovedNativeSwipePolicy() {
        let list = HomeSessionsList(
            sessions: [],
            thumbnailURL: { _ in nil },
            thumbnailRevision: { _ in 0 },
            onOpenSession: { _ in },
            onRequestDeleteSession: { _ in }
        )

        XCTAssertEqual(list.swipePolicy.edge, .trailing)
        XCTAssertTrue(list.swipePolicy.allowsFullSwipe)
        XCTAssertEqual(list.swipePolicy.actionTitle, "Delete")
        XCTAssertEqual(list.swipePolicy.systemImage, "trash")
        XCTAssertEqual(UIColor(list.swipePolicy.tint), UIColor(MavioUI.Colors.primary))
    }

    @MainActor
    func testHostedHomeSessionRowAndDeleteAccessibilityActionWireRealListCallbacks() async throws {
        let session = makeHomeSession()
        let actions = SessionRowActionProbe()
        let list = HomeSessionsList(
            sessions: [session],
            thumbnailURL: { _ in nil },
            thumbnailRevision: { _ in 0 },
            onOpenSession: { _ in actions.openCount += 1 },
            onRequestDeleteSession: { _ in actions.deleteRequestCount += 1 }
        )
        let host = UIHostingController(
            rootView: list.frame(width: 342, height: HomeView.Metrics.sessionRowHeight)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 342, height: 70))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        await Task.yield()
        host.view.layoutIfNeeded()

        let point = CGPoint(x: 335, y: 35)
        let hit = try XCTUnwrap(host.view.hitTest(point, with: nil))
        XCTAssertNotNil(ancestor(of: hit, matching: { $0 is UICollectionViewCell }))

        let row = try XCTUnwrap(
            automationElement(
                withIdentifier: "mavio.home.session-row.\(session.id.uuidString)",
                in: host.view
            )
        )
        let rowFrame = try XCTUnwrap(row.accessibilityFrame)
        let windowPoint = host.view.convert(point, to: window)
        let screenPoint = window.convert(windowPoint, to: nil)
        XCTAssertTrue(
            rowFrame.contains(screenPoint),
            "row frame \(rowFrame) must contain screen point \(screenPoint)"
        )
        XCTAssertTrue(row.accessibilityActivate())
        XCTAssertEqual(actions.openCount, 1)
        XCTAssertEqual(actions.deleteRequestCount, 0)

        let delete = try XCTUnwrap(
            row.accessibilityCustomActions?.first { $0.name == "Delete" }
        )
        XCTAssertTrue(performAccessibilityAction(delete))
        XCTAssertEqual(actions.openCount, 1)
        XCTAssertEqual(actions.deleteRequestCount, 1)
    }

    func testHomeSessionStatusCopyMatchesStateTable() {
        XCTAssertEqual(
            HomeSessionStatus.copy(state: .active, phase: .downloadingSource, failure: nil),
            "downloading"
        )
        XCTAssertEqual(
            HomeSessionStatus.copy(state: .paused, phase: .downloadingSource, failure: nil),
            "download paused"
        )

        let localPhases = AnalysisPhase.allCases.filter { $0 != .downloadingSource }
        for phase in localPhases {
            XCTAssertEqual(
                HomeSessionStatus.copy(state: .active, phase: phase, failure: nil),
                "analyzing"
            )
            XCTAssertEqual(
                HomeSessionStatus.copy(state: .paused, phase: phase, failure: nil),
                "analysis paused"
            )
        }

        XCTAssertEqual(
            HomeSessionStatus.copy(
                state: .failed,
                phase: .downloadingSource,
                failure: .download
            ),
            "download failed"
        )
        XCTAssertEqual(
            HomeSessionStatus.copy(
                state: .failed,
                phase: .preparingVideo,
                failure: .preparing
            ),
            "preparing failed"
        )
        XCTAssertEqual(
            HomeSessionStatus.copy(
                state: .failed,
                phase: .detectingBallHits,
                failure: .analysis
            ),
            "analysis failed"
        )
        XCTAssertNil(
            HomeSessionStatus.copy(state: .completed, phase: .finalizingResults, failure: nil)
        )
    }

    func testHomeSessionRouteDecision() {
        let sessionID = UUID()

        for state in [
            AnalysisSessionState.active,
            .paused,
            .failed
        ] {
            XCTAssertEqual(
                HomeSessionRoute.route(
                    sessionID: sessionID,
                    state: state,
                    hasClips: true
                ),
                .analysis(sessionID)
            )
        }
        XCTAssertEqual(
            HomeSessionRoute.route(
                sessionID: sessionID,
                state: .completed,
                hasClips: false
            ),
            .analysis(sessionID)
        )
        XCTAssertEqual(
            HomeSessionRoute.route(
                sessionID: sessionID,
                state: .completed,
                hasClips: true
            ),
            .clips(sessionID)
        )
    }

    func testTabBarVisibilityUsesOnlyTheSelectedPath() {
        XCTAssertTrue(MainTabView.shouldShowTabBar(
            selectedTab: .home,
            homePathIsEmpty: true,
            profilePathIsEmpty: false
        ))
        XCTAssertFalse(MainTabView.shouldShowTabBar(
            selectedTab: .home,
            homePathIsEmpty: false,
            profilePathIsEmpty: true
        ))
        XCTAssertTrue(MainTabView.shouldShowTabBar(
            selectedTab: .profile,
            homePathIsEmpty: false,
            profilePathIsEmpty: true
        ))
        XCTAssertFalse(MainTabView.shouldShowTabBar(
            selectedTab: .profile,
            homePathIsEmpty: true,
            profilePathIsEmpty: false
        ))
    }

    @MainActor
    func testAccountDeletionConfirmationHidesTabBar() {
        XCTAssertFalse(MainTabAccountDeletionConfirmation.shouldShowTabBar(
            selectedTab: .profile,
            homePathIsEmpty: true,
            profilePathIsEmpty: true,
            isPresented: true
        ))
        XCTAssertFalse(MainTabView.shouldShowTabBar(
            selectedTab: .home,
            homePathIsEmpty: true,
            profilePathIsEmpty: true,
            isDestructiveConfirmationPresented: true
        ))
    }

    @MainActor
    func testSessionDeletionConfirmationCapturesRequestWithoutDeleting() {
        let confirmation = MainTabSessionDeletionConfirmation()
        let request = AnalysisSessionDeletionRequest(
            id: UUID(),
            identity: UserSessionIdentity(userID: "account", generation: 1)
        )
        var deletedRequests: [AnalysisSessionDeletionRequest] = []

        confirmation.present(request)
        confirmation.present(AnalysisSessionDeletionRequest(id: UUID(), identity: request.identity))

        XCTAssertEqual(confirmation.presentedRequest, request)
        XCTAssertTrue(confirmation.isPresented)
        XCTAssertTrue(deletedRequests.isEmpty)
        confirmation.cancel()
        confirmation.confirm(currentIdentity: request.identity) {
            deletedRequests.append($0)
        }
        XCTAssertFalse(confirmation.isPresented)
        XCTAssertTrue(deletedRequests.isEmpty)
    }

    @MainActor
    func testSessionDeletionConfirmationIsIdentityFencedSingleShotAndSuppressesInFlightDuplicate() {
        let confirmation = MainTabSessionDeletionConfirmation()
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let replacement = UserSessionIdentity(userID: "other", generation: 2)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        var deletedRequests: [AnalysisSessionDeletionRequest] = []

        confirmation.present(request)
        confirmation.confirm(currentIdentity: replacement) { deletedRequests.append($0) }
        XCTAssertTrue(deletedRequests.isEmpty)
        XCTAssertFalse(confirmation.isPresented)

        confirmation.present(request)
        confirmation.identityDidChange(to: replacement)
        XCTAssertFalse(confirmation.isPresented)

        confirmation.present(request)
        confirmation.confirm(currentIdentity: identity) { deletedRequests.append($0) }
        confirmation.confirm(currentIdentity: identity) { deletedRequests.append($0) }
        confirmation.present(request)
        XCTAssertFalse(confirmation.isPresented)
        XCTAssertEqual(deletedRequests, [request])

        confirmation.deletionDidFinish(request.id)
        confirmation.present(request)
        XCTAssertTrue(confirmation.isPresented)
    }

    @MainActor
    func testSessionDeletionActionSuccessRemovesOnlyCapturedRowAndShowsNoToast() async {
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        let untouchedID = UUID()
        var rowIDs = [request.id, untouchedID]
        var warnings: [String] = []

        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { rowIDs.removeAll { $0 == request.id } },
            currentIdentity: { identity },
            sessionExists: { rowIDs.contains(request.id) },
            presentWarning: { warnings.append($0) }
        )

        XCTAssertEqual(rowIDs, [untouchedID])
        XCTAssertTrue(warnings.isEmpty)

        let finalRequest = AnalysisSessionDeletionRequest(id: untouchedID, identity: identity)
        await MainTabSessionDeletionAction.perform(
            request: finalRequest,
            delete: { rowIDs.removeAll { $0 == finalRequest.id } },
            currentIdentity: { identity },
            sessionExists: { rowIDs.contains(finalRequest.id) },
            presentWarning: { warnings.append($0) }
        )
        XCTAssertFalse(HomeView.shouldShowSessions(sessionCount: rowIDs.count))
        XCTAssertTrue(warnings.isEmpty)
    }

    @MainActor
    func testSessionDeletionActionFailureRetainsRowAndShowsWarningOnlyForCurrentIdentity() async {
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        var rowExists = true
        var warnings: [String] = []

        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { throw MavioUITestFailure.expected },
            currentIdentity: { identity },
            sessionExists: { rowExists },
            presentWarning: { warnings.append($0) }
        )
        XCTAssertTrue(rowExists)
        XCTAssertEqual(warnings, ["Couldn't delete session. Try again."])

        warnings.removeAll()
        rowExists = false
        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { throw MavioUITestFailure.expected },
            currentIdentity: { identity },
            sessionExists: { rowExists },
            presentWarning: { warnings.append($0) }
        )
        XCTAssertTrue(warnings.isEmpty)

        rowExists = true
        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { throw MavioUITestFailure.expected },
            currentIdentity: { UserSessionIdentity(userID: "other", generation: 2) },
            sessionExists: { rowExists },
            presentWarning: { warnings.append($0) }
        )
        XCTAssertTrue(warnings.isEmpty)
    }

    @MainActor
    func testSessionDeletionFailureWaitsForEveryDestructiveConfirmationBeforeStartingToast() async {
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        let feedback = MainTabSessionDeletionFailureFeedback()
        let rowIDs: Set<UUID> = [request.id]
        var presentedWarnings: [String] = []
        var sessionBIsPresented = true
        var accountConfirmationIsPresented = false

        await MainTabSessionDeletionAction.perform(
            request: request,
            delete: { throw MavioUITestFailure.expected },
            currentIdentity: { identity },
            sessionExists: { rowIDs.contains(request.id) },
            presentWarning: { _ in
                feedback.deletionFailed(
                    request,
                    isBlocked: sessionBIsPresented || accountConfirmationIsPresented,
                    currentIdentity: identity,
                    sessionExists: { rowIDs.contains($0) },
                    presentWarning: { presentedWarnings.append($0) }
                )
            }
        )

        XCTAssertTrue(presentedWarnings.isEmpty)
        sessionBIsPresented = false
        accountConfirmationIsPresented = true
        feedback.releaseIfPossible(
            isBlocked: sessionBIsPresented || accountConfirmationIsPresented,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        XCTAssertTrue(presentedWarnings.isEmpty)

        accountConfirmationIsPresented = false
        feedback.releaseIfPossible(
            isBlocked: sessionBIsPresented || accountConfirmationIsPresented,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        feedback.releaseIfPossible(
            isBlocked: false,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        XCTAssertEqual(presentedWarnings, ["Couldn't delete session. Try again."])
    }

    @MainActor
    func testDeferredSessionDeletionFailureDropsStaleIdentityAndRemovedRow() {
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let replacement = UserSessionIdentity(userID: "other", generation: 2)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        let feedback = MainTabSessionDeletionFailureFeedback()
        var rowIDs: Set<UUID> = [request.id]
        var presentedWarnings: [String] = []

        feedback.deletionFailed(
            request,
            isBlocked: true,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        feedback.releaseIfPossible(
            isBlocked: false,
            currentIdentity: replacement,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )

        feedback.deletionFailed(
            request,
            isBlocked: true,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        feedback.identityDidChange(to: replacement)
        feedback.releaseIfPossible(
            isBlocked: false,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )

        feedback.deletionFailed(
            request,
            isBlocked: true,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        rowIDs.remove(request.id)
        feedback.releaseIfPossible(
            isBlocked: false,
            currentIdentity: identity,
            sessionExists: { rowIDs.contains($0) },
            presentWarning: { presentedWarnings.append($0) }
        )
        XCTAssertTrue(presentedWarnings.isEmpty)
    }

    @MainActor
    func testHostedSessionDeletionModalRendersCopyAndWiresCancelThenDelete() async throws {
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        let request = AnalysisSessionDeletionRequest(id: UUID(), identity: identity)
        let confirmation = MainTabSessionDeletionConfirmation()
        let actions = SessionDeletionModalActionProbe()
        confirmation.present(request)
        let host = UIHostingController(rootView: HostedSessionDeletionConfirmation(
            confirmation: confirmation,
            identity: identity,
            actions: actions
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        await Task.yield()
        host.view.layoutIfNeeded()

        let backgroundHit = try XCTUnwrap(host.view.hitTest(CGPoint(x: 12, y: 12), with: nil))
        XCTAssertFalse(hasAccessibilityIdentifier(
            "mavio.session-deletion.background",
            in: backgroundHit
        ))
        _ = backgroundHit.accessibilityActivate()
        XCTAssertEqual(actions.backgroundCount, 0)
        let hiddenBackground = automationElement(
            withIdentifier: "mavio.session-deletion.background",
            in: host.view
        )
        if let hiddenBackground {
            XCTAssertTrue(hiddenBackground.accessibilityElementsHidden)
        }

        let title = try XCTUnwrap(automationElement(
            withIdentifier: "mavio.destructive-confirmation.title",
            in: host.view
        ))
        let message = try XCTUnwrap(automationElement(
            withIdentifier: "mavio.destructive-confirmation.message",
            in: host.view
        ))
        XCTAssertEqual(
            title.accessibilityLabel,
            MainTabSessionDeletionConfirmation.Copy.title
        )
        XCTAssertEqual(
            message.accessibilityLabel,
            MainTabSessionDeletionConfirmation.Copy.message
        )

        let cancel = try XCTUnwrap(automationElement(
            withIdentifier: "mavio.destructive-confirmation.cancel",
            in: host.view
        ))
        XCTAssertEqual(cancel.accessibilityLabel, MainTabSessionDeletionConfirmation.Copy.cancel)
        XCTAssertTrue(cancel.accessibilityActivate())
        XCTAssertFalse(confirmation.isPresented)
        XCTAssertTrue(actions.deletedRequests.isEmpty)

        confirmation.present(request)
        await Task.yield()
        host.view.layoutIfNeeded()
        let confirm = try XCTUnwrap(automationElement(
            withIdentifier: "mavio.destructive-confirmation.confirm",
            in: host.view
        ))
        XCTAssertEqual(confirm.accessibilityLabel, MainTabSessionDeletionConfirmation.Copy.confirm)
        XCTAssertTrue(confirm.accessibilityActivate())
        XCTAssertFalse(confirmation.isPresented)
        XCTAssertEqual(actions.deletedRequests, [request])
        XCTAssertTrue(confirm.accessibilityActivate())
        XCTAssertEqual(actions.deletedRequests, [request])
    }

    func testAccountDeletionEligibilityRequiresIdentityAndNoAccountActionsInProgress() {
        let identity = UserSessionIdentity(userID: "account", generation: 1)

        XCTAssertFalse(ProfileView.canRequestAccountDeletion(
            identity: nil,
            isDeletingAccount: false,
            isLoggingOut: false,
            isLocallyLoggingOut: false
        ))
        XCTAssertTrue(ProfileView.canRequestAccountDeletion(
            identity: identity,
            isDeletingAccount: false,
            isLoggingOut: false,
            isLocallyLoggingOut: false
        ))
        XCTAssertFalse(ProfileView.canRequestAccountDeletion(
            identity: identity,
            isDeletingAccount: true,
            isLoggingOut: false,
            isLocallyLoggingOut: false
        ))
        XCTAssertFalse(ProfileView.canRequestAccountDeletion(
            identity: identity,
            isDeletingAccount: false,
            isLoggingOut: true,
            isLocallyLoggingOut: false
        ))
        XCTAssertFalse(ProfileView.canRequestAccountDeletion(
            identity: identity,
            isDeletingAccount: false,
            isLoggingOut: false,
            isLocallyLoggingOut: true
        ))
    }

    @MainActor
    func testAccountDeletionConfirmationDismissesForIdentityReplacement() {
        let confirmation = MainTabAccountDeletionConfirmation()
        let accountA = UserSessionIdentity(userID: "account-a", generation: 1)
        let accountB = UserSessionIdentity(userID: "account-b", generation: 2)
        var deleteCount = 0

        confirmation.present(identity: accountA)
        confirmation.identityDidChange(to: accountB)
        XCTAssertFalse(confirmation.isPresented)

        confirmation.present(identity: accountA)
        confirmation.confirm(currentIdentity: accountB, isDeletingAccount: false) { _ in
            deleteCount += 1
        }
        XCTAssertFalse(confirmation.isPresented)
        XCTAssertEqual(deleteCount, 0)
    }

    @MainActor
    func testAccountDeletionConfirmationPassesCapturedIdentityAfterDismissalAndIsSingleShot() {
        let confirmation = MainTabAccountDeletionConfirmation()
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        var deleteCount = 0

        confirmation.present(identity: identity)
        confirmation.confirm(currentIdentity: identity, isDeletingAccount: false) {
            XCTAssertEqual($0, identity)
            XCTAssertFalse(confirmation.isPresented)
            deleteCount += 1
        }
        confirmation.confirm(currentIdentity: identity, isDeletingAccount: false) { _ in
            deleteCount += 1
        }

        confirmation.present(identity: identity)
        confirmation.confirm(currentIdentity: identity, isDeletingAccount: true) { _ in
            deleteCount += 1
        }

        XCTAssertFalse(confirmation.isPresented)
        XCTAssertEqual(deleteCount, 1)
    }

    @MainActor
    func testAccountDeletionConfirmationCancelDoesNotDelete() {
        let confirmation = MainTabAccountDeletionConfirmation()
        let identity = UserSessionIdentity(userID: "account", generation: 1)
        var deleteCount = 0

        confirmation.present(identity: identity)
        confirmation.cancel()
        confirmation.confirm(currentIdentity: identity, isDeletingAccount: false) { _ in
            deleteCount += 1
        }

        XCTAssertFalse(confirmation.isPresented)
        XCTAssertEqual(deleteCount, 0)
    }

    @MainActor
    func testHostedAccountDeletionModalBlocksBackgroundAndWiresActions() async throws {
        let actions = AccountDeletionModalActionProbe()
        let layer = AccountDeletionConfirmationLayer(
            isPresented: true,
            onConfirm: { actions.confirmCount += 1 },
            onCancel: { actions.cancelCount += 1 }
        ) {
            Button("Background") { actions.backgroundCount += 1 }
                .accessibilityIdentifier("mavio.account-deletion.background")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        let host = UIHostingController(rootView: layer)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        await Task.yield()
        host.view.layoutIfNeeded()

        let backgroundHit = try XCTUnwrap(host.view.hitTest(CGPoint(x: 12, y: 12), with: nil))
        XCTAssertFalse(hasAccessibilityIdentifier(
            "mavio.account-deletion.background",
            in: backgroundHit
        ))
        _ = backgroundHit.accessibilityActivate()
        XCTAssertEqual(actions.backgroundCount, 0)

        layer.onConfirm()
        layer.onCancel()
        XCTAssertEqual(actions.confirmCount, 1)
        XCTAssertEqual(actions.cancelCount, 1)
    }

    func testContentViewHidesExternalOverlaysDuringAccountDeletionConfirmation() {
        XCTAssertFalse(ContentView.shouldShowExternalOverlays(
            isLogoutPresented: true,
            isAccountDeletionPresented: false
        ))
        XCTAssertFalse(ContentView.shouldShowExternalOverlays(isAccountDeletionPresented: true))
        XCTAssertTrue(ContentView.shouldShowExternalOverlays(isAccountDeletionPresented: false))
        XCTAssertFalse(ContentView.shouldShowExternalOverlays(
            isAccountDeletionPresented: false,
            isSessionDeletionPresented: true
        ))
    }

    @MainActor
    func testCompletionNavigationRequiresExactVisibleUploadRoute() {
        let completedSessionID = UUID()
        let otherSessionID = UUID()
        let flow = HomeAnalysisFlow()

        flow.path = [.analysis(otherSessionID)]
        XCTAssertFalse(flow.showClipsAfterCompletion(completedSessionID))
        XCTAssertEqual(flow.path, [.analysis(otherSessionID)])

        flow.showHome()
        XCTAssertFalse(flow.showClipsAfterCompletion(completedSessionID))
        XCTAssertTrue(flow.path.isEmpty)

        flow.path = [.videoPicker]
        XCTAssertFalse(flow.showClipsAfterCompletion(completedSessionID))
        XCTAssertEqual(flow.path, [.videoPicker])

        flow.path = [.analysis(completedSessionID)]
        XCTAssertTrue(flow.showClipsAfterCompletion(completedSessionID))
        XCTAssertEqual(flow.path, [.clips(completedSessionID)])
    }

    @MainActor
    func testCompletionNavigationRelooksUpSessionAfterProductionHold() async throws {
        let sessionID = UUID()
        var session: AnalysisSession? = makeHomeSession(
            id: sessionID,
            state: .completed,
            hasClips: true
        )
        let flow = HomeAnalysisFlow()
        flow.path = [.analysis(sessionID)]
        let removalGate = MavioUIHoldGate()
        let removalTask = Task { @MainActor in
            await MainTabCompletionNavigation.perform(
                sessionID: sessionID,
                hold: { _ in try await removalGate.wait() },
                session: { session?.id == $0 ? session : nil },
                navigate: { flow.showClipsAfterCompletion($0) }
            )
        }

        try await waitUntil { await removalGate.isWaiting }
        session = nil
        await removalGate.release()
        await removalTask.value
        XCTAssertEqual(flow.path, [.analysis(sessionID)])

        session = makeHomeSession(id: sessionID, state: .completed, hasClips: true)
        let navigationGate = MavioUIHoldGate()
        let navigationTask = Task { @MainActor in
            await MainTabCompletionNavigation.perform(
                sessionID: sessionID,
                hold: { _ in try await navigationGate.wait() },
                session: { session?.id == $0 ? session : nil },
                navigate: { flow.showClipsAfterCompletion($0) }
            )
        }

        try await waitUntil { await navigationGate.isWaiting }
        await navigationGate.release()
        await navigationTask.value
        XCTAssertEqual(flow.path, [.clips(sessionID)])
    }

    @MainActor
    func testMainViewsLoadInHostingController() {
        XCTAssertNotNil(UIHostingController(rootView: MainTabView()).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                HomeView(
                    coordinator: AnalysisSessionCoordinator(),
                    flow: HomeAnalysisFlow()
                )
            }
        ).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack(
                path: .constant([ProfileRoute.credits])
            ) {
                ProfileView()
                    .navigationDestination(
                        for: ProfileRoute.self
                    ) { route in
                        switch route {
                        case .credits:
                            CreditsView()
                        }
                    }
            }
        ).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView()
            }
        ).view)
    }

    @MainActor
    func testRecordingGuidePagesLoadInHostingController() {
        for page in RecordingGuidePage.allCases {
            let controller = UIHostingController(
                rootView: RecordingGuideView(
                    page: page,
                    isTransitioning: false,
                    onAction: { _ in }
                )
            )
            controller.loadViewIfNeeded()
            XCTAssertNotNil(controller.view)
            XCTAssertFalse(containsScrollView(controller.view))
        }

        let profileFinalPage = UIHostingController(
            rootView: RecordingGuideView(
                page: .betterResults,
                isTransitioning: false,
                skipNextTime: true,
                finalActionTitle: "Done",
                onAction: { _ in }
            )
        )
        profileFinalPage.loadViewIfNeeded()
        XCTAssertNotNil(profileFinalPage.view)
        XCTAssertFalse(containsScrollView(profileFinalPage.view))
    }

    private func containsScrollView(_ view: UIView) -> Bool {
        view is UIScrollView || view.subviews.contains(where: containsScrollView)
    }

    private func firstScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView { return scrollView }
        return view.subviews.lazy.compactMap(firstScrollView).first
    }

    private func imageView(
        withAccessibilityIdentifier identifier: String,
        in view: UIView
    ) -> UIImageView? {
        if let imageView = view as? UIImageView,
           imageView.accessibilityIdentifier == identifier {
            return imageView
        }

        return view.subviews.lazy.compactMap {
            self.imageView(withAccessibilityIdentifier: identifier, in: $0)
        }.first
    }

    private func hasAccessibilityIdentifier(_ identifier: String, in view: UIView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate.accessibilityIdentifier == identifier { return true }
            current = candidate.superview
        }
        return false
    }

    private func ancestor(
        of view: UIView,
        matching predicate: (UIView) -> Bool
    ) -> UIView? {
        var candidate: UIView? = view
        while let current = candidate {
            if predicate(current) { return current }
            candidate = current.superview
        }
        return nil
    }

    private func automationElement(
        withIdentifier identifier: String,
        in root: UIView
    ) -> AnyObject? {
        var visited: Set<ObjectIdentifier> = []

        func find(_ object: AnyObject) -> AnyObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if object.accessibilityIdentifier == identifier { return object }

            if let view = object as? UIView {
                for child in view.subviews {
                    if let match = find(child) { return match }
                }
            }
            for child in object.automationElements ?? [] {
                if let match = find(child as AnyObject) { return match }
            }
            return nil
        }

        return find(root)
    }

    private func performAccessibilityAction(_ action: UIAccessibilityCustomAction) -> Bool {
        guard let actionHandler = action.actionHandler else { return false }
        return actionHandler(action)
    }

    private func source(at relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: repositoryRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func makeHomeSession(
        id: UUID = UUID(),
        state: AnalysisSessionState = .paused,
        phase: AnalysisPhase? = nil,
        hasClips: Bool = false
    ) -> AnalysisSession {
        let clip = AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(.zero),
            memberHitIDs: [],
            thumbnailFileName: "clip.png",
            cachedExportFileName: nil
        )
        return AnalysisSession(
            id: id,
            ownerUserID: "account",
            title: "Morning Session",
            createdAt: .distantPast,
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 0,
            sourceModificationDate: .distantPast,
            originalDuration: PersistedMediaTime(
                CMTime(seconds: 60, preferredTimescale: 600)
            ),
            analysisOptionsVersion: 1,
            state: state,
            phase: phase ?? (state == .completed ? .finalizingResults : .preparingVideo),
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: state == .completed ? "Complete" : "Preparing video",
            stageFraction: state == .completed ? 1 : 0,
            overallFraction: state == .completed ? 1 : 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: hasClips ? [clip] : [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: hasClips ? 1 : 0
        )
    }

    @MainActor
    private func waitUntil(
        timeout: Duration = .seconds(2),
        condition: @escaping @MainActor () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw MavioUITestTimeout()
    }

    func testAppFontsAreRegisteredInInfoPlist() throws {
        let plistURL = try XCTUnwrap(Bundle.main.url(forResource: "Info", withExtension: "plist"))
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])

        XCTAssertEqual(plist["UIAppFonts"] as? [String], appFontFiles)
    }

    func testAppFontFilesAreBundled() {
        for fontFile in appFontFiles {
            XCTAssertNotNil(
                Bundle.main.url(forResource: fontFile, withExtension: nil),
                "\(fontFile) should be copied into the app bundle"
            )
        }
    }
}

@MainActor
private final class AccountDeletionModalActionProbe {
    var backgroundCount = 0
    var confirmCount = 0
    var cancelCount = 0
}

@MainActor
private final class SessionRowActionProbe {
    var openCount = 0
    var deleteRequestCount = 0
}

@MainActor
private final class SessionDeletionModalActionProbe {
    var backgroundCount = 0
    var deletedRequests: [AnalysisSessionDeletionRequest] = []
}

@MainActor
private struct HostedSessionDeletionConfirmation: View {
    @ObservedObject var confirmation: MainTabSessionDeletionConfirmation
    let identity: UserSessionIdentity
    let actions: SessionDeletionModalActionProbe

    var body: some View {
        SessionDeletionConfirmationLayer(
            isPresented: confirmation.isPresented,
            onConfirm: {
                confirmation.confirm(currentIdentity: identity) {
                    actions.deletedRequests.append($0)
                }
            },
            onCancel: { confirmation.cancel() }
        ) {
            Button("Background") { actions.backgroundCount += 1 }
                .accessibilityIdentifier("mavio.session-deletion.background")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private enum MavioUITestFailure: Error {
    case expected
}

private struct MavioUITestTimeout: Error {}

@MainActor
private final class MavioUIFactoryCounter {
    private(set) var count = 0

    func increment() {
        count += 1
    }
}

private actor MavioUITaskCompletion {
    private(set) var isFinished = false

    func finish() {
        isFinished = true
    }
}

private actor MavioUIHoldGate {
    private(set) var isWaiting = false
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async throws {
        isWaiting = true
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
        try Task.checkCancellation()
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

private actor MavioUILifecycleService: PhotoLibraryVideoServing {
    private(set) var videoCallCount = 0
    private var suspendsNextVideoRequest = false
    private var videoContinuation: CheckedContinuation<Void, Never>?

    func authorization() async -> PhotoLibraryAuthorization { .authorized }

    func requestAuthorization() async -> PhotoLibraryAuthorization { .authorized }

    func videos() async throws -> [PhotoLibraryVideo] {
        videoCallCount += 1
        if suspendsNextVideoRequest {
            suspendsNextVideoRequest = false
            await withCheckedContinuation { continuation in
                videoContinuation = continuation
            }
        }
        return [PhotoLibraryVideo(
            id: "album-video",
            creationDate: nil,
            duration: 1
        )]
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        .local
    }

    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {}

    func suspendNextVideoRequest() {
        suspendsNextVideoRequest = true
    }

    func completeVideoRequest() {
        videoContinuation?.resume()
        videoContinuation = nil
    }
}

private actor MavioUISuspendingResetLoader: AlbumThumbnailLoading {
    private(set) var isResetStarted = false
    private(set) var resetCallCount = 0
    private var resetContinuation: CheckedContinuation<Void, Never>?

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> AsyncStream<AlbumThumbnailUpdate> {
        AsyncStream { $0.finish() }
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async {}

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data? { nil }

    func invalidate(_ identifiers: Set<String>) async {}

    func handleMemoryWarning() async {}

    func reset() async {
        resetCallCount += 1
        isResetStarted = true
        await withCheckedContinuation { continuation in
            resetContinuation = continuation
        }
    }

    func completeReset() {
        resetContinuation?.resume()
        resetContinuation = nil
    }
}

private actor MavioUIImmediateLoader: AlbumThumbnailLoading {
    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> AsyncStream<AlbumThumbnailUpdate> {
        AsyncStream { $0.finish() }
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async {}

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data? { nil }

    func invalidate(_ identifiers: Set<String>) async {}
    func handleMemoryWarning() async {}
    func reset() async {}
}

private func opaqueBlackPixelCount(in image: UIImage) throws -> Int {
    let cgImage = try XCTUnwrap(image.cgImage)
    let width = cgImage.width
    let height = cgImage.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = try XCTUnwrap(CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

    return stride(from: 0, to: pixels.count, by: 4).reduce(into: 0) { count, offset in
        let red = pixels[offset]
        let green = pixels[offset + 1]
        let blue = pixels[offset + 2]
        let alpha = pixels[offset + 3]
        if alpha >= 240, red <= 32, green <= 32, blue <= 32 {
            count += 1
        }
    }
}
