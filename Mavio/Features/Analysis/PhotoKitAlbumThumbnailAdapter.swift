import CoreGraphics
import Foundation
import Photos
import UIKit

struct AlbumThumbnailPhotoKitResult: Sendable, Equatable {
    let data: Data?
    let isDegraded: Bool
    let isCancelled: Bool
    let hasError: Bool
}

protocol AlbumThumbnailPhotoKitAdapting: Sendable {
    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) async -> Int32?

    func cancelImageRequest(_ requestID: Int32) async

    func startCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async

    func stopCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async

    func stopCachingImagesForAllAssets() async
}

enum AlbumThumbnailRequestPolicy {
    static let contentMode: PHImageContentMode = .aspectFill
    static let jpegCompressionQuality: CGFloat = 0.9

    static func makeOptions() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.version = .current
        options.isNetworkAccessAllowed = true
        return options
    }
}
