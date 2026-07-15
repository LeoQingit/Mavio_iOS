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
    func prepareForPortraitEntry() async
    func enterLandscape() async
    func leaveForPortrait() async
    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation)
}

@MainActor
protocol RecordingOrientationSystemAdapting: AnyObject {
    var isIdleTimerDisabled: Bool { get set }
    func setSupportedInterfaceOrientation(_ orientation: RecordingInterfaceOrientation)
    func requestGeometryUpdate(_ orientation: RecordingInterfaceOrientation) async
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

    func prepareForPortraitEntry() async {
        adapter.setSupportedInterfaceOrientation(.portrait)
        await adapter.requestGeometryUpdate(.portrait)
    }

    func enterLandscape() async {
        guard lockedLandscape == nil else { return }

        let landscape = recentLandscape ?? .landscapeRight
        lockedLandscape = landscape
        originalIdleTimerDisabled = adapter.isIdleTimerDisabled
        adapter.isIdleTimerDisabled = true
        adapter.setSupportedInterfaceOrientation(landscape.interfaceOrientation)
        await adapter.requestGeometryUpdate(landscape.interfaceOrientation)
    }

    func leaveForPortrait() async {
        adapter.setSupportedInterfaceOrientation(.portrait)
        await adapter.requestGeometryUpdate(.portrait)
        if let originalIdleTimerDisabled {
            adapter.isIdleTimerDisabled = originalIdleTimerDisabled
        }
        originalIdleTimerDisabled = nil
        lockedLandscape = nil
    }

    func recordRecentLandscape(_ orientation: RecordingLandscapeOrientation) {
        guard lockedLandscape == nil else { return }
        recentLandscape = orientation
    }
}

@MainActor
final class UIApplicationRecordingOrientationAdapter: RecordingOrientationSystemAdapting {
    var isIdleTimerDisabled: Bool {
        get { UIApplication.shared.isIdleTimerDisabled }
        set { UIApplication.shared.isIdleTimerDisabled = newValue }
    }

    func setSupportedInterfaceOrientation(_ orientation: RecordingInterfaceOrientation) {
        RecordingSupportedOrientationLock.mask = orientation.mask
        for window in windowScene?.windows ?? [] {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    func requestGeometryUpdate(_ orientation: RecordingInterfaceOrientation) async {
        guard let windowScene else { return }
        windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: orientation.mask))

        for _ in 0..<100 {
            guard windowScene.interfaceOrientation != orientation.interfaceOrientation else {
                return
            }
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private var windowScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }
}

private extension RecordingInterfaceOrientation {
    var interfaceOrientation: UIInterfaceOrientation {
        switch self {
        case .portrait: .portrait
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        }
    }
}
