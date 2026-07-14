import SwiftUI

enum MavioUI {
    enum Assets {
        static let loginRegistrationBackground = "login_registration_background"
        static let logo = "mavio_logo"
        static let iconNavBack = "icon_nav_back"
        static let iconInputUser = "icon_input_user"
        static let iconInputEmail = "icon_input_email"
        static let iconInputPassword = "icon_input_password"
        static let iconPasswordHidden = "icon_password_hidden"
        static let iconPasswordVisible = "icon_password_visible"
        static let logoApple = "logo_apple"
        static let iconGift = "icon_gift"
        static let iconGiftMuted = "icon_gift_muted"
        static let iconClose = "icon_close"
        static let iconCheck = "icon_check"
        static let iconSuccessCheck = "icon_success_check"
        static let homeDefaultHeroPreview = "home_default_hero_preview"
        static let iconUploadMuted = "icon_upload_muted"
        static let iconCamera = "icon_camera"
        static let iconAnalysisSpinner = "icon_analysis_spinner"
        static let iconRetry = "icon_retry"
        static let iconAnalysisWarning = "icon_analysis_warning"
        static let iconAnalysisStepPreparing = "icon_analysis_step_preparing"
        static let iconAnalysisStepComplete = "icon_analysis_step_complete"
        static let iconAnalysisStepDetectingBallHits = "icon_analysis_step_detecting_ball_hits"
        static let iconAnalysisStepCreatingClips = "icon_analysis_step_creating_clips"
        static let iconAnalysisStepGeneratingSummary = "icon_analysis_step_generating_summary"
        static let iconAnalysisStepFinalizingResults = "icon_analysis_step_finalizing_results"
        static let iconSummaryReviewClips = "icon_summary_review_clips"
        static let iconSummaryPeakIntensity = "icon_summary_peak_intensity"
        static let iconTabHomeSelected = "icon_tab_home_selected"
        static let iconTabProfile = "icon_tab_profile"
        static let logoVolosophyWordmark = "logo_volosophy_wordmark"
        static let iconSparkles = "icon_sparkles"
        static let iconBetaMember = "icon_beta_member"
        static let iconInfoMuted = "icon_info_muted"
        static let iconCreditsSparkles = "icon_credits_sparkles"
        static let iconCreditUnlockAICoach = "icon_credit_unlock_ai_coach"
        static let iconCreditUnlockHighlightReels = "icon_credit_unlock_highlight_reels"
        static let iconCreditUnlockCloudStorage = "icon_credit_unlock_cloud_storage"
        static let iconCreditUnlockSwagBox = "icon_credit_unlock_swag_box"
        static let iconCreditUnlockVolosMachine = "icon_credit_unlock_volos_machine"
        static let iconCreditHistoryCheckIn = "icon_credit_history_check_in"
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
        static let iconPlaybackSpeedSelected = "icon_playback_speed_selected"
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

        static let inputStrokeOpacity = 0.05

        static let primary = Color(hex: primaryHex)
        static let background = Color(hex: backgroundHex)
        static let inputFill = Color(hex: inputFillHex)
        static let inputStroke = Color(hex: textPrimaryHex, opacity: inputStrokeOpacity)
        static let textPrimary = Color(hex: textPrimaryHex)
        static let textSecondary = Color(hex: textSecondaryHex)
        static let buttonText = Color(hex: buttonTextHex)
        static let cardBackground = Color(hex: cardBackgroundHex)
        static let data = Color(hex: dataHex)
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
            static let title: CGFloat = 24
            static let body: CGFloat = 16
            static let callout: CGFloat = 15
            static let subheadline: CGFloat = 14
            static let footnote: CGFloat = 13
            static let caption: CGFloat = 12
            static let captionSmall: CGFloat = 11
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
