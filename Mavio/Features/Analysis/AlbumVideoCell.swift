import SwiftUI
import UIKit

struct AlbumVideoCellPreparedImage: @unchecked Sendable {
    // UIImage is immutable and fully prepared before this wrapper crosses actors.
    let image: UIImage
}

struct AlbumVideoCellImageDecoder: Sendable {
    private let decode: @Sendable (Data) -> UIImage?

    init() {
        decode = { data in UIImage(data: data) }
    }

    init(decode: @escaping @Sendable (Data) -> UIImage?) {
        self.decode = decode
    }

    func prepare(_ data: Data) async -> AlbumVideoCellPreparedImage? {
        let decode = decode
        let task: Task<AlbumVideoCellPreparedImage?, Never> = Task.detached(
            priority: .userInitiated
        ) {
            autoreleasepool {
                guard !Task.isCancelled, let decoded = decode(data) else {
                    return nil
                }
                let prepared = decoded.preparingForDisplay() ?? decoded
                guard !Task.isCancelled else { return nil }
                return AlbumVideoCellPreparedImage(image: prepared)
            }
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}

enum AlbumVideoCellGeometry {
    static let selectionSize: CGFloat = 24
    static let selectionInset: CGFloat = 6
    static let cloudSize: CGFloat = 24
    static let cloudInset: CGFloat = 4
    static let durationHeight: CGFloat = 18
    static let durationHorizontalPadding: CGFloat = 6
    static let durationInset: CGFloat = 6

    static func cellFrame(side: CGFloat) -> CGRect {
        let side = side.isFinite ? max(0, side) : 0
        return CGRect(x: 0, y: 0, width: side, height: side)
    }

    static func selectionFrame(side: CGFloat) -> CGRect {
        let side = cellFrame(side: side).width
        return CGRect(
            x: side - selectionInset - selectionSize,
            y: selectionInset,
            width: selectionSize,
            height: selectionSize
        )
    }
}

@MainActor
struct AlbumVideoCellDisplayState {
    let image: UIImage?
    let availability: PhotoLibraryAvailability
}

@MainActor
struct AlbumVideoCellLoadState {
    private(set) var activeKey: AlbumThumbnailKey?
    private(set) var thumbnailQuality: AlbumThumbnailQuality?
    private(set) var preparedImage: AlbumVideoCellPreparedImage?
    private(set) var availability: PhotoLibraryAvailability = .unknown

    mutating func begin(_ key: AlbumThumbnailKey?) {
        activeKey = key
        thumbnailQuality = nil
        preparedImage = nil
        availability = .unknown
    }

    mutating func beginIfTaskActive(_ key: AlbumThumbnailKey?) -> Bool {
        guard !Task.isCancelled else { return false }
        begin(key)
        return true
    }

    func accepts(
        _ update: AlbumThumbnailUpdate,
        for key: AlbumThumbnailKey
    ) -> Bool {
        guard activeKey == key else { return false }
        return !(thumbnailQuality == .final && update.quality == .preview)
    }

    mutating func apply(
        _ update: AlbumThumbnailUpdate,
        preparedImage: AlbumVideoCellPreparedImage,
        for key: AlbumThumbnailKey
    ) {
        guard accepts(update, for: key) else { return }
        thumbnailQuality = update.quality
        self.preparedImage = preparedImage
    }

    mutating func applyAvailability(
        _ value: PhotoLibraryAvailability,
        for key: AlbumThumbnailKey
    ) {
        guard activeKey == key else { return }
        availability = value
    }

    func display(for requestedKey: AlbumThumbnailKey?) -> AlbumVideoCellDisplayState {
        guard activeKey == requestedKey else {
            return AlbumVideoCellDisplayState(
                image: nil,
                availability: .unknown
            )
        }
        return AlbumVideoCellDisplayState(
            image: preparedImage?.image,
            availability: availability
        )
    }
}

struct AlbumVideoCellContent: View {
    let side: CGFloat
    let image: UIImage?
    let availability: PhotoLibraryAvailability
    let duration: String
    let isSelected: Bool

    private var cellSide: CGFloat {
        AlbumVideoCellGeometry.cellFrame(side: side).width
    }

    var body: some View {
        ZStack {
            Color.black
                .frame(width: cellSide, height: cellSide)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cellSide, height: cellSide)
                    .clipped()
                    .transaction { $0.animation = nil }
            }
        }
        .frame(width: cellSide, height: cellSide)
        .clipped()
        .overlay {
            selectionIndicator
                .frame(
                    width: AlbumVideoCellGeometry.selectionSize,
                    height: AlbumVideoCellGeometry.selectionSize
                )
                .position(
                    x: AlbumVideoCellGeometry.selectionFrame(side: cellSide).midX,
                    y: AlbumVideoCellGeometry.selectionFrame(side: cellSide).midY
                )
        }
        .overlay(alignment: .topLeading) {
            if availability.showsCloudMarker {
                Image(MavioUI.Assets.iconAlbumCloud)
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(
                        width: AlbumVideoCellGeometry.cloudSize,
                        height: AlbumVideoCellGeometry.cloudSize
                    )
                    .padding(AlbumVideoCellGeometry.cloudInset)
                    .transaction { $0.animation = nil }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(duration)
                .font(MavioUI.Typography.inter(11))
                .foregroundStyle(.white)
                .frame(height: 14)
                .padding(.horizontal, AlbumVideoCellGeometry.durationHorizontalPadding)
                .frame(height: AlbumVideoCellGeometry.durationHeight)
                .background(
                    Color(red: 18 / 255, green: 18 / 255, blue: 24 / 255)
                        .opacity(0.90)
                )
                .clipShape(Capsule())
                .padding(AlbumVideoCellGeometry.durationInset)
                .transaction { $0.animation = nil }
        }
        .clipped()
        .contentShape(Rectangle())
    }

    private var selectionIndicator: some View {
        ZStack {
            Circle()
                .stroke(.white, lineWidth: 1)
                .opacity(isSelected ? 0 : 1)

            Image(MavioUI.Assets.iconAlbumSelected)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .opacity(isSelected ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.20), value: isSelected)
    }
}

struct AlbumVideoCell: View {
    let video: PhotoLibraryVideo
    let side: CGFloat
    let targetPixelSize: CGSize?
    let isSelected: Bool
    let service: any PhotoLibraryVideoServing
    let thumbnailLoader: any AlbumThumbnailLoading
    let imageDecoder: AlbumVideoCellImageDecoder
    let onSelect: @MainActor () -> Void
    let onMount: @MainActor (UUID, String) -> Void
    let onUnmount: @MainActor (UUID) -> Void

