import SwiftUI

struct HomeSessionSwipePolicy {
    let edge: HorizontalEdge
    let allowsFullSwipe: Bool
    let actionTitle: String
    let systemImage: String
    let tint: Color

    static let approved = HomeSessionSwipePolicy(
        edge: .trailing,
        allowsFullSwipe: true,
        actionTitle: "Delete",
        systemImage: "trash",
        tint: MavioUI.Colors.primary
    )
}

enum HomeSessionStatus {
    static func copy(
        state: AnalysisSessionState,
        phase: AnalysisPhase,
        failure: AnalysisFailureKind?
    ) -> String? {
        switch state {
        case .paused:
            return phase == .downloadingSource ? "download paused" : "analysis paused"
        case .completed:
            return nil
        case .active, .failed:
            return AnalysisProgressPresentation.status(
                state: state,
                phase: phase,
                failure: failure
            )
        }
    }
}

struct HomeView: View {
    struct HeaderLayout: Equatable {
        let showsHero: Bool
        let showsTagline: Bool
        let titleTopPadding: CGFloat
        let titleHorizontalPadding: CGFloat
        let titleLineSpacing: CGFloat
        let subtitleTopPadding: CGFloat
        let subtitleLineSpacing: CGFloat
        let buttonTopPadding: CGFloat
        let textAlignment: TextAlignment
        let frameAlignment: Alignment
    }

    enum Metrics {
        static let navBarHeight: CGFloat = 50
        static let navHorizontalPadding: CGFloat = 24
        static let logoWidth: CGFloat = 118
        static let logoHeight: CGFloat = 18
        static let betaBadgeWidth: CGFloat = 58
        static let betaBadgeHeight: CGFloat = 16
        static let betaBadgeCornerRadius: CGFloat = 9
        static let betaBadgeLeadingPadding: CGFloat = 6
        static let creditIconSize: CGFloat = 14
        static let creditIconTextSpacing: CGFloat = 4
        static let creditHitHeight: CGFloat = 22
        static let creditHitHorizontalExpansion: CGFloat = 10
        static let creditFontSize: CGFloat = 14
        static let heroAspectRatio: CGFloat = 168.0 / 375.0
        static let heroTitleTopPadding: CGFloat = 10
        static let contentTitleTopPadding: CGFloat = 32
        static let titleFontSize: CGFloat = 26
        static let titleLineSpacing: CGFloat = 6
        static let taglineTopPadding: CGFloat = 14
        static let subtitleTopPadding: CGFloat = 14
        static let subtitleLineSpacing: CGFloat = 4
        static let buttonTopPadding: CGFloat = 44
        static let contentButtonTopPadding: CGFloat = 30
        static let buttonSpacing: CGFloat = 16
        static let horizontalPadding: CGFloat = 24
        static let buttonHeight: CGFloat = 56
        static let primaryButtonCornerRadius: CGFloat = 30
        static let secondaryButtonCornerRadius: CGFloat = 32
        static let buttonIconSize: CGFloat = 18
        static let buttonIconTextSpacing: CGFloat = 12
        static let sessionsTopPadding: CGFloat = 24
        static let sessionsTitleBottomPadding: CGFloat = 16
        static let sessionsListCornerRadius: CGFloat = 12
        static let sessionRowHeight: CGFloat = 70
        static let sessionRowPadding: CGFloat = 8
        static let sessionThumbnailWidth: CGFloat = 80
        static let sessionThumbnailHeight: CGFloat = 58
        static let sessionThumbnailCornerRadius: CGFloat = 6
        static let sessionTextSpacing: CGFloat = 8
        static let sessionDisclosureInset: CGFloat = 6
        static let sessionDisclosureSize: CGFloat = 14
        static let footerTopPaddingWithSessions: CGFloat = 16
        static let footerTopPaddingWithoutSessions: CGFloat = 32
        static let footerBottomPadding: CGFloat = 24
        static let tabBarBottomPadding: CGFloat = 56

        static func footerTopPadding(hasSessions: Bool) -> CGFloat {
            hasSessions ? footerTopPaddingWithSessions : footerTopPaddingWithoutSessions
        }

        static func sessionsListHeight(sessionCount: Int) -> CGFloat {
            sessionRowHeight * CGFloat(sessionCount)
        }
    }

