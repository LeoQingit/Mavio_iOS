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

actor AlbumThumbnailLoader {
    private enum RequestEvent: Sendable {
        case result(AlbumThumbnailPhotoKitResult)
        case requestID(Int32?)
        case removeSubscriber(UUID)
    }

    private struct ActiveRequest {
        let token: UUID
        var requestID: Int32?
        var subscribers: [
            UUID: AsyncStream<AlbumThumbnailUpdate>.Continuation
        ]
        let eventContinuation: AsyncStream<RequestEvent>.Continuation
    }

    private let adapter: any AlbumThumbnailPhotoKitAdapting
    private var requests: [AlbumThumbnailKey: ActiveRequest] = [:]
    private var cachedUpdates: [AlbumThumbnailKey: AlbumThumbnailUpdate] = [:]

    init(adapter: any AlbumThumbnailPhotoKitAdapting) {
        self.adapter = adapter
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else {
            return AsyncStream { $0.finish() }
        }

        let subscriberID = UUID()
        let (stream, continuation) = AsyncStream<AlbumThumbnailUpdate>.makeStream(
            bufferingPolicy: .bufferingNewest(2)
        )
        if let cachedUpdate = cachedUpdates[key] {
            continuation.yield(cachedUpdate)
            if cachedUpdate.quality == .final {
                continuation.finish()
                return stream
            }
        }

        if var request = requests[key] {
            let eventContinuation = request.eventContinuation
            continuation.onTermination = { _ in
                eventContinuation.yield(.removeSubscriber(subscriberID))
            }
            request.subscribers[subscriberID] = continuation
            requests[key] = request
        } else {
            let token = UUID()
            let (events, eventContinuation) = AsyncStream<RequestEvent>.makeStream(
                bufferingPolicy: .unbounded
            )
            continuation.onTermination = { _ in
                eventContinuation.yield(.removeSubscriber(subscriberID))
            }
            requests[key] = ActiveRequest(
                token: token,
                requestID: nil,
                subscribers: [subscriberID: continuation],
                eventContinuation: eventContinuation
            )
            startRequest(
                for: key,
                token: token,
                events: events,
                eventContinuation: eventContinuation
            )
        }

        return stream
    }

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> Data? {
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else {
            return nil
        }
        return cachedUpdates[key]?.data
    }

    private func startRequest(
        for key: AlbumThumbnailKey,
        token: UUID,
        events: AsyncStream<RequestEvent>,
        eventContinuation: AsyncStream<RequestEvent>.Continuation
    ) {
        let adapter = adapter
        Task { [weak self] in
            for await event in events {
                guard let self else { return }
                await self.receive(event, for: key, token: token)
            }
        }
        Task {
            let requestID = await adapter.requestImage(
                identifier: key.identifier,
                targetPixelSize: key.targetPixelSize
            ) { result in
                eventContinuation.yield(.result(result))
            }
            let yieldResult = eventContinuation.yield(.requestID(requestID))
            if case .terminated = yieldResult, let requestID {
                await adapter.cancelImageRequest(requestID)
            }
        }
    }

    private func receive(
        _ event: RequestEvent,
        for key: AlbumThumbnailKey,
        token: UUID
    ) async {
        switch event {
        case let .result(result):
            receive(result, for: key, token: token)
        case let .requestID(requestID):
            await installRequestID(requestID, for: key, token: token)
        case let .removeSubscriber(subscriberID):
            await removeSubscriber(subscriberID, for: key, token: token)
        }
    }

    private func installRequestID(
        _ requestID: Int32?,
        for key: AlbumThumbnailKey,
        token: UUID
    ) async {
        guard let requestID else {
            finishRequest(for: key, token: token)
            return
        }
        guard var request = requests[key], request.token == token else {
            await adapter.cancelImageRequest(requestID)
            return
        }
        request.requestID = requestID
        requests[key] = request
    }

    private func receive(
        _ result: AlbumThumbnailPhotoKitResult,
        for key: AlbumThumbnailKey,
        token: UUID
    ) {
        guard let request = requests[key], request.token == token else {
            return
        }
        guard !result.isCancelled, !result.hasError else {
            finishRequest(for: key, token: token)
            return
        }
        guard let data = result.data else {
            if !result.isDegraded {
                finishRequest(for: key, token: token)
            }
            return
        }

        let update = AlbumThumbnailUpdate(
            data: data,
            quality: result.isDegraded ? .preview : .final
        )
        if cachedUpdates[key]?.quality == .final, update.quality == .preview {
            return
        }
        cachedUpdates[key] = update
        request.subscribers.values.forEach { $0.yield(update) }

        if update.quality == .final {
            finishRequest(for: key, token: token)
        }
    }

    private func finishRequest(for key: AlbumThumbnailKey, token: UUID) {
        guard let request = requests[key], request.token == token else {
            return
        }
        requests.removeValue(forKey: key)
        request.eventContinuation.finish()
        request.subscribers.values.forEach { $0.finish() }
    }

    private func removeSubscriber(
        _ subscriberID: UUID,
        for key: AlbumThumbnailKey,
        token: UUID
    ) async {
        guard var request = requests[key], request.token == token else {
            return
        }
        request.subscribers.removeValue(forKey: subscriberID)
        guard request.subscribers.isEmpty else {
            requests[key] = request
            return
        }

        requests.removeValue(forKey: key)
        request.eventContinuation.finish()
        if let requestID = request.requestID {
            await adapter.cancelImageRequest(requestID)
        }
    }
}
