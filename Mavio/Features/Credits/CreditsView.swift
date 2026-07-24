import SwiftUI

struct CreditsView: View {
    struct FontSpec: Equatable {
        enum Role: Equatable {
            case interRegular
            case interMedium
            case interSemibold
            case sansationBold
        }

        let role: Role
        let size: CGFloat

        var font: Font {
            switch role {
            case .interRegular:
                MavioUI.Typography.inter(size)
            case .interMedium:
                MavioUI.Typography.inter(size, weight: .medium)
            case .interSemibold:
                MavioUI.Typography.inter(size, weight: .semibold)
            case .sansationBold:
                MavioUI.Typography.sansation(size, weight: .bold)
            }
        }
    }

    struct RGBA: Equatable {
        let red: Double
        let green: Double
        let blue: Double
        let opacity: Double

        var color: Color {
            Color(
                red: red,
                green: green,
                blue: blue,
                opacity: opacity
            )
        }
    }

    enum Metrics {
        static let navigationHeight: CGFloat = 54
        static let navigationDividerHeight: CGFloat = 1
        static let navigationColor = RGBA(
            red: 18.0 / 255.0,
            green: 18.0 / 255.0,
            blue: 24.0 / 255.0,
            opacity: 0.90
        )
        static let dividerColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0.05
        )
        static let navigationFont = FontSpec(
            role: .interRegular,
            size: 20
        )
        static let backHitSize: CGFloat = 44
        static let backIconSize: CGFloat = 20
        static let backVisualLeading: CGFloat = 24
        static let horizontalInset: CGFloat = 24
        static let letterSpacing: CGFloat = 0

        static let summaryTop: CGFloat = 16
        static let summaryTitleHeight: CGFloat = 17
        static let summaryFont = FontSpec(role: .interMedium, size: 14)
        static let balanceTop: CGFloat = 12
        static let balanceRowHeight: CGFloat = 40
        static let balanceIconSize: CGFloat = 16
        static let balanceSpacing: CGFloat = 6
        static let balanceFont = FontSpec(role: .sansationBold, size: 36)
        static let descriptionTop: CGFloat = 12
        static let descriptionLineHeight: CGFloat = 17
        static let descriptionFont = FontSpec(
            role: .interRegular,
            size: 13
        )