    enum Copy {
        static let beta = "Beta v1.0"
        static let title = "Skip the dead time\nReview every clip faster"
        static let taglinePrefix = "Volosophy Rally Clipping"
        static let taglineHighlight = "Free Forever"
        static let subtitle = "Upload a tennis video.\nWe will remove the empty space between each point."
        static let upload = "Upload a video"
        static let record = "Record now"
        static let sessionsTitle = "Your Sessions"
        static let footer = "V0.1 • Some clips may be missed or trimmed imperfectly - we are still refining our algorithms. Contact us or join our community to help shape the future of Volosophy."
        static let contactUs = "Contact us"
        static let contactURL = URL(string: "https://volosophy.ai/contact")!
        static let joinCommunity = "join our community"
        static let joinCommunityURL = contactURL
    }

    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow
    @ObservedObject private var sessionState: AppSessionViewState
    let onUpload: () -> Void
    let onRecord: () -> Void
    let onCredits: () -> Void
    let onOpenSession: (AnalysisSession) -> Void
    let onRequestDeleteSession: (AnalysisSession) -> Void

    @MainActor
    init(
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        onUpload: @escaping () -> Void = {},
        onRecord: @escaping () -> Void = {},
        onCredits: @escaping () -> Void = {},
        onOpenSession: @escaping (AnalysisSession) -> Void = { _ in },
        onRequestDeleteSession: @escaping (AnalysisSession) -> Void = { _ in }
    ) {
        self.init(
            sessionState: AppSessionViewState(),
            coordinator: coordinator,
            flow: flow,
            onUpload: onUpload,
            onRecord: onRecord,
            onCredits: onCredits,
            onOpenSession: onOpenSession,
            onRequestDeleteSession: onRequestDeleteSession
        )
    }

    @MainActor
    init(
        sessionState: AppSessionViewState,
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        onUpload: @escaping () -> Void = {},
        onRecord: @escaping () -> Void = {},
        onCredits: @escaping () -> Void = {},
        onOpenSession: @escaping (AnalysisSession) -> Void = { _ in },
        onRequestDeleteSession: @escaping (AnalysisSession) -> Void = { _ in }
    ) {
        _sessionState = ObservedObject(wrappedValue: sessionState)
        self.coordinator = coordinator
        self.flow = flow
        self.onUpload = onUpload
        self.onRecord = onRecord
        self.onCredits = onCredits
        self.onOpenSession = onOpenSession
        self.onRequestDeleteSession = onRequestDeleteSession
    }

    private var sessions: [AnalysisSession] {
        coordinator.sessions
    }

    private var account: CurrentUserPresentation {
        sessionState.accountPresentation(sessions: sessions)
    }

    static func shouldShowSessions(sessionCount: Int) -> Bool {
        sessionCount > 0
    }

