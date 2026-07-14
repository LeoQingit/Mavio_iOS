import Darwin
import Foundation
import Photos
import UIKit

enum PhotoLibraryAuthorization: Equatable, Sendable {
    case notDetermined
    case authorized
    case limited
    case denied

    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notDetermined
        case .authorized:
            self = .authorized
        case .limited:
            self = .limited
        default:
            self = .denied
        }
    }
}

struct PhotoLibraryVideo: Identifiable, Equatable, Sendable {
    let id: String
    let creationDate: Date?
    let duration: TimeInterval

    static func sorted(_ values: [Self]) -> [Self] {
        values.sorted {
            switch ($0.creationDate, $1.creationDate) {
            case let (lhs?, rhs?) where lhs != rhs:
                return lhs > rhs
            case (nil, _?):
                return false
            case (_?, nil):
                return true
            default:
                return $0.id < $1.id
            }
        }
    }
}

enum PhotoLibraryAvailability: Equatable, Sendable {
    case local
    case networkRequired
    case unknown

    var showsCloudMarker: Bool {
        self == .networkRequired
    }
}

enum AlbumDurationFormatter {
    static func string(seconds: TimeInterval) -> String {
        let totalSeconds = seconds.isFinite ? max(0, Int(seconds.rounded(.down))) : 0
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let remainingSeconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}

protocol PhotoLibraryVideoServing: Sendable {
    func authorization() async -> PhotoLibraryAuthorization
    func requestAuthorization() async -> PhotoLibraryAuthorization
    func videos() async throws -> [PhotoLibraryVideo]
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data?
    func availability(identifier: String) async -> PhotoLibraryAvailability
    func changes() -> AsyncStream<Void>
    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws
}

enum PhotoLibraryVideoServiceError: Error {
    case assetNotFound
    case videoResourceNotFound
}

actor PhotoLibraryVideoService: PhotoLibraryVideoServing {
    private let imageManager = PHCachingImageManager()
    private let resourceManager = PHAssetResourceManager.default()
    private nonisolated let changeRelay: PhotoLibraryChangeRelay

    init() {
        changeRelay = PhotoLibraryChangeRelay(photoLibrary: .shared())
    }

    deinit {
        changeRelay.invalidate()
    }

    func authorization() async -> PhotoLibraryAuthorization {
        PhotoLibraryAuthorization(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    func requestAuthorization() async -> PhotoLibraryAuthorization {
        PhotoLibraryAuthorization(
            await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        )
    }

    func videos() async throws -> [PhotoLibraryVideo] {
        let result = PHAsset.fetchAssets(with: .video, options: nil)
        var values: [PhotoLibraryVideo] = []
        values.reserveCapacity(result.count)
        for index in 0..<result.count {
            let asset = result.object(at: index)
            values.append(
                PhotoLibraryVideo(
                    id: asset.localIdentifier,
                    creationDate: asset.creationDate,
                    duration: asset.duration
                )
            )
        }
        return PhotoLibraryVideo.sorted(values)
    }

    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data? {
        guard let asset = asset(identifier: identifier) else { return nil }
        let manager = imageManager
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        let state = PhotoKitRequestState<Data?>()

        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    state.install(continuation)
                    if Task.isCancelled {
                        state.cancel()
                        return
                    }
                    let requestID = manager.requestImage(
                        for: asset,
                        targetSize: targetPixelSize,
                        contentMode: .aspectFill,
                        options: options
                    ) { image, info in
                        let isCancelled = info?[PHImageCancelledKey] as? Bool == true
                        let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool == true
                        let failed = info?[PHImageErrorKey] != nil
                        let data = isCancelled || isDegraded || failed
                            ? nil
                            : image?.jpegData(compressionQuality: 0.9)
                        state.complete(.success(data))
                    }
                    state.installRequest(requestID) { manager.cancelImageRequest($0) }
                }
            } onCancel: {
                state.cancel()
            }
        } catch {
            return nil
        }
    }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        guard let asset = asset(identifier: identifier) else { return .unknown }
        let manager = imageManager
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.version = .current
        let state = PhotoKitRequestState<PhotoLibraryAvailability>()

        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    state.install(continuation)
                    if Task.isCancelled {
                        state.cancel()
                        return
                    }
                    let requestID = manager.requestAVAsset(forVideo: asset, options: options) {
                        avAsset,
                        _,
                        info in
                        let value: PhotoLibraryAvailability
                        if avAsset != nil {
                            value = .local
                        } else if info?[PHImageResultIsInCloudKey] as? Bool == true {
                            value = .networkRequired
                        } else {
                            value = .unknown
                        }
                        state.complete(.success(value))
                    }
                    state.installRequest(requestID) { manager.cancelImageRequest($0) }
                }
            } onCancel: {
                state.cancel()
            }
        } catch {
            return .unknown
        }
    }

    nonisolated func changes() -> AsyncStream<Void> {
        changeRelay.stream()
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        try Task.checkCancellation()
        guard let asset = asset(identifier: identifier) else {
            throw PhotoLibraryVideoServiceError.assetNotFound
        }
        guard let resource = videoResource(for: asset) else {
            throw PhotoLibraryVideoServiceError.videoResourceNotFound
        }

        try Task.checkCancellation()
        let transaction = try PhotoLibraryDestinationTransaction(destinationURL: destinationURL)
        let state = PhotoLibraryResourceWriteState(
            transaction: transaction,
            manager: resourceManager,
            progress: progress
        )
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = networkAccessAllowed
        options.progressHandler = { value in
            state.reportProgress(value)
        }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.install(continuation)
                if Task.isCancelled {
                    state.cancel()
                    return
                }
                let requestID = resourceManager.requestData(
                    for: resource,
                    options: options,
                    dataReceivedHandler: { data in
                        state.write(data)
                    },
                    completionHandler: { error in
                        state.finish(error: error)
                    }
                )
                state.installRequest(requestID)
            }
        } onCancel: {
            state.cancel()
        }
    }

    private func asset(identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    private func videoResource(for asset: PHAsset) -> PHAssetResource? {
        PHAssetResource.assetResources(for: asset)
            .enumerated()
            .filter { $0.element.type == .fullSizeVideo || $0.element.type == .video }
            .sorted { lhs, rhs in
                let lhsRank = lhs.element.type == .fullSizeVideo ? 0 : 1
                let rhsRank = rhs.element.type == .fullSizeVideo ? 0 : 1
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                if lhs.element.originalFilename != rhs.element.originalFilename {
                    return lhs.element.originalFilename < rhs.element.originalFilename
                }
                if lhs.element.uniformTypeIdentifier != rhs.element.uniformTypeIdentifier {
                    return lhs.element.uniformTypeIdentifier < rhs.element.uniformTypeIdentifier
                }
                return lhs.offset < rhs.offset
            }
            .first?
            .element
    }
}