        static let cardTop: CGFloat = 16
        static let cardHeight: CGFloat = 208
        static let cardOuterRadius: CGFloat = 12
        static let cardInnerRadius: CGFloat = 11
        static let cardBorderWidth: CGFloat = 1
        static let cardGradientStartColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0.05
        )
        static let cardGradientEndColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0
        )
        static let cardGradientStartLocation: CGFloat = 0
        static let cardGradientEndLocation: CGFloat = 1
        static let cardGradientStartX: CGFloat = 0.5
        static let cardGradientStartY: CGFloat = 0
        static let cardGradientEndX: CGFloat = 1
        static let cardGradientEndY: CGFloat = 1
        static let cardFillColor = RGBA(
            red: 0.07,
            green: 0.07,
            blue: 0.09,
            opacity: 0.90
        )
        static let cardTitleTop: CGFloat = 12
        static let cardHorizontalInset: CGFloat = 16
        static let cardTitleHeight: CGFloat = 20
        static let cardTitleFont = FontSpec(
            role: .interSemibold,
            size: 14
        )
        static let firstBenefitTop: CGFloat = 16
        static let benefitRowHeight: CGFloat = 16
        static let benefitRowSpacing: CGFloat = 16
        static let benefitIconSize: CGFloat = 16
        static let benefitIconTextSpacing: CGFloat = 8
        static let benefitFont = FontSpec(role: .interRegular, size: 13)

        static let historyTop: CGFloat = 16
        static let historyTitleHeight: CGFloat = 20
        static let historyTitleFont = FontSpec(
            role: .interSemibold,
            size: 16
        )
        static let firstDateTop: CGFloat = 16
        static let dateHeight: CGFloat = 20
        static let dateFont = FontSpec(role: .interMedium, size: 12)
        static let rowTop: CGFloat = 12
        static let rowHeight: CGFloat = 20
        static let nextDateTop: CGFloat = 24
        static let historyIconSize: CGFloat = 16
        static let historyIconTextSpacing: CGFloat = 8
        static let historyLabelFont = FontSpec(
            role: .interRegular,
            size: 14
        )
        static let historyDeltaFont = FontSpec(
            role: .sansationBold,
            size: 14
        )
    }

    enum Copy {
        static let navigationTitle = "Credits"
        static let summaryTitle = "Your Credits"
        static let descriptionLine1 =
            "Earn credits by checking in daily and inviting friends."
        static let descriptionLine2 =
            "Spend them on premium features as they roll out."
        static let cardTitle = "What credits unlock"
        static let historyTitle = "History"
    }

    enum NavigationControl: Equatable {
        case back
        case close

        var assetName: String {
            switch self {
            case .back: MavioUI.Assets.iconNavBack
            case .close: MavioUI.Assets.iconClose
            }
        }

        var accessibilityLabel: String {
            switch self {
            case .back: "Back"
            case .close: "Close"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var sessionState: AppSessionViewState
    @State private var model: CreditsFeatureModel
    private let navigationControl: NavigationControl

    @MainActor
    init() {
        self.init(sessionState: AppSessionViewState())
    }

    @MainActor
    init(
        sessionState: AppSessionViewState,
        navigationControl: NavigationControl = .back
    ) {
        let calendar = Calendar.autoupdatingCurrent
        _sessionState = ObservedObject(wrappedValue: sessionState)
        self.navigationControl = navigationControl
        _model = State(initialValue: CreditsFeatureModel(
            dataSource: MavioCreditsDataSource(),
            calendar: calendar,
            onToast: { [weak sessionState] text, style in
                sessionState?.presentToast(text: text, style: style)
            }
        ))
    }

    @MainActor
    init(model: CreditsFeatureModel) {
        self.init(sessionState: AppSessionViewState(), model: model)
    }

    @MainActor
    init(
        sessionState: AppSessionViewState,
        model: CreditsFeatureModel,
        navigationControl: NavigationControl = .back
    ) {
        _sessionState = ObservedObject(wrappedValue: sessionState)
        _model = State(initialValue: model)
        self.navigationControl = navigationControl
    }

    @MainActor
    static func reload(
        refreshProfile: @escaping @MainActor () async -> Void,
        refreshHistory: @escaping @MainActor () async -> Void
    ) async {
        async let profile: Void = refreshProfile()
        async let history: Void = refreshHistory()
        _ = await (profile, history)
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar

            PaginatedScrollView(
                canLoadMore: model.canLoadMore,
                isLoadingMore: model.isLoadingMore,
                onLoadMore: model.loadMore
            ) {
                scrollContent
            }
            .refreshable { await reload() }
        }
        .background(MavioUI.Colors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task { await reload() }
        .onDisappear { model.cancel() }
    }

    private func reload() async {
        await Self.reload(
            refreshProfile: {
                _ = await sessionState.refreshCurrentUser(feedback: .profile)
            },
            refreshHistory: {
                await model.refresh()
            }
        )
    }

    private var navigationBar: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(Copy.navigationTitle)
                    .font(Metrics.navigationFont.font)
                    .foregroundStyle(.white)
                    .tracking(Metrics.letterSpacing)

                HStack(spacing: 0) {
                    Button {
                        model.cancel()
                        dismiss()
                    } label: {
                        Image(navigationControl.assetName)
                            .resizable()
                            .renderingMode(.original)
                            .scaledToFit()
                            .frame(
                                width: Metrics.backIconSize,
                                height: Metrics.backIconSize
                            )
                            .frame(
                                width: Metrics.backHitSize,
                                height: Metrics.backHitSize
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(navigationControl.accessibilityLabel)
                    .padding(
                        .leading,
                        Metrics.backVisualLeading
                            - (Metrics.backHitSize - Metrics.backIconSize) / 2
                    )

                    Spacer(minLength: 0)
                }
            }
            .frame(height: Metrics.navigationHeight)
            .background(
                Metrics.navigationColor.color
                    .ignoresSafeArea(edges: .top)
            )

            Rectangle()
                .fill(Metrics.dividerColor.color)
                .frame(height: Metrics.navigationDividerHeight)
        }
    }

    private var scrollContent: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            summaryTitle
            balanceRow
            description
            benefitCard
            history
        }
    }
}

private extension CreditsView {
    var summaryTitle: some View {
        Text(Copy.summaryTitle)
            .font(Metrics.summaryFont.font)
            .foregroundStyle(MavioUI.Colors.textSecondary)
            .tracking(Metrics.letterSpacing)
            .lineLimit(1)
            .frame(height: Metrics.summaryTitleHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.horizontalInset)
            .padding(.top, Metrics.summaryTop)
    }

