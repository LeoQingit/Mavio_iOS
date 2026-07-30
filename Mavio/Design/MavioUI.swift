import SwiftUI

enum MavioUI {
    enum Layout {
        static let topContentEdge: CGFloat = 68

        static func topPadding(safeAreaTop: CGFloat) -> CGFloat {
            max(topContentEdge - safeAreaTop, 0)
        }
    }

    enum Assets {
        static let loginRegistrationBackground = "login_registration_background"
        static let launchVolosophyLogo = "launch_volosophy_logo"
        static let logo = "mavio_logo"
        static let iconNavBack = "icon_nav_back"
        static let iconNavBackNavigation = "icon_nav_back_navigation"
        static let iconInputUser = "icon_input_user"
        static let iconInputEmail = "icon_input_email"
        static let iconInputPassword = "icon_input_password"
        static let iconPasswordHidden = "icon_password_hidden"
        static let iconPasswordVisible = "icon_password_visible"
        static let logoApple = "logo_apple"
        static let iconGift = "icon_gift"
        static let iconGiftMuted = "icon_gift_muted"
        static let iconClose = "icon_close"
        static let iconFullScreenClose = "icon_full_screen_close"
        static let iconCheck = "icon_check"
        static let iconSuccessCheck = "icon_success_check"
        static let homeDefaultHeroPreview = "home_default_hero_preview"
        static let iconUploadMuted = "icon_upload_muted"
        static let iconCamera = "icon_camera"
        static let iconAnalysisSpinner = "icon_analysis_spinner"
        static let iconRetry = "icon_retry"
        static let iconAnalysisWarning = "icon_analysis_warning"
        static let iconToastSuccess = "icon_toast_success"
        static let iconAnalysisStepPreparing = "icon_analysis_step_preparing"
        static let iconAnalysisStepComplete = "icon_analysis_step_complete"
        static let iconAnalysisStepDetectingBallHits = "icon_analysis_step_detecting_ball_hits"
        static let iconAnalysisStepDetectingBallHitsComplete = "icon_analysis_step_detecting_ball_hits_complete"
        static let iconAnalysisStepCreatingClips = "icon_analysis_step_creating_clips"
        static let iconAnalysisStepCreatingClipsComplete = "icon_analysis_step_creating_clips_complete"
        static let iconAnalysisStepGeneratingSummary = "icon_analysis_step_generating_summary"
        static let iconAnalysisStepGeneratingSummaryComplete = "icon_analysis_step_generating_summary_complete"
        static let iconAnalysisStepFinalizingResults = "icon_analysis_step_finalizing_results"
        static let iconAnalysisStepFinalizingResultsComplete = "icon_analysis_step_finalizing_results_complete"
        static let iconSummaryReviewClips = "icon_summary_review_clips"
        static let iconSummaryPeakIntensity = "icon_summary_peak_intensity"
        static let iconTabHomeSelected = "icon_tab_home_selected"
        static let iconTabProfile = "icon_tab_profile"
        static let logoVolosophyWordmark = "logo_volosophy_wordmark"
        static let iconSparkles = "icon_sparkles"
        static let iconBetaMember = "icon_beta_member"
        static let avatarDefault = "avatar_default"
        static let iconInfoMuted = "icon_info_muted"
        static let iconCreditsSparkles = "icon_credits_sparkles"
        static let iconCreditsNotice = "icon_credits_notice"
        static let creditBalanceSparkles = "icon_credit_balance_sparkles"
        static let iconCreditUnlockAICoach = "icon_credit_unlock_ai_coach"
        static let iconCreditUnlockHighlightReels = "icon_credit_unlock_highlight_reels"
        static let iconCreditUnlockCloudStorage = "icon_credit_unlock_cloud_storage"
        static let iconCreditUnlockSwagBox = "icon_credit_unlock_swag_box"
        static let iconCreditUnlockVolosMachine = "icon_credit_unlock_volos_machine"
        static let iconCreditHistoryCheckIn = "icon_credit_history_check_in"
        static let creditHistoryFriendJoined = "icon_credit_history_friend_joined"
        static let iconInviteCodeGiftMuted = "icon_invite_code_gift_muted"
        static let iconRecordingTips = "icon_recording_tips"
        static let iconAboutInfo = "icon_about_info"
        static let iconTabHome = "icon_tab_home"
        static let iconTabProfileSelected = "icon_tab_profile_selected"
        static let signupSuccessBackground = "signup_success_background"
        static let iconRowDisclosure = "icon_row_disclosure"
        static let iconCopy = "icon_copy"
        static let iconLogout = "icon_logout"
        static let iconClipPlay = "icon_clip_play"
        static let iconClipPause = "icon_clip_pause"
        static let iconWatchOriginal = "icon_watch_original"
        static let iconClipEmptyVideo = "icon_clip_empty_video"
        static let iconClipDownload = "icon_clip_download"
        static let iconClipDownloadDisabled = "icon_clip_download_disabled"
        static let iconClipStitch = "icon_clip_stitch"
        static let iconClipStitchDisabled = "icon_clip_stitch_disabled"
        static let iconClipDelete = "icon_clip_delete"
        static let iconClipDeleteDisabled = "icon_clip_delete_disabled"
        static let iconClipSelect = "icon_clip_select"
        static let iconClipSelected = "icon_clip_selected"
        static let iconAlbumSelected = "icon_album_selected"
        static let iconAlbumCloud = "icon_album_cloud"
        static let iconClipCancel = "icon_clip_cancel"
        static let iconPlaybackSpeedSelected = "icon_playback_speed_selected"
        static let recordingGuideClose = "recording_guide_close"
        static let recordingGuideNext = "recording_guide_next"
        static let recordingGuideBack = "recording_guide_back"
        static let recordingTripodNext = "recording_tripod_next"
        static let recordingTripod = "recording_tripod"
        static let recordingHeightGood = "recording_height_good"
        static let recordingHeightBetter = "recording_height_better"
        static let recordingHeightOptimal = "recording_height_optimal"
        static let recordingHeightSuboptimal = "recording_height_suboptimal"
        static let recordingZoomGood = "recording_zoom_good"
        static let recordingZoomBetter = "recording_zoom_better"
        static let recordingZoomOptimal = "recording_zoom_optimal"
        static let recordingZoomSuboptimal = "recording_zoom_suboptimal"
        static let recordingReminderShade = "recording_reminder_shade"
        static let recordingReminderFitnessFocus = "recording_reminder_fitness_focus"
        static let recordingReminderLowPower = "recording_reminder_low_power"
        static let recordingGuideCamera = "recording_guide_camera"
        static let recordingGuideMountTooLowCard = "recording_guide_mount_too_low_card"
        static let recordingGuideMountHighCard = "recording_guide_mount_high_card"
        static let recordingGuideFrameTooWideCard = "recording_guide_frame_too_wide_card"
        static let recordingGuideFrameCorrectCard = "recording_guide_frame_correct_card"
        static let recordingGuideFrameTooTightCard = "recording_guide_frame_too_tight_card"
        static let recordingGuideShadeCard = "recording_guide_shade_card"
        static let recordingGuideCallsMutedCard = "recording_guide_calls_muted_card"
        static let recordingGuideSteadyMountCard = "recording_guide_steady_mount_card"
        static let recordingGuideMountCorrectBadge = "recording_guide_mount_correct_badge"
        static let recordingGuideMountWrongBadge = "recording_guide_mount_wrong_badge"
        static let recordingGuideFrameTooWideBadge = "recording_guide_frame_too_wide_badge"
        static let recordingGuideFrameCorrectBadge = "recording_guide_frame_correct_badge"
        static let recordingGuideFrameTooTightBadge = "recording_guide_frame_too_tight_badge"
        static let recordingGuideCloseIcon = "recording_guide_close_icon"
        static let recordingGuideBackDisabledIcon = "recording_guide_back_disabled_icon"
        static let recordingGuideBackActiveIcon = "recording_guide_back_active_icon"
        static let recordingGuideNextActiveIcon = "recording_guide_next_active_icon"
        static let recordingGuideStartIcon = "recording_guide_start_icon"
        static let recordingGuideCheckboxChecked = "recording_guide_checkbox_checked"
    }