final class PhotoLibraryDestinationTransaction: @unchecked Sendable {
    typealias OpenStagingFile = @Sendable (URL) throws -> FileHandle
    typealias CommitStagingFile = @Sendable (URL, URL) throws -> Void

    let stagingURL: URL

    private let destinationURL: URL
    private let fileManager: FileManager
    private let commitStagingFile: CommitStagingFile
    private var fileHandle: FileHandle?
    private var isFinished = false

    init(
        destinationURL: URL,
        fileManager: FileManager = .default,
        openStagingFile: @escaping OpenStagingFile = { try FileHandle(forWritingTo: $0) },
        commitStagingFile: @escaping CommitStagingFile = { stagingURL, destinationURL in
            try PhotoLibraryDestinationTransaction.atomicCommit(
                stagingURL: stagingURL,
                destinationURL: destinationURL
            )
        }
    ) throws {
        self.destinationURL = destinationURL
        self.fileManager = fileManager
        self.commitStagingFile = commitStagingFile
        stagingURL = destinationURL
            .deletingLastPathComponent()
            .appendingPathComponent(
                ".\(destinationURL.lastPathComponent).\(UUID().uuidString).staging"
            )

        guard fileManager.createFile(atPath: stagingURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            fileHandle = try openStagingFile(stagingURL)
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            throw error
        }
    }

