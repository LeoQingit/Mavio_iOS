import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

@MainActor
final class AlbumVideoCellTests: XCTestCase {
    func testSelectionAndHitFramesAreInvariantInsideTheFixedCell() {
        XCTAssertEqual(
            AlbumVideoCellGeometry.cellFrame(side: 120),
            CGRect(x: 0, y: 0, width: 120, height: 120)
        )
        XCTAssertEqual(
            AlbumVideoCellGeometry.selectionFrame(side: 120),
            CGRect(x: 90, y: 6, width: 24, height: 24)
        )
        XCTAssertEqual(
            AlbumVideoCellGeometry.selectionFrame(side: 120).center,
            CGPoint(x: 102, y: 18)
        )
        XCTAssertEqual(AlbumVideoCellGeometry.cloudSize, 24)
        XCTAssertEqual(AlbumVideoCellGeometry.cloudInset, 4)
        XCTAssertEqual(AlbumVideoCellGeometry.durationHeight, 18)
        XCTAssertEqual(AlbumVideoCellGeometry.durationInset, 6)
    }

    func testInvalidSidesProduceFiniteNonnegativeCellFrames() {
        for side in [CGFloat.nan, .infinity, -.infinity, -1, 0] {
            let frame = AlbumVideoCellGeometry.cellFrame(side: side)
            XCTAssertTrue(frame.width.isFinite)
            XCTAssertTrue(frame.height.isFinite)
            XCTAssertGreaterThanOrEqual(frame.width, 0)
            XCTAssertGreaterThanOrEqual(frame.height, 0)
        }
    }

    func testBlackPortraitLandscapePreviewAndFinalAllRenderExactlySquare() throws {
        let fixtures: [Data?] = [
            nil,
            try imageData(size: CGSize(width: 40, height: 120), color: .red),
            try imageData(size: CGSize(width: 120, height: 40), color: .green),
            try imageData(size: CGSize(width: 60, height: 120), color: .blue),
            try imageData(size: CGSize(width: 120, height: 60), color: .yellow)
        ]

        for data in fixtures {
            let controller = UIHostingController(
                rootView: AlbumVideoCellContent(
                    side: 120,
                    image: data.flatMap(UIImage.init(data:)),
                    availability: .unknown,
                    duration: "1:05",
                    isSelected: true
                )
            )
            let measured = controller.sizeThatFits(
                in: CGSize(width: 1_000, height: 1_000)
            )
            XCTAssertEqual(measured, CGSize(width: 120, height: 120))
        }
    }

    func testTinyAndInvalidCellsClipEveryOverlayToTheirFixedBounds() {
        for side in [CGFloat(1), .nan, -1] {
            XCTAssertEqual(
                changedPixelsOutsideCell(side: side),
                0,
                "side=\(side) rendered an overlay outside its cell"
            )
        }
    }