    static func headerLayout(sessionCount: Int) -> HeaderLayout {
        if shouldShowSessions(sessionCount: sessionCount) {
            return HeaderLayout(
                showsHero: false,
                showsTagline: false,
                titleTopPadding: Metrics.contentTitleTopPadding,
                titleHorizontalPadding: Metrics.horizontalPadding,
                titleLineSpacing: 0,
                subtitleTopPadding: Metrics.subtitleTopPadding,
                subtitleLineSpacing: 0,
                buttonTopPadding: Metrics.contentButtonTopPadding,
                textAlignment: .leading,
                frameAlignment: .leading
            )
        }

        return HeaderLayout(
            showsHero: true,
            showsTagline: true,
            titleTopPadding: Metrics.heroTitleTopPadding,
            titleHorizontalPadding: 0,
            titleLineSpacing: Metrics.titleLineSpacing,
            subtitleTopPadding: Metrics.subtitleTopPadding,
            subtitleLineSpacing: Metrics.subtitleLineSpacing,
            buttonTopPadding: Metrics.buttonTopPadding,
            textAlignment: .center,
            frameAlignment: .center
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let headerLayout = Self.headerLayout(sessionCount: sessions.count)

            VStack(spacing: 0) {
                navigationHeader()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        if headerLayout.showsHero {
                            Image(MavioUI.Assets.homeDefaultHeroPreview)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geometry.size.width)
                                .frame(height: geometry.size.width * Metrics.heroAspectRatio)
                        }

                        title(layout: headerLayout)
                            .padding(.top, headerLayout.titleTopPadding)
                            .padding(.horizontal, headerLayout.titleHorizontalPadding)

                        if headerLayout.showsTagline {
                            tagline
                                .padding(.top, Metrics.taglineTopPadding)
                        }

                        Text(Copy.subtitle)
                            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                            .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                            .lineSpacing(headerLayout.subtitleLineSpacing)
                            .multilineTextAlignment(headerLayout.textAlignment)
                            .frame(
                                maxWidth: .infinity,
                                alignment: headerLayout.frameAlignment
                            )
                            .padding(.horizontal, Metrics.horizontalPadding)
                            .padding(.top, headerLayout.subtitleTopPadding)

                        PrimaryIconButton(
                            title: Copy.upload,
                            iconName: MavioUI.Assets.iconUploadMuted,
                            action: onUpload
                        )
                            .frame(height: Metrics.buttonHeight)
                            .padding(.horizontal, Metrics.horizontalPadding)
                            .padding(.top, headerLayout.buttonTopPadding)

                        MavioSecondaryIconButton(
                            title: Copy.record,
                            iconName: MavioUI.Assets.iconCamera,
                            iconSize: Metrics.buttonIconSize,
                            iconTextSpacing: Metrics.buttonIconTextSpacing,
                            height: Metrics.buttonHeight,
                            cornerRadius: Metrics.secondaryButtonCornerRadius,
                            action: onRecord
                        )
                        .padding(.horizontal, Metrics.horizontalPadding)
                        .padding(.top, Metrics.buttonSpacing)

                        if Self.shouldShowSessions(sessionCount: sessions.count) {
                            sessionsSection
                                .padding(.top, Metrics.sessionsTopPadding)
                        }

                        footer
                            .padding(.horizontal, Metrics.horizontalPadding)
                            .padding(.top, Metrics.footerTopPadding(hasSessions: !sessions.isEmpty))
                            .padding(.bottom, Metrics.footerBottomPadding + Metrics.tabBarBottomPadding)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .background(MavioUI.Colors.background.ignoresSafeArea())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mavio.home.main.screen")
        }
        .navigationBarHidden(true)
    }

