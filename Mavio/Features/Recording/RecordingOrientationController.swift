import UIKit

enum RecordingInterfaceOrientation: Equatable, Sendable {
    case portrait
    case landscapeLeft
    case landscapeRight

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .portrait: .portrait
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        }
    }
}

enum RecordingGeometryUpdateError: Error, Equatable, Sendable {
    case windowSceneUnavailable
    case requestFailed
    case timedOut(
        expected: RecordingInterfaceOrientation,
        actual: RecordingInterfaceOrientation?
    )
}

enum RecordingLandscapeOrientation: Equatable, Sendable {
    case landscapeLeft
    case landscapeRight

    init?(deviceOrientation: UIDeviceOrientation) {
        switch deviceOrientation {
        case .landscapeLeft:
            self = .landscapeRight
        case .landscapeRight:
            self = .landscapeLeft
        default:
            return nil
        }
    }

    var interfaceOrientation: RecordingInterfaceOrientation {
        switch self {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        }
    }
}

@MainActor
protocol RecordingOrientationControlling: AnyObject {
    var lockedLandscape: RecordingLandscapeOrientation? { get }
    func prepareForPortraitEntry() async throws
    func enterLandscape() async throws
    func releaseIdleTimer()
    func leaveForPortrait() async
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation)
}

extension RecordingOrientationControlling {
    var lockedLandscape: RecordingLandscapeOrientation? { nil }
    func releaseIdleTimer() {}
}

@MainActor
protocol RecordingOrientationSystemAdapting: AnyObject {
    var isIdleTimerDisabled: Bool { get set }
    func setSupportedInterfaceOrientation(_ orientation: RecordingInterfaceOrientation)
    func requestGeometryUpdate(_ orientation: RecordingInterfaceOrientation) async throws
}

@MainActor
enum RecordingSupportedOrientationLock {
    static var mask: UIInterfaceOrientationMask? = .portrait
}

@MainActor
final class RecordingOrientationController: RecordingOrientationControlling {
    private let adapter: any RecordingOrientationSystemAdapting
    private var recentLandscape: RecordingLandscapeOrientation?
    private var originalIdleTimerDisabled: Bool?

    private(set) var lockedLandscape: RecordingLandscapeOrientation?

    init(adapter: any RecordingOrientationSystemAdapting) {
        self.adapter = adapter
    }

    convenience init() {
        self.init(adapter: UIApplicationRecordingOrientationAdapter())
    }

    func prepareForPortraitEntry() async throws {
        adapter.setSupportedInterfaceOrientation(.portrait)
        try await adapter.requestGeometryUpdate(.portrait)
    }

    func enterLandscape() async throws {
        guard lockedLandscape == nil else { return }

        let landscape = recentLandscape ?? .landscapeRight
        lockedLandscape = landscape
        originalIdleTimerDisabled = adapter.isIdleTimerDisabled
        adapter.isIdleTimerDisabled = true
        adapter.setSupportedInterfaceOrientation(landscape.interfaceOrientation)
        try await adapter.requestGeometryUpdate(landscape.interfaceOrientation)
    }

    func leaveForPortrait() async {
        adapter.setSupportedInterfaceOrientation(.portrait)
        releaseIdleTimer()
        lockedLandscape = nil
        try? await adapter.requestGeometryUpdate(.portrait)
    }

    func releaseIdleTimer() {
        guard let originalIdleTimerDisabled else { return }
        adapter.isIdleTimerDisabled = originalIdleTimerDisabled
        self.originalIdleTimerDisabled = nil
    }

    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        guard lockedLandscape == nil else { return }
        recentLandscape = orientation
    }
}

@MainActor
final class UIApplicationRecordingOrientationAdapter: RecordingOrientationSystemAdapting {
    typealias WindowSceneProvider = @MainActor () -> UIWindowScene?

    private let windowSceneProvider: WindowSceneProvider

    init(windowSceneProvider: @escaping WindowSceneProvider = {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }) {
        self.windowSceneProvider = windowSceneProvider
    }

    var isIdleTimerDisabled: Bool {
        get { UIApplication.shared.isIdleTimerDisabled }
        set { UIApplication.shared.isIdleTimerDisabled = newValue }
    }

    func setSupportedInterfaceOrientation(_ orientation: RecordingInterfaceOrientation) {
        RecordingSupportedOrientationLock.mask = orientation.mask
        for window in windowSceneProvider()?.windows ?? [] {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    func requestGeometryUpdate(_ orientation: RecordingInterfaceOrientation) async throws {
        guard let windowScene = windowSceneProvider() else {
            throw RecordingGeometryUpdateError.windowSceneUnavailable
        }

        let requestState = RecordingGeometryRequestState()
        windowScene.requestGeometryUpdate(
            .iOS(interfaceOrientations: orientation.mask),
            errorHandler: { _ in requestState.recordFailure() }
        )

        for _ in 0..<100 {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(10))
            if requestState.didFail {
                throw RecordingGeometryUpdateError.requestFailed
            }
            guard windowScene.interfaceOrientation != orientation.interfaceOrientation else {
                return
            }
        }

        if requestState.didFail {
            throw RecordingGeometryUpdateError.requestFailed
        }
        throw RecordingGeometryUpdateError.timedOut(
            expected: orientation,
            actual: RecordingInterfaceOrientation(windowScene.interfaceOrientation)
        )
    }
}

private final class RecordingGeometryRequestState: @unchecked Sendable {
    private let lock = NSLock()
    private var failed = false

    var didFail: Bool {
        lock.lock()
        defer { lock.unlock() }
        return failed
    }

    func recordFailure() {
        lock.lock()
        failed = true
        lock.unlock()
    }
}

private extension RecordingInterfaceOrientation {
    init?(_ orientation: UIInterfaceOrientation) {
        switch orientation {
        case .portrait:
            self = .portrait
        case .landscapeLeft:
            self = .landscapeLeft
        case .landscapeRight:
            self = .landscapeRight
        default:
            return nil
        }
    }

    var interfaceOrientation: UIInterfaceOrientation {
        switch self {
        case .portrait: .portrait
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        }
    }
}