    @State private var mountToken = UUID()
    @State private var loadState = AlbumVideoCellLoadState()

    init(
        video: PhotoLibraryVideo,
        side: CGFloat,
        targetPixelSize: CGSize?,
        isSelected: Bool,
        service: any PhotoLibraryVideoServing,
        thumbnailLoader: any AlbumThumbnailLoading,
        imageDecoder: AlbumVideoCellImageDecoder = AlbumVideoCellImageDecoder(),
        onSelect: @escaping @MainActor () -> Void,
        onMount: @escaping @MainActor (UUID, String) -> Void,
        onUnmount: @escaping @MainActor (UUID) -> Void
    ) {
        self.video = video
        self.side = side
        self.targetPixelSize = targetPixelSize
        self.isSelected = isSelected
        self.service = service
        self.thumbnailLoader = thumbnailLoader
        self.imageDecoder = imageDecoder
        self.onSelect = onSelect
        self.onMount = onMount
        self.onUnmount = onUnmount
    }

    private var requestKey: AlbumThumbnailKey? {
        guard let targetPixelSize else { return nil }
        return AlbumThumbnailKey(
            identifier: video.id,
            targetPixelSize: targetPixelSize
        )
    }

    private var cellSide: CGFloat {
        AlbumVideoCellGeometry.cellFrame(side: side).width
    }

    var body: some View {
        let display = loadState.display(for: requestKey)
        Button(action: onSelect) {
            AlbumVideoCellContent(
                side: cellSide,
                image: display.image,
                availability: display.availability,
                duration: AlbumDurationFormatter.string(seconds: video.duration),
                isSelected: isSelected
            )
        }
        .buttonStyle(.plain)
        .frame(width: cellSide, height: cellSide)
        .contentShape(Rectangle())
        .onAppear { onMount(mountToken, video.id) }
        .onDisappear { onUnmount(mountToken) }
        .onChange(of: video.id) { oldID, newID in
            guard oldID != newID else { return }
            onUnmount(mountToken)
            onMount(mountToken, newID)
        }
        .task(id: requestKey) {
            await load(requestKey)
        }
    }

    @MainActor
    private func load(_ key: AlbumThumbnailKey?) async {
        var didBegin = false
        withTransaction(Transaction(animation: nil)) {
            didBegin = loadState.beginIfTaskActive(key)
        }
        guard didBegin else { return }
        guard let key else { return }
        guard loadState.activeKey == key, !Task.isCancelled else { return }

        let updates = await thumbnailLoader.updates(
            for: key.identifier,
            targetPixelSize: key.targetPixelSize
        )
        guard loadState.activeKey == key, !Task.isCancelled else { return }

        let service = service
        let availabilityTask = Task(priority: .utility) { @MainActor in
            let value = await service.availability(identifier: key.identifier)
            guard !Task.isCancelled else { return }
            withTransaction(Transaction(animation: nil)) {
                loadState.applyAvailability(value, for: key)
            }
        }

        await withTaskCancellationHandler {
            for await update in updates {
                guard !Task.isCancelled else { break }
                guard loadState.accepts(update, for: key) else { continue }
                guard let preparedImage = await imageDecoder.prepare(update.data) else {
                    continue
                }
                guard !Task.isCancelled else { break }
                withTransaction(Transaction(animation: nil)) {
                    loadState.apply(
                        update,
                        preparedImage: preparedImage,
                        for: key
                    )
                }
            }
            if !Task.isCancelled {
                await availabilityTask.value
            }
        } onCancel: {
            availabilityTask.cancel()
        }
        availabilityTask.cancel()
    }
}