    func testLoadStateRejectsOldKeyAndNeverDowngradesFinal() throws {
        let size = CGSize(width: 360, height: 360)
        let old = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "old", targetPixelSize: size)
        )
        let new = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "new", targetPixelSize: size)
        )
        var state = AlbumVideoCellLoadState()
        let previewImage = AlbumVideoCellPreparedImage(image: UIImage())
        let finalImage = AlbumVideoCellPreparedImage(image: UIImage())

        state.begin(old)
        state.apply(
            .init(data: Data([1]), quality: .preview),
            preparedImage: previewImage,
            for: old
        )
        state.apply(
            .init(data: Data([2]), quality: .final),
            preparedImage: finalImage,
            for: old
        )
        state.apply(
            .init(data: Data([9]), quality: .preview),
            preparedImage: previewImage,
            for: old
        )
        XCTAssertTrue(state.preparedImage?.image === finalImage.image)
        XCTAssertEqual(state.thumbnailQuality, .final)

        state.begin(new)
        state.apply(
            .init(data: Data([8]), quality: .final),
            preparedImage: previewImage,
            for: old
        )
        state.applyAvailability(.local, for: old)
        XCTAssertNil(state.preparedImage)
        XCTAssertNil(state.thumbnailQuality)
        XCTAssertEqual(state.availability, .unknown)

        state.apply(
            .init(data: Data([3]), quality: .preview),
            preparedImage: previewImage,
            for: new
        )
        state.applyAvailability(.networkRequired, for: new)
        XCTAssertTrue(state.preparedImage?.image === previewImage.image)
        XCTAssertEqual(state.thumbnailQuality, .preview)
        XCTAssertEqual(state.availability, .networkRequired)
    }

    func testBeginWithNilResetsAllDisplayState() throws {
        let key = try XCTUnwrap(
            AlbumThumbnailKey(
                identifier: "asset",
                targetPixelSize: CGSize(width: 360, height: 360)
            )
        )
        var state = AlbumVideoCellLoadState()
        let image = AlbumVideoCellPreparedImage(image: UIImage())
        state.begin(key)
        state.apply(
            .init(data: Data([1]), quality: .final),
            preparedImage: image,
            for: key
        )
        state.applyAvailability(.networkRequired, for: key)

        state.begin(nil)

        XCTAssertNil(state.activeKey)
        XCTAssertNil(state.preparedImage)
        XCTAssertNil(state.thumbnailQuality)
        XCTAssertEqual(state.availability, .unknown)
    }

    func testAlreadyCancelledOldLoadCannotReplaceActiveNewState() async throws {
        let size = CGSize(width: 360, height: 360)
        let old = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "old", targetPixelSize: size)
        )
        let replacement = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "new", targetPixelSize: size)
        )
        let task = Task { @MainActor in
            await Task.yield()
            var state = AlbumVideoCellLoadState()
            let replacementImage = AlbumVideoCellPreparedImage(image: UIImage())
            state.begin(replacement)
            state.apply(
                .init(data: Data([2]), quality: .final),
                preparedImage: replacementImage,
                for: replacement
            )

            let didBegin = state.beginIfTaskActive(old)

            XCTAssertFalse(didBegin)
            XCTAssertEqual(state.activeKey, replacement)
            XCTAssertEqual(state.thumbnailQuality, .final)
            XCTAssertTrue(state.preparedImage?.image === replacementImage.image)
        }
        task.cancel()

        await task.value
    }

    func testMountSchedulesThumbnailBeforeAvailabilityAndUnmountCancelsBoth() async throws {
        let events = AlbumCellEventRecorder()
        let loader = AlbumCellLoaderProbe(events: events)
        let service = AlbumCellServiceProbe(events: events)
        let hosted = host(
            AlbumVideoCell(
                video: PhotoLibraryVideo(id: "asset", creationDate: nil, duration: 65),
                side: 120,
                targetPixelSize: CGSize(width: 360, height: 360),
                isSelected: false,
                service: service,
                thumbnailLoader: loader,
                onSelect: {},
                onMount: { token, identifier in
                    events.record(.mount(token, identifier))
                },
                onUnmount: { token in events.record(.unmount(token)) }
            ),
            size: CGSize(width: 120, height: 120)
        )
        try await events.wait(for: .availability("asset"))

        let values = events.values
        let mount = try XCTUnwrap(values.compactMap(\.mountValue).first)
        let thumbnailIndex = try XCTUnwrap(values.firstIndex(of: .thumbnail("asset")))
        let availabilityIndex = try XCTUnwrap(values.firstIndex(of: .availability("asset")))
        XCTAssertEqual(mount.identifier, "asset")
        XCTAssertLessThan(thumbnailIndex, availabilityIndex)
        let sourceWriteCount = await service.sourceWriteCount
        XCTAssertEqual(sourceWriteCount, 0)

        teardown(hosted)
        try await events.wait(for: .unmount(mount.token))
        try await events.wait(for: .thumbnailCancelled("asset"))
        try await events.wait(for: .availabilityCancelled("asset"))
    }

    func testRekeyCancelsOldWorkAndStartsReplacementWithSameMountToken() async throws {
        let events = AlbumCellEventRecorder()
        let loader = AlbumCellLoaderProbe(events: events)
        let service = AlbumCellServiceProbe(events: events)
        let hosted = host(
            AlbumVideoCell(
                video: PhotoLibraryVideo(id: "old", creationDate: nil, duration: 10),
                side: 120,
                targetPixelSize: CGSize(width: 360, height: 360),
                isSelected: false,
                service: service,
                thumbnailLoader: loader,
                onSelect: {},
                onMount: { token, identifier in
                    events.record(.mount(token, identifier))
                },
                onUnmount: { token in events.record(.unmount(token)) }
            ),
            size: CGSize(width: 120, height: 120)
        )
        try await events.wait(for: .availability("old"))
        let oldMount = try XCTUnwrap(events.values.compactMap(\.mountValue).first)

        hosted.controller.rootView = AlbumVideoCell(
            video: PhotoLibraryVideo(id: "new", creationDate: nil, duration: 10),
            side: 120,
            targetPixelSize: CGSize(width: 360, height: 360),
            isSelected: false,
            service: service,
            thumbnailLoader: loader,
            onSelect: {},
            onMount: { token, identifier in
                events.record(.mount(token, identifier))
            },
            onUnmount: { token in events.record(.unmount(token)) }
        )

        try await events.wait(for: .unmount(oldMount.token))
        try await events.wait(for: .mount(oldMount.token, "new"))
        try await events.wait(for: .thumbnailCancelled("old"))
        try await events.wait(for: .availabilityCancelled("old"))
        try await events.wait(for: .thumbnail("new"))
        try await events.wait(for: .availability("new"))
        let sourceWriteCount = await service.sourceWriteCount
        XCTAssertEqual(sourceWriteCount, 0)

        teardown(hosted)
        try await events.wait(for: .thumbnailCancelled("new"))
        try await events.wait(for: .availabilityCancelled("new"))
    }

    func testDisplayProjectionHidesOldStateSynchronouslyForAReplacementKey() throws {
        let size = CGSize(width: 360, height: 360)
        let old = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "old", targetPixelSize: size)
        )
        let replacement = try XCTUnwrap(
            AlbumThumbnailKey(identifier: "new", targetPixelSize: size)
        )
        var state = AlbumVideoCellLoadState()
        let oldImage = AlbumVideoCellPreparedImage(image: UIImage())
        state.begin(old)
        state.apply(
            .init(data: Data([1]), quality: .final),
            preparedImage: oldImage,
            for: old
        )
        state.applyAvailability(.networkRequired, for: old)
        XCTAssertTrue(state.display(for: old).image === oldImage.image)

        let displayed = state.display(for: replacement)

        XCTAssertNil(displayed.image)
        XCTAssertEqual(displayed.availability, .unknown)
    }

    func testAcceptedUpdatesPrepareOffMainOnceAndRecomputesReuseTheImage() async throws {
        let events = AlbumCellEventRecorder()
        let loader = AlbumCellLoaderProbe(events: events)
        let service = AlbumCellServiceProbe(events: events)
        let decoder = AlbumVideoCellImageDecoder { data in
            events.record(.decoded(data.last ?? 0, Thread.isMainThread))
            return UIImage(data: data)
        }
        func cell(isSelected: Bool) -> AlbumVideoCell {
            AlbumVideoCell(
                video: PhotoLibraryVideo(
                    id: "asset",
                    creationDate: nil,
                    duration: 10
                ),
                side: 120,
                targetPixelSize: CGSize(width: 360, height: 360),
                isSelected: isSelected,
                service: service,
                thumbnailLoader: loader,
                imageDecoder: decoder,
                onSelect: {},
                onMount: { _, _ in },
                onUnmount: { _ in }
            )
        }
        let hosted = host(cell(isSelected: false), size: CGSize(width: 120, height: 120))
        try await events.wait(for: .thumbnail("asset"))
        let preview = try imageData(
            size: CGSize(width: 40, height: 120),
            color: .red
        )
        let final = try imageData(
            size: CGSize(width: 120, height: 40),
            color: .green
        )

        await loader.yield(
            .init(data: preview + Data([1]), quality: .preview),
            for: "asset"
        )
        try await events.wait(for: .decoded(1, false))
        XCTAssertEqual(events.values.decodeCount, 1)

        hosted.controller.rootView = cell(isSelected: true)
        hosted.window.layoutIfNeeded()
        hosted.controller.view.layoutIfNeeded()
        XCTAssertEqual(events.values.decodeCount, 1)

        await loader.yield(
            .init(data: final + Data([2]), quality: .final),
            for: "asset"
        )
        try await events.wait(for: .decoded(2, false))
        XCTAssertEqual(events.values.decodeCount, 2)

        teardown(hosted)
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

private func imageData(size: CGSize, color: UIColor) throws -> Data {
    UIGraphicsBeginImageContextWithOptions(size, true, 1)
    defer { UIGraphicsEndImageContext() }
    color.setFill()
    UIRectFill(CGRect(origin: .zero, size: size))
    let image = try XCTUnwrap(UIGraphicsGetImageFromCurrentImageContext())
    return try XCTUnwrap(image.pngData())
}

@MainActor
private func changedPixelsOutsideCell(side: CGFloat) -> Int {
    let canvasSide = 80
    let origin = CGPoint(x: 40, y: 40)
    let root = ZStack(alignment: .topLeading) {
        Color(uiColor: .magenta)
        AlbumVideoCellContent(
            side: side,
            image: nil,
            availability: .networkRequired,
            duration: "99:59",
            isSelected: false
        )
        .offset(x: origin.x, y: origin.y)
    }
    .frame(width: CGFloat(canvasSide), height: CGFloat(canvasSide))
    let size = CGSize(width: canvasSide, height: canvasSide)
    let pixels = renderedPixels(root, size: size)
    let fixedWidth = AlbumVideoCellGeometry.cellFrame(side: side).width
    let baseline = renderedPixels(
        ZStack(alignment: .topLeading) {
            Color(uiColor: .magenta)
            Color.black
                .frame(width: fixedWidth, height: fixedWidth)
                .offset(x: origin.x, y: origin.y)
        }
        .frame(width: CGFloat(canvasSide), height: CGFloat(canvasSide)),
        size: size
    )

    let fixedSide = Int(fixedWidth.rounded(.up))
    return (0 ..< canvasSide).reduce(into: 0) { count, y in
        for x in 0 ..< canvasSide {
            let isInsideCell = x >= Int(origin.x)
                && x < Int(origin.x) + fixedSide
                && y >= Int(origin.y)
                && y < Int(origin.y) + fixedSide
            guard !isInsideCell else { continue }
            let offset = (y * canvasSide + x) * 4
            let changed = (0 ..< 4).contains { channel in
                abs(Int(pixels[offset + channel]) - Int(baseline[offset + channel])) > 2
            }
            if changed { count += 1 }
        }
    }
}

@MainActor
private func renderedPixels<Content: View>(
    _ content: Content,
    size: CGSize
) -> [UInt8] {
    let width = Int(size.width)
    let height = Int(size.height)
    let hosted = host(content, size: size)
    defer { teardown(hosted) }
    hosted.window.layoutIfNeeded()
    hosted.controller.view.layoutIfNeeded()

    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    pixels.withUnsafeMutableBytes { storage in
        let context = CGContext(
            data: storage.baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        )!
        UIGraphicsPushContext(context)
        hosted.controller.view.drawHierarchy(
            in: hosted.controller.view.bounds,
            afterScreenUpdates: true
        )
        UIGraphicsPopContext()
    }
    return pixels
}

private enum AlbumCellEvent: Equatable, Sendable {
    case mount(UUID, String)
    case thumbnail(String)
    case availability(String)
    case unmount(UUID)
    case thumbnailCancelled(String)
    case availabilityCancelled(String)
    case decoded(UInt8, Bool)

    var mountValue: (token: UUID, identifier: String)? {
        guard case let .mount(token, identifier) = self else { return nil }
        return (token, identifier)
    }
}

private extension Array where Element == AlbumCellEvent {
    var decodeCount: Int {
        count { event in
            guard case .decoded = event else { return false }
            return true
        }
    }
}

private enum AlbumCellWaitError: Error {
    case timedOut(AlbumCellEvent)
}

private final class AlbumCellEventRecorder: @unchecked Sendable {
    private struct Waiter {
        let event: AlbumCellEvent
        let continuation: CheckedContinuation<Void, Error>
    }

    private let lock = NSLock()
    private var storage: [AlbumCellEvent] = []
    private var waiters: [UUID: Waiter] = [:]

    var values: [AlbumCellEvent] {
        lock.withLock { storage }
    }

    func record(_ event: AlbumCellEvent) {
        let ready: [CheckedContinuation<Void, Error>] = lock.withLock {
            storage.append(event)
            let ids = waiters.compactMap { id, waiter in
                waiter.event == event ? id : nil
            }
            return ids.compactMap { waiters.removeValue(forKey: $0)?.continuation }
        }
        ready.forEach { $0.resume() }
    }

    func wait(for event: AlbumCellEvent) async throws {
        if lock.withLock({ storage.contains(event) }) { return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let shouldResume = lock.withLock {
                    if storage.contains(event) {
                        return true
                    }
                    waiters[id] = Waiter(event: event, continuation: continuation)
                    return false
                }
                if shouldResume {
                    continuation.resume()
                } else {
                    Task { [weak self] in
                        try? await Task.sleep(for: .seconds(3))
                        self?.failWaiter(id: id, event: event)
                    }
                }
            }
        } onCancel: {
            self.cancelWaiter(id: id)
        }
    }

    private func failWaiter(id: UUID, event: AlbumCellEvent) {
        let continuation = lock.withLock {
            waiters.removeValue(forKey: id)?.continuation
        }
        continuation?.resume(throwing: AlbumCellWaitError.timedOut(event))
    }

    private func cancelWaiter(id: UUID) {
        let continuation = lock.withLock {
            waiters.removeValue(forKey: id)?.continuation
        }
        continuation?.resume(throwing: CancellationError())
    }
}