    var balanceRow: some View {
        HStack(spacing: Metrics.balanceSpacing) {
            Image(MavioUI.Assets.creditBalanceSparkles)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: Metrics.balanceIconSize,
                    height: Metrics.balanceIconSize
                )

            Text(String(sessionState.currentUser.creditBalance))
                .font(Metrics.balanceFont.font)
                .foregroundStyle(MavioUI.Colors.primary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.balanceRowHeight)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: Metrics.balanceRowHeight,
            maxHeight: Metrics.balanceRowHeight,
            alignment: .leading
        )
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.balanceTop)
    }

    var description: some View {
        VStack(alignment: .leading, spacing: 0) {
            descriptionLine(Copy.descriptionLine1)
            descriptionLine(Copy.descriptionLine2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.descriptionTop)
    }

    func descriptionLine(_ copy: String) -> some View {
        Text(copy)
            .font(Metrics.descriptionFont.font)
            .foregroundStyle(MavioUI.Colors.textSecondary)
            .tracking(Metrics.letterSpacing)
            .lineLimit(1)
            .frame(height: Metrics.descriptionLineHeight)
    }

    var benefitCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Metrics.cardOuterRadius)
                .fill(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(
                                color: Metrics.cardGradientStartColor.color,
                                location: Metrics.cardGradientStartLocation
                            ),
                            .init(
                                color: Metrics.cardGradientEndColor.color,
                                location: Metrics.cardGradientEndLocation
                            )
                        ]),
                        startPoint: UnitPoint(
                            x: Metrics.cardGradientStartX,
                            y: Metrics.cardGradientStartY
                        ),
                        endPoint: UnitPoint(
                            x: Metrics.cardGradientEndX,
                            y: Metrics.cardGradientEndY
                        )
                    )
                )

            RoundedRectangle(cornerRadius: Metrics.cardInnerRadius)
                .fill(Metrics.cardFillColor.color)
                .padding(Metrics.cardBorderWidth)

            VStack(alignment: .leading, spacing: 0) {
                Text(Copy.cardTitle)
                    .font(Metrics.cardTitleFont.font)
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                    .tracking(Metrics.letterSpacing)
                    .lineLimit(1)
                    .frame(height: Metrics.cardTitleHeight)

                VStack(alignment: .leading, spacing: Metrics.benefitRowSpacing) {
                    ForEach(model.benefits) { benefit in
                        benefitRow(benefit)
                    }
                }
                .padding(.top, Metrics.firstBenefitTop)
            }
            .padding(.top, Metrics.cardTitleTop)
            .padding(.horizontal, Metrics.cardHorizontalInset)
        }
        .frame(height: Metrics.cardHeight)
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.cardTop)
    }

    func benefitRow(_ benefit: CreditsBenefit) -> some View {
        HStack(spacing: Metrics.benefitIconTextSpacing) {
            Image(benefitAssetName(for: benefit.kind))
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: Metrics.benefitIconSize,
                    height: Metrics.benefitIconSize
                )

            Text(benefit.title)
                .font(Metrics.benefitFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
        }
        .frame(height: Metrics.benefitRowHeight)
    }

    func benefitAssetName(for kind: CreditsBenefitKind) -> String {
        switch kind {
        case .aiCoach:
            MavioUI.Assets.iconCreditUnlockAICoach
        case .highlightReels:
            MavioUI.Assets.iconCreditUnlockHighlightReels
        case .cloudStorage:
            MavioUI.Assets.iconCreditUnlockCloudStorage
        case .swag:
            MavioUI.Assets.iconCreditUnlockSwagBox
        case .ballMachine:
            MavioUI.Assets.iconCreditUnlockVolosMachine
        }
    }
}

private extension CreditsView {
    var history: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Copy.historyTitle)
                .font(Metrics.historyTitleFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.historyTitleHeight)
                .padding(.horizontal, Metrics.horizontalInset)

            ForEach(Array(model.sections.enumerated()), id: \.element.id) {
                index, section in
                historySection(section)
                    .padding(
                        .top,
                        index == 0
                            ? Metrics.firstDateTop
                            : Metrics.nextDateTop
                    )
            }
        }
        .padding(.top, Metrics.historyTop)
    }

    func historySection(_ section: CreditsHistorySection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(section.title)
                .font(Metrics.dateFont.font)
                .foregroundStyle(MavioUI.Colors.textSecondary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.dateHeight)
                .padding(.horizontal, Metrics.horizontalInset)

            ForEach(section.records) { record in
                historyRow(record)
                    .padding(.top, Metrics.rowTop)
            }
        }
    }

    func historyRow(_ record: CreditsHistoryRecord) -> some View {
        HStack(spacing: 0) {
            historyIcon(record)
                .frame(
                    width: Metrics.historyIconSize,
                    height: Metrics.historyIconSize
                )

            Text(record.description)
                .font(Metrics.historyLabelFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .padding(.leading, Metrics.historyIconTextSpacing)

            Spacer(minLength: 0)

            Text(record.deltaText)
                .font(Metrics.historyDeltaFont.font)
                .foregroundStyle(MavioUI.Colors.primary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
        }
        .frame(height: Metrics.rowHeight)
        .padding(.horizontal, Metrics.horizontalInset)
    }

    @ViewBuilder
    func historyIcon(_ record: CreditsHistoryRecord) -> some View {
        switch record.kind {
        case .some(.dailyCheckIn):
            Image(MavioUI.Assets.iconCreditHistoryCheckIn)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
        case .some(.friendJoined):
            Image(MavioUI.Assets.creditHistoryFriendJoined)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
        case .none:
            Color.clear
        }
    }
}
