import SwiftUI
import UIKit
import MavioNetwork

enum CreditsNoticeBannerLayout {
    static let horizontalInset: CGFloat = 24
    static let topSpacing: CGFloat = 8
    static let bannerHeight: CGFloat = 64
    static let cornerRadius: CGFloat = 12
    static let iconSize: CGFloat = 24
    static let iconLeadingInset: CGFloat = 16
    static let iconTextSpacing: CGFloat = 12
    static let textTrailingInset: CGFloat = 16
    static let titleDetailSpacing: CGFloat = 8
    static let titleLineHeight: CGFloat = 13
    static let maximumDetailLines = 2
    static let visibleDuration = Duration.seconds(5)
    static let upwardDismissThreshold: CGFloat = -24
    static let fillColor = Color(red: 0.08, green: 0.09, blue: 0.11)
    static let strokeGradient = LinearGradient(
        colors: [Color.white.opacity(0.05), Color.white.opacity(0)],
        startPoint: UnitPoint(x: 0.5, y: 0),
        endPoint: UnitPoint(x: 1, y: 1)
    )

    struct Frames: Equatable {
        let content: CGRect
        let banner: CGRect
    }

    static func frames(in container: CGRect, safeAreaTop: CGFloat) -> Frames {
        Frames(
            content: container,
            banner: CGRect(
                x: container.minX + horizontalInset,
                y: container.minY + safeAreaTop + topSpacing,
                width: container.width - horizontalInset * 2,
                height: bannerHeight
            )
        )
    }

    static func shouldDismiss(translation: CGSize) -> Bool {
        translation.height <= upwardDismissThreshold
            && abs(translation.height) > abs(translation.width)
    }

    static func accessibilityLabel(detail: String) -> String {
        "Credits notice, \(detail)"
    }
}

@MainActor
final class CreditsNoticeBannerLifecycle: ObservableObject {
    typealias Sleep = @Sendable (Duration) async throws -> Void

    @Published private(set) var requestsDismissal = false

    private let sleep: Sleep
    private let onFullyVisible: @MainActor () -> Void
    private let announce: @MainActor () -> Void
    private let onDismiss: @MainActor () -> Void
    private var lifetimeTask: Task<Void, Never>?
    private var entranceCompleted = false
    private var dismissalCompleted = false

    init(
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) },
        onFullyVisible: @escaping @MainActor () -> Void,
        announce: @escaping @MainActor () -> Void,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        self.sleep = sleep
        self.onFullyVisible = onFullyVisible
        self.announce = announce
        self.onDismiss = onDismiss
    }

    deinit {
        lifetimeTask?.cancel()
    }

    func entranceAnimationDidComplete() {
        guard !entranceCompleted, !requestsDismissal else { return }
        entranceCompleted = true
        onFullyVisible()
        announce()
        let sleep = self.sleep
        lifetimeTask = Task { @MainActor [weak self] in
            do {
                try await sleep(CreditsNoticeBannerLayout.visibleDuration)
                try Task.checkCancellation()
                self?.requestDismissal()
            } catch {}
        }
    }

    func tapDismiss() {
        requestDismissal()
    }

    func dragDismiss(translation: CGSize) {
        guard CreditsNoticeBannerLayout.shouldDismiss(translation: translation) else { return }
        requestDismissal()
    }

    func accessibilityDismissAction() {
        requestDismissal()
    }

    func dismissalAnimationDidComplete() {
        guard requestsDismissal, !dismissalCompleted else { return }
        dismissalCompleted = true
        onDismiss()
    }

    func cancel() {
        lifetimeTask?.cancel()
        lifetimeTask = nil
    }

    private func requestDismissal() {
        guard !requestsDismissal else { return }
        lifetimeTask?.cancel()
        lifetimeTask = nil
        requestsDismissal = true
    }
}

@MainActor
struct CreditsNoticeBanner: View {
    let notice: CreditNoticeView
    let safeAreaTop: CGFloat
    let onTap: @MainActor () -> Void

    @State private var isVisible = false
    @StateObject private var lifecycle: CreditsNoticeBannerLifecycle

    init(
        notice: CreditNoticeView,
        safeAreaTop: CGFloat,
        onFullyVisible: @escaping @MainActor () -> Void,
        onTap: @escaping @MainActor () -> Void,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        self.notice = notice
        self.safeAreaTop = safeAreaTop
        self.onTap = onTap
        _lifecycle = StateObject(wrappedValue: CreditsNoticeBannerLifecycle(
            onFullyVisible: onFullyVisible,
            announce: {
                UIAccessibility.post(notification: .announcement, argument: notice.detail)
            },
            onDismiss: onDismiss
        ))
    }

    var body: some View {
        HStack(spacing: CreditsNoticeBannerLayout.iconTextSpacing) {
            Image(MavioUI.Assets.iconCreditsNotice)
                .resizable()
                .scaledToFit()
                .frame(
                    width: CreditsNoticeBannerLayout.iconSize,
                    height: CreditsNoticeBannerLayout.iconSize
                )

            VStack(alignment: .leading, spacing: CreditsNoticeBannerLayout.titleDetailSpacing) {
                Text("Volosophy")
                    .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.caption))
                    .foregroundStyle(MavioUI.Colors.textPrimaryMuted)
                    .frame(height: CreditsNoticeBannerLayout.titleLineHeight)

                Text(notice.detail)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                    .foregroundStyle(.white)
                    .lineLimit(CreditsNoticeBannerLayout.maximumDetailLines)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, CreditsNoticeBannerLayout.iconLeadingInset)
        .padding(.trailing, CreditsNoticeBannerLayout.textTrailingInset)
        .frame(maxWidth: .infinity)
        .frame(height: CreditsNoticeBannerLayout.bannerHeight)
        .background(
            RoundedRectangle(
                cornerRadius: CreditsNoticeBannerLayout.cornerRadius,
                style: .continuous
            )
            .fill(CreditsNoticeBannerLayout.fillColor)
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: CreditsNoticeBannerLayout.cornerRadius,
                style: .continuous
            )
            .stroke(CreditsNoticeBannerLayout.strokeGradient, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.32), radius: 14, y: 8)
        .padding(.horizontal, CreditsNoticeBannerLayout.horizontalInset)
        .padding(.top, safeAreaTop + CreditsNoticeBannerLayout.topSpacing)
        .offset(y: isVisible ? 0 : -(safeAreaTop + CreditsNoticeBannerLayout.bannerHeight))
        .opacity(isVisible ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
            lifecycle.tapDismiss()
        }
        .gesture(
            DragGesture(minimumDistance: 8)
                .onEnded { value in
                    lifecycle.dragDismiss(translation: value.translation)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CreditsNoticeBannerLayout.accessibilityLabel(detail: notice.detail))
        .accessibilityAddTraits(.isStaticText)
        .accessibilityAction(named: Text("Dismiss"), lifecycle.accessibilityDismissAction)
        .onAppear {
            withAnimation(
                .spring(response: 0.35, dampingFraction: 0.86),
                completionCriteria: .removed
            ) {
                isVisible = true
            } completion: {
                lifecycle.entranceAnimationDidComplete()
            }
        }
        .onChange(of: lifecycle.requestsDismissal) { _, requestsDismissal in
            guard requestsDismissal else { return }
            withAnimation(
                .easeIn(duration: 0.2),
                completionCriteria: .removed
            ) {
                isVisible = false
            } completion: {
                lifecycle.dismissalAnimationDidComplete()
            }
        }
        .onDisappear {
            lifecycle.cancel()
        }
    }
}