    private func navigationHeader() -> some View {
        HStack(spacing: 0) {
            Image(MavioUI.Assets.logoVolosophyWordmark)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.logoWidth, height: Metrics.logoHeight)

            Text(Copy.beta)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.nano))
                .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                .frame(width: Metrics.betaBadgeWidth, height: Metrics.betaBadgeHeight)
                .overlay {
                    RoundedRectangle(cornerRadius: Metrics.betaBadgeCornerRadius)
                        .stroke(MavioUI.Colors.textPrimary.opacity(0.14), lineWidth: 1)
                }
                .padding(.leading, Metrics.betaBadgeLeadingPadding)

            Spacer()

            Button(action: onCredits) {
                HStack(spacing: Metrics.creditIconTextSpacing) {
                    Image(MavioUI.Assets.iconSparkles)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.creditIconSize,
                            height: Metrics.creditIconSize
                        )

                    Text(account.balanceText)
                        .font(MavioUI.Typography.sansation(
                            Metrics.creditFontSize
                        ))
                        .foregroundStyle(MavioUI.Colors.primary)
                }
                .frame(height: Metrics.creditHitHeight)
                .padding(
                    .horizontal,
                    Metrics.creditHitHorizontalExpansion
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .horizontal,
                -Metrics.creditHitHorizontalExpansion
            )
        }
        .padding(.horizontal, Metrics.navHorizontalPadding)
        .frame(height: Metrics.navBarHeight)
        .background(MavioUI.Colors.background.ignoresSafeArea(edges: .top))
    }

    private func title(layout: HeaderLayout) -> some View {
        Text(Copy.title)
            .font(MavioUI.Typography.sansation(Metrics.titleFontSize, weight: .bold))
            .lineSpacing(layout.titleLineSpacing)
            .multilineTextAlignment(layout.textAlignment)
            .foregroundStyle(.clear)
            .overlay {
                LinearGradient(
                    colors: [
                        MavioUI.Colors.textPrimary,
                        MavioUI.Colors.textPrimary.opacity(0.5)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .mask {
                    Text(Copy.title)
                        .font(MavioUI.Typography.sansation(Metrics.titleFontSize, weight: .bold))
                        .lineSpacing(layout.titleLineSpacing)
                        .multilineTextAlignment(layout.textAlignment)
                }
            }
            .frame(maxWidth: .infinity, alignment: layout.frameAlignment)
    }

    private var tagline: some View {
        Text(taglineText)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }

    private var taglineText: AttributedString {
        var text = AttributedString("\(Copy.taglinePrefix)  \(Copy.taglineHighlight)")
        text.font = MavioUI.Typography.inter(MavioUI.Typography.Size.caption)
        text.foregroundColor = MavioUI.Colors.textSecondary

        if let range = text.range(of: Copy.taglineHighlight) {
            text[range].font = MavioUI.Typography.inter(MavioUI.Typography.Size.caption, weight: .semibold)
            text[range].foregroundColor = MavioUI.Colors.primary
        }

        return text
    }

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Copy.sessionsTitle)
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption, weight: .medium))
                .foregroundStyle(MavioUI.Colors.textPrimary)
                .padding(.bottom, Metrics.sessionsTitleBottomPadding)

            HomeSessionsList(
                sessions: sessions,
                thumbnailURL: thumbnailURL,
                thumbnailRevision: coordinator.thumbnailRevision,
                onOpenSession: onOpenSession,
                onRequestDeleteSession: onRequestDeleteSession
            )
            .background(Color(red: 0.07, green: 0.07, blue: 0.09))
            .clipShape(RoundedRectangle(cornerRadius: Metrics.sessionsListCornerRadius))
        }
        .padding(.horizontal, Metrics.horizontalPadding)
    }

    private var footer: some View {
        Text(footerText)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footerText: AttributedString {
        var text = AttributedString(Copy.footer)
        text.font = MavioUI.Typography.inter(MavioUI.Typography.Size.caption)
        text.foregroundColor = MavioUI.Colors.textPrimary.opacity(0.5)

        for link in [Copy.contactUs, Copy.joinCommunity] {
            if let range = text.range(of: link) {
                text[range].foregroundColor = MavioUI.Colors.primary
                text[range].underlineStyle = Text.LineStyle(pattern: .solid, color: MavioUI.Colors.primary)
            }
        }

        if let range = text.range(of: Copy.contactUs) {
            text[range].link = Copy.contactURL
        }
        if let range = text.range(of: Copy.joinCommunity) {
            text[range].link = Copy.joinCommunityURL
        }

        return text
    }

    private func thumbnailURL(for session: AnalysisSession) -> URL? {
        guard let fileName = session.cardThumbnailFileName,
              let paths = coordinator.pathsBySessionID[session.id] else {
            return nil
        }
        return paths.thumbnails.appendingPathComponent(fileName)
    }

}

struct HomeSessionsList: View {
    let sessions: [AnalysisSession]
    let thumbnailURL: (AnalysisSession) -> URL?
    let thumbnailRevision: (UUID) -> UInt64
    let onOpenSession: (AnalysisSession) -> Void
    let onRequestDeleteSession: (AnalysisSession) -> Void
    let swipePolicy: HomeSessionSwipePolicy

    init(
        sessions: [AnalysisSession],
        thumbnailURL: @escaping (AnalysisSession) -> URL?,
        thumbnailRevision: @escaping (UUID) -> UInt64,
        onOpenSession: @escaping (AnalysisSession) -> Void,
        onRequestDeleteSession: @escaping (AnalysisSession) -> Void,
        swipePolicy: HomeSessionSwipePolicy = .approved
    ) {
        self.sessions = sessions
        self.thumbnailURL = thumbnailURL
        self.thumbnailRevision = thumbnailRevision
        self.onOpenSession = onOpenSession
        self.onRequestDeleteSession = onRequestDeleteSession
        self.swipePolicy = swipePolicy
    }

