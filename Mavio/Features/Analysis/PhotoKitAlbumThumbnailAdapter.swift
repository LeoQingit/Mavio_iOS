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

struct AlbumThumbnailRetainedAssetRegistry<Asset> {
    private var assetsByKey: [AlbumThumbnailKey: Asset] = [:]

    mutating func record(
        _ asset: Asset,
        identifier: String,
        targetPixelSize: CGSize
    ) {
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else { return }
        assetsByKey[key] = asset
    }

    mutating func take(
        identifiers: [String],
        targetPixelSize: CGSize
    ) -> [Asset] {
        var keysToRemove: Set<AlbumThumbnailKey> = []
        let assets = identifiers.compactMap { identifier -> Asset? in
            guard
                let key = AlbumThumbnailKey(
                    identifier: identifier,
                    targetPixelSize: targetPixelSize
                ),
                let asset = assetsByKey[key]
            else {
                return nil
            }
            keysToRemove.insert(key)
            return asset
        }
        for key in keysToRemove {
            assetsByKey.removeValue(forKey: key)
        }
        return assets
    }

    mutating func removeAll() {
        assetsByKey.removeAll()
    }
}

final class AlbumThumbnailJPEGResultEncoder: Sendable {
    private let queue = DispatchQueue(
        label: "com.mavio.album-thumbnail.jpeg",
        qos: .userInitiated
    )

    func submit(
        image: UIImage?,
        isDegraded: Bool,
        isCancelled: Bool,
        hasError: Bool,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) {
        queue.async {
            let data = isCancelled || hasError
                ? nil
                : image?.jpegData(
                    compressionQuality: AlbumThumbnailRequestPolicy.jpegCompressionQuality
                )
            result(AlbumThumbnailPhotoKitResult(
                data: data,
                isDegraded: isDegraded,
                isCancelled: isCancelled,
                hasError: hasError
            ))
        }
    }
}

actor PhotoKitAlbumThumbnailAdapter: AlbumThumbnailPhotoKitAdapting {
    private let imageManager = PHCachingImageManager()
    private var retainedAssets = AlbumThumbnailRetainedAssetRegistry<PHAsset>()

    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) -> Int32? {
        guard let asset = asset(identifier: identifier) else { return nil }
        let options = AlbumThumbnailRequestPolicy.makeOptions()
        let encoder = AlbumThumbnailJPEGResultEncoder()
        return imageManager.requestImage(
            for: asset,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: options
        ) { image, info in
            let isCancelled = info?[PHImageCancelledKey] as? Bool == true
            let hasError = info?[PHImageErrorKey] != nil
            let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool == true
            encoder.submit(
                image: image,
                isDegraded: isDegraded,
                isCancelled: isCancelled,
                hasError: hasError,
                result: result
            )
        }
    }

    func cancelImageRequest(_ requestID: Int32) {
        imageManager.cancelImageRequest(requestID)
    }

    func startCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) {
        let assets = assets(identifiers: identifiers)
        guard !assets.isEmpty else { return }
        for asset in assets {
            retainedAssets.record(
                asset,
                identifier: asset.localIdentifier,
                targetPixelSize: targetPixelSize
            )
        }
        imageManager.startCachingImages(
            for: assets,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: AlbumThumbnailRequestPolicy.makeOptions()
        )
    }

    func stopCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) {
        let assets = retainedAssets.take(
            identifiers: identifiers,
            targetPixelSize: targetPixelSize
        )
        guard !assets.isEmpty else { return }
        imageManager.stopCachingImages(
            for: assets,
            targetSize: targetPixelSize,
            contentMode: AlbumThumbnailRequestPolicy.contentMode,
            options: AlbumThumbnailRequestPolicy.makeOptions()
        )
    }

    func stopCachingImagesForAllAssets() {
        retainedAssets.removeAll()
        imageManager.stopCachingImagesForAllAssets()
    }

    private func asset(identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(
            withLocalIdentifiers: [identifier],
            options: nil
        ).firstObject
    }

    private func assets(identifiers: [String]) -> [PHAsset] {
        let fetchedAssets = PHAsset.fetchAssets(
            withLocalIdentifiers: identifiers,
            options: nil
        )
        var assetsByID: [String: PHAsset] = [:]
        fetchedAssets.enumerateObjects { asset, _, _ in
            assetsByID[asset.localIdentifier] = asset
        }
        return identifiers.compactMap { assetsByID[$0] }
    }
}
