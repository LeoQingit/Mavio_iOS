import ImageIO
import SwiftUI
import UIKit

struct AnalysisSessionThumbnailKey: Hashable, Sendable {
    let url: URL
    let revision: UInt64
}

struct AnalysisSessionThumbnailPreparedImage: @unchecked Sendable {
    // UIImage is immutable and fully decoded before it crosses back to the main actor.
    let image: UIImage
}

struct AnalysisSessionThumbnailLoader: Sendable {
    typealias Load = @Sendable (URL) -> AnalysisSessionThumbnailPreparedImage?

    private let load: Load

    init(
        maximumPixelDimension: CGFloat = AnalysisSessionThumbnailPolicy.maximumPixelDimension
    ) {
        let maximumPixelDimension = max(maximumPixelDimension, 1)
        load = { url in
            guard !Task.isCancelled else { return nil }
            let sourceOptions = [
                kCGImageSourceShouldCache: false
            ] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
                return nil
            }
            let thumbnailOptions = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixelDimension,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary
            guard !Task.isCancelled,
                  let cgImage = CGImageSourceCreateThumbnailAtIndex(
                      source,
                      0,
                      thumbnailOptions
                  ) else {
                return nil
            }
            let image = UIImage(cgImage: cgImage)
            return AnalysisSessionThumbnailPreparedImage(
                image: image.preparingForDisplay() ?? image
            )
        }
    }

    init(load: @escaping Load) {
        self.load = load
    }

    func prepare(_ url: URL) async -> AnalysisSessionThumbnailPreparedImage? {
        let load = load
        let task: Task<AnalysisSessionThumbnailPreparedImage?, Never> = Task.detached(
            priority: .userInitiated
        ) {
            autoreleasepool {
                guard !Task.isCancelled else { return nil }
                return load(url)
            }
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}

final class AnalysisSessionThumbnailCache: @unchecked Sendable {
    static let shared = AnalysisSessionThumbnailCache()

    private let images = NSCache<NSString, UIImage>()
    private let loader: AnalysisSessionThumbnailLoader

    init(loader: AnalysisSessionThumbnailLoader = AnalysisSessionThumbnailLoader()) {
        self.loader = loader
        images.countLimit = 32
    }

    func image(for key: AnalysisSessionThumbnailKey) -> UIImage? {
        images.object(forKey: cacheKey(for: key))
    }

    @discardableResult
    func prepare(_ key: AnalysisSessionThumbnailKey) async -> UIImage? {
        if let image = image(for: key) { return image }
        guard let prepared = await loader.prepare(key.url), !Task.isCancelled else {
            return nil
        }
        store(prepared, for: key)
        return prepared.image
    }

    func prepare(
        _ keys: [AnalysisSessionThumbnailKey],
        maximumConcurrentTasks: Int = 4
    ) async {
        guard !keys.isEmpty else { return }
        let concurrency = min(max(maximumConcurrentTasks, 1), keys.count)
        await withTaskGroup(of: Void.self) { group in
            var nextIndex = 0
            for _ in 0..<concurrency {
                let key = keys[nextIndex]
                nextIndex += 1
                group.addTask { [self] in _ = await prepare(key) }
            }
            while await group.next() != nil {
                guard !Task.isCancelled else {
                    group.cancelAll()
                    return
                }
                guard nextIndex < keys.count else { continue }
                let key = keys[nextIndex]
                nextIndex += 1
                group.addTask { [self] in _ = await prepare(key) }
            }
        }
    }

    func store(
        _ prepared: AnalysisSessionThumbnailPreparedImage,
        for key: AnalysisSessionThumbnailKey
    ) {
        images.setObject(prepared.image, forKey: cacheKey(for: key))
    }

    func remove(_ key: AnalysisSessionThumbnailKey) {
        images.removeObject(forKey: cacheKey(for: key))
    }

    private func cacheKey(for key: AnalysisSessionThumbnailKey) -> NSString {
        "\(key.url.standardizedFileURL.path)\u{0}\(key.revision)" as NSString
    }
}

struct AnalysisSessionThumbnailLoadState {
    private(set) var activeKey: AnalysisSessionThumbnailKey?
    private(set) var image: UIImage?

    mutating func begin(
        _ key: AnalysisSessionThumbnailKey?,
        isCancelled: Bool
    ) -> Bool {
        guard !isCancelled else { return false }
        activeKey = key
        image = nil
        return true
    }

    mutating func finish(
        _ image: UIImage?,
        for key: AnalysisSessionThumbnailKey,
        isCancelled: Bool
    ) {
        guard !isCancelled, activeKey == key else { return }
        self.image = image
    }

    func image(for key: AnalysisSessionThumbnailKey?) -> UIImage? {
        activeKey == key ? image : nil
    }
}

struct AnalysisSessionThumbnailImage: View {
    let thumbnailURL: URL?
    let thumbnailRevision: UInt64
    let cache: AnalysisSessionThumbnailCache

    @State private var loadState = AnalysisSessionThumbnailLoadState()

    init(
        thumbnailURL: URL?,
        thumbnailRevision: UInt64,
        cache: AnalysisSessionThumbnailCache = .shared
    ) {
        self.thumbnailURL = thumbnailURL
        self.thumbnailRevision = thumbnailRevision
        self.cache = cache
    }

    private var requestKey: AnalysisSessionThumbnailKey? {
        thumbnailURL.map {
            AnalysisSessionThumbnailKey(url: $0, revision: thumbnailRevision)
        }
    }

    var body: some View {
        let key = requestKey
        Group {
            if let image = displayedImage(for: key) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                MavioUI.Colors.cardBackground
            }
        }
        .task(id: key) {
            await load(key)
        }
    }

    @MainActor
    private func load(_ key: AnalysisSessionThumbnailKey?) async {
        var didBegin = false
        withTransaction(Transaction(animation: nil)) {
            didBegin = loadState.begin(key, isCancelled: Task.isCancelled)
        }
        guard didBegin else { return }
        guard let key else { return }
        if let cached = cache.image(for: key) {
            loadState.finish(cached, for: key, isCancelled: Task.isCancelled)
            return
        }
        let prepared = await cache.prepare(key)
        withTransaction(Transaction(animation: nil)) {
            loadState.finish(prepared, for: key, isCancelled: Task.isCancelled)
        }
    }

    @MainActor
    private func displayedImage(for key: AnalysisSessionThumbnailKey?) -> UIImage? {
        guard let key else { return nil }
        if let image = loadState.image(for: key) { return image }
        return cache.image(for: key)
    }
}

