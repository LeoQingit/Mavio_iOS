import SwiftUI

enum ClipsTaskFeedbackLayout {
    static let horizontalInset: CGFloat = 16
    static let screenBottomInset: CGFloat = 32
    static let cardHeight: CGFloat = 78
    static let cornerRadius: CGFloat = 12
    static let thumbnailSize = CGSize(width: 62, height: 46)
    static let thumbnailLeading: CGFloat = 16
    static let thumbnailTop: CGFloat = 16
    static let contentLeading: CGFloat = 94
    static let contentTop: CGFloat = 16
    static let metadataTop: CGFloat = 36
    static let progressTop: CGFloat = 58
    static let progressHeight: CGFloat = 4
    static let trailingInset: CGFloat = 16
    static let closeHitSize: CGFloat = 18
    static let retryHitSize: CGFloat = 22
    static let actionVisualSize: CGFloat = 16
    static let closeAssetName = MavioUI.Assets.iconClipCancel
    static let retryAssetName = MavioUI.Assets.iconRetry

    static let cardBackground = Color(red: 32 / 255, green: 32 / 255, blue: 38 / 255)
    static let metadataColor = Color(red: 114 / 255, green: 114 / 255, blue: 133 / 255)
    static let progressTrack = Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)
    static let progressFill = Color(red: 203 / 255, green: 255 / 255, blue: 61 / 255)

    static func cardFrame(in size: CGSize) -> CGRect {
        CGRect(
            x: horizontalInset,
            y: size.height - screenBottomInset - cardHeight,
            width: max(0, size.width - horizontalInset * 2),
            height: cardHeight
        )
    }

    static func opacity(for visibility: ClipsTaskFeedbackVisibility) -> Double {
        switch visibility {
        case .appearing, .visible:
            1
        case .disappearing, .hidden:
            0
        }
    }
}

struct ClipsTaskCardView<Thumbnail: View>: View {
    let card: ClipsTaskCardState
    let visibility: ClipsTaskFeedbackVisibility
    let contentTransition: ClipsTaskCardContentTransition
    let thumbnail: (ClipTaskItem) -> Thumbnail
    let onCloseActive: () -> Void
    let onRetryFailed: () -> Void
    let onCloseFailed: () -> Void
    @State private var renderedCard: ClipsTaskCardState
    @State private var previousCard: ClipsTaskCardState?

