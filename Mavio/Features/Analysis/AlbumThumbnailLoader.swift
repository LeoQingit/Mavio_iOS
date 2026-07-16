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

private struct AlbumThumbnailCache {
    private struct Entry {
        let update: AlbumThumbnailUpdate
        let access: UInt64
    }

    let costLimit: Int
    private var totalCost = 0
    private var clock: UInt64 = 0
    private var entries: [AlbumThumbnailKey: Entry] = [:]

    init(costLimit: Int) {
        self.costLimit = max(0, costLimit)
    }

    mutating func value(for key: AlbumThumbnailKey) -> AlbumThumbnailUpdate? {
        guard let entry = entries[key] else { return nil }
        clock &+= 1
        entries[key] = Entry(update: entry.update, access: clock)
        return entry.update
    }

    mutating func insert(
        _ update: AlbumThumbnailUpdate,
        for key: AlbumThumbnailKey
    ) {
        if entries[key]?.update.quality == .final, update.quality == .preview {
            return
        }
        if let oldEntry = entries.removeValue(forKey: key) {
            totalCost -= oldEntry.update.data.count
        }
        guard update.data.count <= costLimit else { return }

        clock &+= 1
        entries[key] = Entry(update: update, access: clock)
        totalCost += update.data.count
        while totalCost > costLimit, let key = leastRecentlyUsedKey() {
            totalCost -= entries.removeValue(forKey: key)!.update.data.count
        }
    }

    mutating func remove(identifiers: Set<String>) {
        removeEntries { identifiers.contains($0.identifier) }
    }

    mutating func keepOnly(targetPixelSize: CGSize) {
        guard let target = AlbumThumbnailKey(
            identifier: "_",
            targetPixelSize: targetPixelSize
        ) else {
            removeAll()
            return
        }
        removeEntries {
            $0.pixelWidth != target.pixelWidth || $0.pixelHeight != target.pixelHeight
        }
    }

    mutating func removeAll() {
        entries.removeAll()
        totalCost = 0
    }

    private func leastRecentlyUsedKey() -> AlbumThumbnailKey? {
        entries.min { lhs, rhs in
            if lhs.value.access != rhs.value.access {
                return lhs.value.access < rhs.value.access
            }
            if lhs.key.identifier != rhs.key.identifier {
                return lhs.key.identifier < rhs.key.identifier
            }
            if lhs.key.pixelWidth != rhs.key.pixelWidth {
                return lhs.key.pixelWidth < rhs.key.pixelWidth
            }
            return lhs.key.pixelHeight < rhs.key.pixelHeight
        }?.key
    }

    private mutating func removeEntries(
        where shouldRemove: (AlbumThumbnailKey) -> Bool
    ) {
        for key in entries.keys.filter(shouldRemove) {
            totalCost -= entries.removeValue(forKey: key)!.update.data.count
        }
    }
}