private actor AlbumCellLoaderProbe: AlbumThumbnailLoading {
    private let events: AlbumCellEventRecorder
    private var continuations: [
        String: AsyncStream<AlbumThumbnailUpdate>.Continuation
    ] = [:]

    init(events: AlbumCellEventRecorder) {
        self.events = events
    }

    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> AsyncStream<AlbumThumbnailUpdate> {
        events.record(.thumbnail(identifier))
        let pair = AsyncStream.makeStream(of: AlbumThumbnailUpdate.self)
        pair.continuation.onTermination = { [events] _ in
            events.record(.thumbnailCancelled(identifier))
        }
        continuations[identifier] = pair.continuation
        return pair.stream
    }

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) {}

    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) -> Data? {
        nil
    }

    func invalidate(_ identifiers: Set<String>) {}
    func handleMemoryWarning() {}

    func reset() {
        let active = continuations.values
        continuations.removeAll()
        active.forEach { $0.finish() }
    }

    func yield(_ update: AlbumThumbnailUpdate, for identifier: String) {
        continuations[identifier]?.yield(update)
    }

}

private actor AlbumCellServiceProbe: PhotoLibraryVideoServing {
    private let events: AlbumCellEventRecorder
    private(set) var sourceWriteCount = 0

    init(events: AlbumCellEventRecorder) {
        self.events = events
    }

    func authorization() -> PhotoLibraryAuthorization { .authorized }
    func requestAuthorization() -> PhotoLibraryAuthorization { .authorized }
    func videos() throws -> [PhotoLibraryVideo] { [] }

    func availability(identifier: String) async -> PhotoLibraryAvailability {
        events.record(.availability(identifier))
        return await withTaskCancellationHandler {
            do {
                try await Task.sleep(for: .seconds(3_600))
            } catch {}
            return .unknown
        } onCancel: { [events] in
            events.record(.availabilityCancelled(identifier))
        }
    }

    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }

    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws {
        sourceWriteCount += 1
    }
}

@MainActor
private func host<Content: View>(
    _ content: Content,
    size: CGSize
) -> (controller: UIHostingController<Content>, window: UIWindow) {
    let controller = UIHostingController(rootView: content)
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.rootViewController = controller
    window.makeKeyAndVisible()
    controller.view.frame = window.bounds
    window.layoutIfNeeded()
    controller.view.layoutIfNeeded()
    return (controller, window)
}

@MainActor
private func teardown<Content: View>(
    _ hosted: (controller: UIHostingController<Content>, window: UIWindow)
) {
    hosted.window.isHidden = true
    hosted.window.rootViewController = nil
}