    enum Colors {
        static let primaryHex: UInt32 = 0xCBFF3D
        static let backgroundHex: UInt32 = 0x0C0C10
        static let inputFillHex: UInt32 = 0x14141A
        static let textPrimaryHex: UInt32 = 0xFFFFFF
        static let textSecondaryHex: UInt32 = 0x727285
        static let buttonTextHex: UInt32 = 0x1D1D1D
        static let cardBackgroundHex: UInt32 = 0x15171D
        static let dataHex: UInt32 = 0x627548
        static let toastFillHex: UInt32 = 0x212126

        static let inputStrokeOpacity = 0.05
        static let toastBorderOpacity = 0.05
        static let toastShadowOpacity = 0.16
        static let textPrimaryMutedOpacity = 0.5

        static let primary = Color(hex: primaryHex)
        static let background = Color(hex: backgroundHex)
        static let inputFill = Color(hex: inputFillHex)
        static let inputStroke = Color(hex: textPrimaryHex, opacity: inputStrokeOpacity)
        static let textPrimary = Color(hex: textPrimaryHex)
        static let textPrimaryMuted = Color(hex: textPrimaryHex, opacity: textPrimaryMutedOpacity)
        static let textSecondary = Color(hex: textSecondaryHex)
        static let buttonText = Color(hex: buttonTextHex)
        static let cardBackground = Color(hex: cardBackgroundHex)
        static let data = Color(hex: dataHex)
        static let toastFill = Color(hex: toastFillHex)
    }

