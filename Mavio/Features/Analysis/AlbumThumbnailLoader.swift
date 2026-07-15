import CoreGraphics
import Foundation

enum AlbumThumbnailQuality: Sendable, Equatable {
    case preview
    case final
}

struct AlbumThumbnailUpdate: Sendable, Equatable {
    let data: Data
    let quality: AlbumThumbnailQuality
}

struct AlbumThumbnailViewport: Sendable, Equatable {
    let orderedIdentifiers: [String]
    let visibleRange: Range<Int>
    let itemsPerViewport: Int
    let targetPixelSize: CGSize
}

struct AlbumThumbnailKey: Hashable, Sendable {
    let identifier: String
    let pixelWidth: Int
    let pixelHeight: Int

    init?(identifier: String, targetPixelSize: CGSize) {
        guard
            !identifier.isEmpty,
            targetPixelSize.width.isFinite,
            targetPixelSize.height.isFinite,
            targetPixelSize.width > 0,
            targetPixelSize.height > 0,
            let pixelWidth = Int(exactly: targetPixelSize.width.rounded(.up)),
            let pixelHeight = Int(exactly: targetPixelSize.height.rounded(.up))
        else {
            return nil
        }
        self.identifier = identifier
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    var targetPixelSize: CGSize {
        CGSize(width: pixelWidth, height: pixelHeight)
    }
}

enum AlbumThumbnailTarget {
    static func pixelSize(cellPointSide: CGFloat, displayScale: CGFloat) -> CGSize? {
        guard
            cellPointSide.isFinite,
            displayScale.isFinite,
            cellPointSide > 0,
            displayScale > 0
        else {
            return nil
        }
        let side = ceil(cellPointSide * displayScale)
        guard side.isFinite, side > 0 else {
            return nil
        }
        return CGSize(width: side, height: side)
    }
}

protocol AlbumThumbnailLoading: Sendable {
    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> AsyncStream<AlbumThumbnailUpdate>

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data?

    func invalidate(_ identifiers: Set<String>) async
    func handleMemoryWarning() async
    func reset() async
}