    deinit {
        rollback()
    }

    func write(_ data: Data) throws {
        guard !isFinished, let fileHandle else {
            throw CocoaError(.fileWriteUnknown)
        }
        try fileHandle.write(contentsOf: data)
    }

    func commit() throws {
        guard !isFinished else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            try closeStagingFile()
            try commitStagingFile(stagingURL, destinationURL)
            isFinished = true
        } catch {
            let commitError = error
            rollback()
            throw commitError
        }
    }

    func rollback() {
        guard !isFinished else { return }
        isFinished = true
        try? closeStagingFile()
        try? fileManager.removeItem(at: stagingURL)
    }

    private func closeStagingFile() throws {
        guard let fileHandle else { return }
        self.fileHandle = nil
        try fileHandle.close()
    }

    private static func atomicCommit(stagingURL: URL, destinationURL: URL) throws {
        guard Darwin.rename(stagingURL.path, destinationURL.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

final class PhotoLibraryProgressDelivery: @unchecked Sendable {
    private let lock = NSLock()
    private let continuation: AsyncStream<Double?>.Continuation
    private let deliveryTask: Task<Void, Never>
    private var isAccepting = true

    init(deliver: @escaping @Sendable (Double?) async -> Void) {
        let pair = AsyncStream<Double?>.makeStream(bufferingPolicy: .unbounded)
        continuation = pair.continuation
        deliveryTask = Task {
            for await value in pair.stream {
                await deliver(value)
            }
        }
    }

    deinit {
        stopAccepting()
        deliveryTask.cancel()
    }

    func accept(_ value: Double?) {
        lock.lock()
        guard isAccepting else {
            lock.unlock()
            return
        }
        continuation.yield(value)
        lock.unlock()
    }

    func stopAccepting() {
        lock.lock()
        guard isAccepting else {
            lock.unlock()
            return
        }
        isAccepting = false
        continuation.finish()
        lock.unlock()
    }

    func finish() async {
        stopAccepting()
        await deliveryTask.value
    }
}

private final class PhotoLibraryChangeRelay:
    NSObject,
    PHPhotoLibraryChangeObserver,
    @unchecked Sendable
{
    private let photoLibrary: PHPhotoLibrary
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<Void>.Continuation] = [:]
    private var isRegistered = true

    init(photoLibrary: PHPhotoLibrary) {
        self.photoLibrary = photoLibrary
        super.init()
        photoLibrary.register(self)
    }

    deinit {
        invalidate()
    }

    func invalidate() {
        lock.lock()
        guard isRegistered else {
            lock.unlock()
            return
        }
        isRegistered = false
        let values = Array(continuations.values)
        continuations.removeAll()
        lock.unlock()
        photoLibrary.unregisterChangeObserver(self)
        values.forEach { $0.finish() }
    }

    func stream() -> AsyncStream<Void> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            lock.lock()
            if isRegistered {
                continuations[id] = continuation
            }
            let shouldFinish = !isRegistered
            lock.unlock()
            if shouldFinish {
                continuation.finish()
                return
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeContinuation(id: id)
            }
        }
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        lock.lock()
        let values = Array(continuations.values)
        lock.unlock()
        values.forEach { $0.yield() }
    }

    private func removeContinuation(id: UUID) {
        lock.lock()
        continuations.removeValue(forKey: id)
        lock.unlock()
    }
}