actor AlbumThumbnailLoader {
    static let defaultCacheCostLimit = 48 * 1024 * 1024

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

    private struct PreheatState {
        let identifiers: [String]
        let targetPixelSize: CGSize
    }

    private enum PreheatOperation: Sendable {
        case start([String], CGSize)
        case stop([String], CGSize)
        case stopAll
    }

    private let adapter: any AlbumThumbnailPhotoKitAdapting
    private var requests: [AlbumThumbnailKey: ActiveRequest] = [:]
    private var cache: AlbumThumbnailCache
    private var cacheTargetPixelSize: CGSize?
    private var preheatState: PreheatState?
    private var preheatTail: Task<Void, Never>?
    private var preheatTailToken: UUID?

    init() {
        adapter = PhotoKitAlbumThumbnailAdapter()
        cache = AlbumThumbnailCache(costLimit: Self.defaultCacheCostLimit)
    }

    init(
        adapter: any AlbumThumbnailPhotoKitAdapting,
        cacheCostLimit: Int = defaultCacheCostLimit
    ) {
        self.adapter = adapter
        cache = AlbumThumbnailCache(costLimit: cacheCostLimit)
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        guard !Task.isCancelled else {
            return AsyncStream { $0.finish() }
        }
        guard let key = AlbumThumbnailKey(
            identifier: identifier,
            targetPixelSize: targetPixelSize
        ) else {
            return AsyncStream { $0.finish() }
        }
        adoptCacheTarget(key.targetPixelSize)

        let subscriberID = UUID()
        let (stream, continuation) = AsyncStream<AlbumThumbnailUpdate>.makeStream(
            bufferingPolicy: .bufferingNewest(2)
        )
        if let cachedUpdate = cache.value(for: key) {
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
        return cache.value(for: key)?.data
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async {
        guard let desired = preheatState(for: viewport) else {
            let old = preheatState
            preheatState = nil
            if let old {
                await enqueuePreheat([
                    .stop(old.identifiers, old.targetPixelSize)
                ])
            } else {
                await enqueuePreheat([])
            }
            return
        }

        adoptCacheTarget(desired.targetPixelSize)
        let old = preheatState
        preheatState = desired
        guard let old else {
            await enqueuePreheat([
                .start(desired.identifiers, desired.targetPixelSize)
            ])
            return
        }
        guard old.targetPixelSize == desired.targetPixelSize else {
            await enqueuePreheat([
                .stop(old.identifiers, old.targetPixelSize),
                .start(desired.identifiers, desired.targetPixelSize)
            ])
            return
        }

        let oldSet = Set(old.identifiers)
        let desiredSet = Set(desired.identifiers)
        let leaving = old.identifiers.filter { !desiredSet.contains($0) }
        let entering = desired.identifiers.filter { !oldSet.contains($0) }
        var operations: [PreheatOperation] = []
        if !leaving.isEmpty {
            operations.append(.stop(leaving, old.targetPixelSize))
        }
        if !entering.isEmpty {
            operations.append(.start(entering, desired.targetPixelSize))
        }
        await enqueuePreheat(operations)
    }

    func invalidate(_ identifiers: Set<String>) async {
        guard !identifiers.isEmpty else { return }
        cache.remove(identifiers: identifiers)

        let matchingKeys = requests.keys.filter {
            identifiers.contains($0.identifier)
        }
        var requestIDs: [Int32] = []
        for key in matchingKeys {
            guard let request = requests.removeValue(forKey: key) else { continue }
            request.eventContinuation.finish()
            request.subscribers.values.forEach { $0.finish() }
            if let requestID = request.requestID {
                requestIDs.append(requestID)
            }
        }

        var preheatOperations: [PreheatOperation] = []
        if let old = preheatState {
            let matching = old.identifiers.filter(identifiers.contains)
            if !matching.isEmpty {
                let remaining = old.identifiers.filter { !identifiers.contains($0) }
                preheatState = remaining.isEmpty
                    ? nil
                    : PreheatState(
                        identifiers: remaining,
                        targetPixelSize: old.targetPixelSize
                    )
                preheatOperations = [.stop(matching, old.targetPixelSize)]
            }
        }

        await enqueuePreheat(preheatOperations)
        for requestID in requestIDs {
            await adapter.cancelImageRequest(requestID)
        }
    }

    func handleMemoryWarning() async {
        cache.removeAll()
        preheatState = nil
        await enqueuePreheat([.stopAll])
    }

    func reset() async {
        let activeRequests = Array(requests.values)
        requests.removeAll()
        for request in activeRequests {
            request.eventContinuation.finish()
            request.subscribers.values.forEach { $0.finish() }
        }

        cache.removeAll()
        cacheTargetPixelSize = nil
        preheatState = nil

        await enqueuePreheat([.stopAll])
        for requestID in activeRequests.compactMap(\.requestID) {
            await adapter.cancelImageRequest(requestID)
        }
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
        if cacheTargetPixelSize == key.targetPixelSize {
            cache.insert(update, for: key)
        }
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

    private func adoptCacheTarget(_ targetPixelSize: CGSize) {
        guard cacheTargetPixelSize != targetPixelSize else { return }
        cacheTargetPixelSize = targetPixelSize
        cache.keepOnly(targetPixelSize: targetPixelSize)
    }

    private func preheatState(
        for viewport: AlbumThumbnailViewport?
    ) -> PreheatState? {
        guard
            let viewport,
            viewport.itemsPerViewport > 0,
            !viewport.visibleRange.isEmpty,
            viewport.visibleRange.lowerBound >= 0,
            viewport.visibleRange.upperBound <= viewport.orderedIdentifiers.count,
            let target = AlbumThumbnailKey(
                identifier: "_",
                targetPixelSize: viewport.targetPixelSize
            )
        else {
            return nil
        }

        let lowerBound = viewport.visibleRange.lowerBound > viewport.itemsPerViewport
            ? viewport.visibleRange.lowerBound - viewport.itemsPerViewport
            : 0
        let availableAfter = viewport.orderedIdentifiers.count
            - viewport.visibleRange.upperBound
        let upperBound = viewport.visibleRange.upperBound
            + min(viewport.itemsPerViewport, availableAfter)
        return PreheatState(
            identifiers: Array(viewport.orderedIdentifiers[lowerBound..<upperBound]),
            targetPixelSize: target.targetPixelSize
        )
    }

    private func enqueuePreheat(_ operations: [PreheatOperation]) async {
        guard !operations.isEmpty else {
            let pending = preheatTail
            await pending?.value
            return
        }
        let previous = preheatTail
        let adapter = adapter
        let token = UUID()
        let task = Task {
            await previous?.value
            for operation in operations {
                switch operation {
                case let .start(identifiers, targetPixelSize):
                    await adapter.startCachingImages(
                        identifiers: identifiers,
                        targetPixelSize: targetPixelSize
                    )
                case let .stop(identifiers, targetPixelSize):
                    await adapter.stopCachingImages(
                        identifiers: identifiers,
                        targetPixelSize: targetPixelSize
                    )
                case .stopAll:
                    await adapter.stopCachingImagesForAllAssets()
                }
            }
        }
        preheatTailToken = token
        preheatTail = task
        await task.value
        guard preheatTailToken == token else { return }
        preheatTail = nil
        preheatTailToken = nil
    }
}

extension AlbumThumbnailLoader: AlbumThumbnailLoading {}