    enum Typography {
        enum FontName {
            static let inter = "Inter"
            static let interRegular = "Inter-Regular"
            static let interMedium = "Inter-Regular_Medium"
            static let interSemiBold = "Inter-Regular_SemiBold"
            static let interBold = "Inter-Regular_Bold"
            static let sansation = "Sansation"
        }

        enum Size {
            static let display: CGFloat = 26
            static let largeTitle: CGFloat = 24
            static let title: CGFloat = 20
            static let headline: CGFloat = 18
            static let body: CGFloat = 16
            static let callout: CGFloat = 15
            static let subheadline: CGFloat = 14
            static let footnote: CGFloat = 13
            static let caption: CGFloat = 12
            static let overline: CGFloat = 11
            static let micro: CGFloat = 10
            static let nano: CGFloat = 9
        }

        static func inter(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            Font.custom(interFontName(for: weight), size: size)
        }

        static func interFontName(for weight: Font.Weight = .regular) -> String {
            if weight == .bold {
                return FontName.interBold
            }

            if weight == .semibold {
                return FontName.interSemiBold
            }

            if weight == .medium {
                return FontName.interMedium
            }

            return FontName.interRegular
        }

        static func sansation(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            Font.custom(FontName.sansation, size: size).weight(weight)
        }
    }
}

enum RecordingDesign {
    enum Color {
        static let backgroundHex: UInt32 = 0x0C0C10
        static let reminderCardHex: UInt32 = 0x131317
        static let secondaryTextOpacity = 0.8
        static let controlBackgroundOpacity = 0.1
        static let controlPressedBackgroundOpacity = 0.18
        static let goodHex: UInt32 = 0xFFCC00
        static let betterHex: UInt32 = 0xFF9500
        static let optimalHex: UInt32 = 0x34C759
        static let suboptimalHex: UInt32 = 0x93E003
    }

    enum Typography {
        static let titleSize: CGFloat = 16
        static let titleLineHeight: CGFloat = 19
        static let skipSize: CGFloat = 14
        static let skipLineHeight: CGFloat = 17
        static let bodySize: CGFloat = 14
        static let bodyLineHeight: CGFloat = 17
        static let labelLineHeight: CGFloat = 16
    }

    enum Size {
        static let navigationControlDiameter: CGFloat = 56
        static let navigationIcon: CGFloat = 32
        static let tripod = CGSize(width: 300, height: 200)
        static let guidelineImage = CGSize(width: 142, height: 110)
        static let reminderCard = CGSize(width: 360, height: 218)
        static let reminderIcon: CGFloat = 40
        static let finalActionDiameter: CGFloat = 80
    }

    enum Spacing {
        static let titleTopSafeArea: CGFloat = 38
        static let skipTopSafeArea: CGFloat = 70
        static let navigationHorizontalSafeEdge: CGFloat = 32
        static let guidelineImage: CGFloat = 7
        static let tripodCaptionTop: CGFloat = 24
        static let guidelineDescriptionTop: CGFloat = 23
        static let reminderCardCornerRadius: CGFloat = 16
        static let reminderIconLeading: CGFloat = 24
        static let reminderRowCenterSpacing: CGFloat = 62
        static let reminderIconTextGap: CGFloat = 24
    }

    enum Motion {
        static let controlPressedDuration = 0.1
        static let guideTransitionDuration = 0.25
        static let guideEnterFadeDuration = 0.2
        static let guideExitFadeDuration = 0.2
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}