private final class PhotoKitRequestState<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, any Error>?
    private var pendingResult: Result<Value, any Error>?
    private var requestID: PHImageRequestID?
    private var cancelRequest: (@Sendable (PHImageRequestID) -> Void)?
    private var isComplete = false
    private var isCancelled = false

    func install(_ continuation: CheckedContinuation<Value, any Error>) {
        lock.lock()
        if let result = pendingResult {
            pendingResult = nil
            lock.unlock()
            continuation.resume(with: result)
        } else {
            self.continuation = continuation
            lock.unlock()
        }
    }

    func installRequest(
        _ requestID: PHImageRequestID,
        cancel: @escaping @Sendable (PHImageRequestID) -> Void
    ) {
        lock.lock()
        let shouldCancel = isCancelled
        if !isComplete {
            self.requestID = requestID
            cancelRequest = cancel
        }
        lock.unlock()
        if shouldCancel {
            cancel(requestID)
        }
    }

    func complete(_ result: Result<Value, any Error>) {
        lock.lock()
        guard !isComplete else {
            lock.unlock()
            return
        }
        isComplete = true
        let continuation = continuation
        self.continuation = nil
        requestID = nil
        cancelRequest = nil
        if continuation == nil {
            pendingResult = result
        }
        lock.unlock()
        continuation?.resume(with: result)
    }

    func cancel() {
        lock.lock()
        guard !isComplete else {
            lock.unlock()
            return
        }
        isComplete = true
        isCancelled = true
        let continuation = continuation
        let requestID = requestID
        let cancelRequest = cancelRequest
        self.continuation = nil
        self.requestID = nil
        self.cancelRequest = nil
        let result: Result<Value, any Error> = .failure(CancellationError())
        if continuation == nil {
            pendingResult = result
        }
        lock.unlock()
        if let requestID {
            cancelRequest?(requestID)
        }
        continuation?.resume(with: result)
    }
}

private final class PhotoLibraryResourceWriteState: @unchecked Sendable {
    private let transaction: PhotoLibraryDestinationTransaction
    private let manager: PHAssetResourceManager
    private let progressDelivery: PhotoLibraryProgressDelivery
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    private var pendingResult: Result<Void, any Error>?
    private var requestID: PHAssetResourceDataRequestID?
    private var isTerminal = false
    private var shouldCancelRequest = false

    init(
        transaction: PhotoLibraryDestinationTransaction,
        manager: PHAssetResourceManager,
        progress: @escaping @Sendable (Double?) async -> Void
    ) {
        self.transaction = transaction
        self.manager = manager
        progressDelivery = PhotoLibraryProgressDelivery(deliver: progress)
    }

    func install(_ continuation: CheckedContinuation<Void, any Error>) {
        lock.lock()
        if let result = pendingResult {
            pendingResult = nil
            lock.unlock()
            continuation.resume(with: result)
        } else {
            self.continuation = continuation
            lock.unlock()
        }
    }

    func installRequest(_ requestID: PHAssetResourceDataRequestID) {
        lock.lock()
        let shouldCancel = shouldCancelRequest
        if !isTerminal {
            self.requestID = requestID
        }
        lock.unlock()
        if shouldCancel {
            manager.cancelDataRequest(requestID)
        }
    }

    func write(_ data: Data) {
        lock.lock()
        guard !isTerminal else {
            lock.unlock()
            return
        }
        do {
            try transaction.write(data)
            lock.unlock()
        } catch {
            lock.unlock()
            complete(error: error, cancelRequest: true)
        }
    }

    func reportProgress(_ value: Double) {
        lock.lock()
        guard !isTerminal else {
            lock.unlock()
            return
        }
        progressDelivery.accept(min(max(value, 0), 1))
        lock.unlock()
    }

    func finish(error: (any Error)?) {
        complete(error: error, cancelRequest: false)
    }

    func cancel() {
        complete(error: CancellationError(), cancelRequest: true)
    }

    private func complete(error: (any Error)?, cancelRequest: Bool) {
        lock.lock()
        guard !isTerminal else {
            lock.unlock()
            return
        }
        isTerminal = true
        shouldCancelRequest = cancelRequest
        progressDelivery.stopAccepting()
        let requestID = requestID
        self.requestID = nil
        lock.unlock()

        if cancelRequest, let requestID {
            manager.cancelDataRequest(requestID)
        }

        Task { [self] in
            await progressDelivery.finish()
            let result: Result<Void, any Error>
            if let error {
                transaction.rollback()
                result = .failure(error)
            } else {
                do {
                    try transaction.commit()
                    result = .success(())
                } catch {
                    result = .failure(error)
                }
            }
            resolve(result)
        }
    }

    private func resolve(_ result: Result<Void, any Error>) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        if continuation == nil {
            pendingResult = result
        }
        lock.unlock()
        continuation?.resume(with: result)
    }
}