struct AnalysisSessionCard: View {
    enum Metrics {
        static let spinnerSize: CGFloat = 16
        static let retryVisualSize: CGFloat = 16
        static let retryHitSize: CGFloat = 22
        static let retryOpacity = 0.5
        static let completionSize: CGFloat = 18
        static let transitionDuration = 0.2
    }

    let session: AnalysisSession
    let thumbnailURL: URL?
    let thumbnailRevision: UInt64
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            thumbnail
                .frame(width: 68, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote, weight: .medium))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text("\(Self.duration(session.originalDuration.cmTime.seconds))  |  \(statusCopy)")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: Metrics.transitionDuration), value: statusCopy)
            }

            Spacer(minLength: 4)

            statusVisual
                .padding(.trailing, 16)
                .transition(.opacity)
                .animation(.easeInOut(duration: Metrics.transitionDuration), value: session.state)
        }
        .padding(.leading, 6)
        .frame(height: 62)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.9))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        AnalysisSessionThumbnailImage(
            thumbnailURL: thumbnailURL,
            thumbnailRevision: thumbnailRevision
        )
    }

    private var statusCopy: String {
        AnalysisProgressPresentation.status(
            state: session.state,
            phase: session.resolvedPhase,
            failure: session.failureKind
        )
    }

    @ViewBuilder
    private var statusVisual: some View {
        switch session.state {
        case .active, .paused:
            AnalysisSessionSpinner()
        case .failed:
            AnalysisRetryButton(action: onRetry)
        case .completed:
            Image(MavioUI.Assets.iconAnalysisStepComplete)
                .resizable()
                .scaledToFit()
                .saturation(0)
                .opacity(0.75)
                .frame(width: Metrics.completionSize, height: Metrics.completionSize)
        }
    }

    private static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct AnalysisRetryButton: UIViewRepresentable {
    let action: () -> Void

    final class Coordinator: NSObject {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @objc func invoke() {
            action()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: MavioUI.Assets.iconRetry), for: .normal)
        button.imageView?.contentMode = .center
        button.alpha = AnalysisSessionCard.Metrics.retryOpacity
        button.accessibilityLabel = "Retry analysis"
        button.addTarget(context.coordinator, action: #selector(Coordinator.invoke), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.action = action
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UIButton,
        context: Context
    ) -> CGSize? {
        CGSize(
            width: AnalysisSessionCard.Metrics.retryHitSize,
            height: AnalysisSessionCard.Metrics.retryHitSize
        )
    }
}

struct AnalysisSessionSpinner: View {
    static let cycleDuration: TimeInterval = 1

    var body: some View {
        TimelineView(.animation) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration

            Image(MavioUI.Assets.iconAnalysisSpinner)
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(phase * 360))
        }
        .frame(width: AnalysisSessionCard.Metrics.spinnerSize, height: AnalysisSessionCard.Metrics.spinnerSize)
    }
}