    var body: some View {
        List {
            ForEach(sessions) { session in
                SessionRow(
                    session: session,
                    thumbnailURL: thumbnailURL(session),
                    thumbnailRevision: thumbnailRevision(session.id),
                    swipePolicy: swipePolicy,
                    action: { onOpenSession(session) },
                    onRequestDelete: { onRequestDeleteSession(session) }
                )
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollDisabled(true)
        .scrollIndicators(.hidden)
        .scrollContentBackground(.hidden)
        .contentMargins(.all, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        .frame(height: HomeView.Metrics.sessionsListHeight(sessionCount: sessions.count))
    }
}

struct SessionRow: View {
    let session: AnalysisSession
    let thumbnailURL: URL?
    let thumbnailRevision: UInt64
    let swipePolicy: HomeSessionSwipePolicy
    let action: () -> Void
    let onRequestDelete: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HomeView.Metrics.sessionRowPadding) {
                thumbnail
                    .frame(
                        width: HomeView.Metrics.sessionThumbnailWidth,
                        height: HomeView.Metrics.sessionThumbnailHeight
                    )
                    .clipShape(RoundedRectangle(cornerRadius: HomeView.Metrics.sessionThumbnailCornerRadius))
                    // Clip the cover's hit area to its frame; scaledToFill overflow must not receive taps.
                    .contentShape(Rectangle())

                VStack(alignment: .leading, spacing: HomeView.Metrics.sessionTextSpacing) {
                    Text(session.title)
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline, weight: .medium))
                        .foregroundStyle(MavioUI.Colors.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(durationCopy)
                        divider
                        if let statusCopy = HomeSessionStatus.copy(
                            state: session.state,
                            phase: session.resolvedPhase,
                            failure: session.failureKind
                        ) {
                            Text(statusCopy)
                        } else {
                            Text("\(session.ballHitCount) shots")
                            divider
                            Text("\(session.clipCount) clips")
                        }
                    }
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.overline))
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(MavioUI.Assets.iconRowDisclosure)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: HomeView.Metrics.sessionDisclosureSize,
                        height: HomeView.Metrics.sessionDisclosureSize
                    )
                    .padding(.trailing, HomeView.Metrics.sessionDisclosureInset)
            }
            .padding(HomeView.Metrics.sessionRowPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: HomeView.Metrics.sessionRowHeight)
            // The whole row is the single tap target for this session.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mavio.home.session-row.\(session.id.uuidString)")
        .swipeActions(
            edge: swipePolicy.edge,
            allowsFullSwipe: swipePolicy.allowsFullSwipe
        ) {
            Button(action: onRequestDelete) {
                Label(
                    swipePolicy.actionTitle,
                    systemImage: swipePolicy.systemImage
                )
            }
            .tint(swipePolicy.tint)
            .accessibilityIdentifier("mavio.home.session-delete.\(session.id.uuidString)")
        }
        .accessibilityAction(
            named: Text(swipePolicy.actionTitle),
            onRequestDelete
        )
    }

    @ViewBuilder
    private var thumbnail: some View {
        AnalysisSessionThumbnailImage(
            thumbnailURL: thumbnailURL,
            thumbnailRevision: thumbnailRevision
        )
    }

    private var durationCopy: String {
        let seconds = max(Int(session.originalDuration.cmTime.seconds.rounded(.down)), 0)
        if seconds >= 3_600 {
            return String(format: "%dh %02dm", seconds / 3_600, (seconds % 3_600) / 60)
        }
        return "\(seconds / 60) min"
    }

    private var divider: some View {
        Rectangle()
            .fill(MavioUI.Colors.textSecondary)
            .frame(width: 1, height: 8)
    }
}

private struct PrimaryIconButton: View {
    let title: String
    let iconName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HomeView.Metrics.buttonIconTextSpacing) {
                Image(iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: HomeView.Metrics.buttonIconSize,
                        height: HomeView.Metrics.buttonIconSize
                    )

                Text(title)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout, weight: .semibold))
                    .foregroundStyle(MavioUI.Colors.buttonText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: HomeView.Metrics.buttonHeight)
            .background {
                RoundedRectangle(cornerRadius: HomeView.Metrics.primaryButtonCornerRadius)
                    .fill(MavioUI.Colors.primary)
            }
            .contentShape(RoundedRectangle(cornerRadius: HomeView.Metrics.primaryButtonCornerRadius))
            .shadow(color: MavioUI.Colors.primary.opacity(0.14), radius: 32, x: 0, y: 10)
        }
        .buttonStyle(.plain)
    }
}