    init(
        card: ClipsTaskCardState,
        visibility: ClipsTaskFeedbackVisibility,
        contentTransition: ClipsTaskCardContentTransition,
        @ViewBuilder thumbnail: @escaping (ClipTaskItem) -> Thumbnail,
        onCloseActive: @escaping () -> Void,
        onRetryFailed: @escaping () -> Void,
        onCloseFailed: @escaping () -> Void
    ) {
        self.card = card
        self.visibility = visibility
        self.contentTransition = contentTransition
        self.thumbnail = thumbnail
        self.onCloseActive = onCloseActive
        self.onRetryFailed = onRetryFailed
        self.onCloseFailed = onCloseFailed
        _renderedCard = State(initialValue: card)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let previousCard {
                content(for: previousCard)
                    .opacity(contentTransition == .crossfading ? 1 : 0)
            }

            content(for: renderedCard)
                .opacity(contentTransition == .crossfading && previousCard != nil ? 0 : 1)

            actions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ClipsTaskFeedbackLayout.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: ClipsTaskFeedbackLayout.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: ClipsTaskFeedbackLayout.cornerRadius)
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
        }
        .opacity(ClipsTaskFeedbackLayout.opacity(for: visibility))
        .animation(.easeInOut(duration: 0.2), value: visibility)
        .animation(.easeInOut(duration: 0.1), value: contentTransition)
        .onChange(of: card) { _, nextCard in
            previousCard = renderedCard
            renderedCard = nextCard
        }
    }

    private func content(for card: ClipsTaskCardState) -> some View {
        GeometryReader { geometry in
            let actionWidth = card.phase == .failed
                ? ClipsTaskFeedbackLayout.retryHitSize
                    + 8
                    + ClipsTaskFeedbackLayout.closeHitSize
                    + ClipsTaskFeedbackLayout.trailingInset
                : ClipsTaskFeedbackLayout.closeHitSize + ClipsTaskFeedbackLayout.trailingInset
            let textWidth = max(
                0,
                geometry.size.width - ClipsTaskFeedbackLayout.contentLeading - actionWidth
            )
            let trackWidth = max(
                0,
                geometry.size.width
                    - ClipsTaskFeedbackLayout.contentLeading
                    - ClipsTaskFeedbackLayout.trailingInset
            )

            ZStack(alignment: .topLeading) {
                thumbnail(card.item)
                    .frame(
                        width: ClipsTaskFeedbackLayout.thumbnailSize.width,
                        height: ClipsTaskFeedbackLayout.thumbnailSize.height
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .offset(
                        x: ClipsTaskFeedbackLayout.thumbnailLeading,
                        y: ClipsTaskFeedbackLayout.thumbnailTop
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(card.title)
                        .font(MavioUI.Typography.inter(13, weight: .medium))
                        .foregroundStyle(Color.white)
                        .frame(height: 16)

                    Text(card.metadata)
                        .font(MavioUI.Typography.inter(11))
                        .foregroundStyle(ClipsTaskFeedbackLayout.metadataColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(height: 14)
                }
                .frame(width: textWidth, alignment: .leading)
                .offset(
                    x: ClipsTaskFeedbackLayout.contentLeading,
                    y: ClipsTaskFeedbackLayout.contentTop
                )

                if card.phase == .active {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(ClipsTaskFeedbackLayout.progressTrack)

                        Capsule()
                            .fill(ClipsTaskFeedbackLayout.progressFill)
                            .frame(width: trackWidth * min(max(card.progress, 0), 1))
                    }
                    .frame(width: trackWidth, height: ClipsTaskFeedbackLayout.progressHeight)
                    .offset(
                        x: ClipsTaskFeedbackLayout.contentLeading,
                        y: ClipsTaskFeedbackLayout.progressTop
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: card.phase == .active ? onCloseActive : onCloseFailed) {
                taskActionImage(named: ClipsTaskFeedbackLayout.closeAssetName)
                    .frame(
                        width: ClipsTaskFeedbackLayout.closeHitSize,
                        height: ClipsTaskFeedbackLayout.closeHitSize
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mavio.clips.task-card.close")
            .padding(.top, ClipsTaskFeedbackLayout.contentTop)
            .padding(.trailing, ClipsTaskFeedbackLayout.trailingInset)

            if card.phase == .failed {
                Button(action: onRetryFailed) {
                    taskActionImage(named: ClipsTaskFeedbackLayout.retryAssetName)
                        .frame(
                            width: ClipsTaskFeedbackLayout.retryHitSize,
                            height: ClipsTaskFeedbackLayout.retryHitSize
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mavio.clips.task-card.retry")
                .padding(.top, 14)
                .padding(
                    .trailing,
                    ClipsTaskFeedbackLayout.trailingInset
                        + ClipsTaskFeedbackLayout.closeHitSize
                        + 8
                )
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topTrailing
        )
    }

    private func taskActionImage(named assetName: String) -> some View {
        Image(assetName)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(
                width: ClipsTaskFeedbackLayout.actionVisualSize,
                height: ClipsTaskFeedbackLayout.actionVisualSize
            )
    }
}

struct ClipsTaskFeedbackOverlay<Thumbnail: View>: View {
    let presenter: ClipsTaskFeedbackPresenter
    let thumbnail: (ClipTaskItem) -> Thumbnail
    let onCloseActive: () -> Void
    let onRetryFailed: () -> Void
    let onCloseFailed: () -> Void

    init(
        presenter: ClipsTaskFeedbackPresenter,
        @ViewBuilder thumbnail: @escaping (ClipTaskItem) -> Thumbnail,
        onCloseActive: @escaping () -> Void,
        onRetryFailed: @escaping () -> Void,
        onCloseFailed: @escaping () -> Void
    ) {
        self.presenter = presenter
        self.thumbnail = thumbnail
        self.onCloseActive = onCloseActive
        self.onRetryFailed = onRetryFailed
        self.onCloseFailed = onCloseFailed
    }

    var body: some View {
        GeometryReader { geometry in
            let taskCardFrame = ClipsTaskFeedbackLayout.cardFrame(in: geometry.size)
            let isCardVisible = presenter.card != nil && presenter.cardVisibility != .hidden
            let toastAnchor: MavioToastAnchor = isCardVisible
                ? .aboveTaskCard(taskCardFrame)
                : .screenBottom

            ZStack(alignment: .topLeading) {
                if let card = presenter.card {
                    ClipsTaskCardView(
                        card: card,
                        visibility: presenter.cardVisibility,
                        contentTransition: presenter.cardContentTransition,
                        thumbnail: thumbnail,
                        onCloseActive: onCloseActive,
                        onRetryFailed: onRetryFailed,
                        onCloseFailed: onCloseFailed
                    )
                    .frame(width: taskCardFrame.width, height: taskCardFrame.height)
                    .position(x: taskCardFrame.midX, y: taskCardFrame.midY)
                    .transition(.opacity)
                }

                if let toast = presenter.toast {
                    MavioToastOverlay(text: toast.copy, style: toast.style, anchor: toastAnchor)
                        .opacity(
                            ClipsTaskFeedbackLayout.opacity(
                                for: presenter.toastVisibility
                            )
                        )
                        .animation(
                            .easeInOut(duration: MavioToastMotion.fadeDuration),
                            value: presenter.toastVisibility
                        )
                        .transition(.opacity)
                }
            }
            .animation(
                .easeInOut(duration: MavioToastMotion.fadeDuration),
                value: presenter.card?.id
            )
            .animation(
                .easeInOut(duration: MavioToastMotion.fadeDuration),
                value: presenter.toast?.id
            )
        }
        .ignoresSafeArea()
    }
}
