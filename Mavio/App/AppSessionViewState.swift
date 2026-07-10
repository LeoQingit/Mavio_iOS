import Foundation

@MainActor
final class AppSessionViewState: ObservableObject {
    enum DisplayState: Equatable {
        case loading
        case loginRequired
        case networkWiring
    }

    @Published private(set) var displayState: DisplayState = .loading

    var loginRequired: Bool {
        displayState == .loginRequired
    }

    var showsNetworkWiring: Bool {
        displayState == .networkWiring
    }

    private var observer: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private let notificationCenter: NotificationCenter

    init(notificationCenter: NotificationCenter = .default, userCore: UserCore = .shared) {
        self.notificationCenter = notificationCenter
        observer = notificationCenter.addObserver(
            forName: UserCore.loginRequiredNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let required = notification.userInfo?[UserCore.loginRequiredNotificationValueKey] as? Bool
            Task { @MainActor in
                self?.applyLoginRequired(required == true)
            }
        }
        loadTask = Task { @MainActor [weak self] in
            let required = await userCore.loginRequired()
            self?.applyInitialLoginRequired(required)
        }
    }

    deinit {
        if let observer {
            notificationCenter.removeObserver(observer)
        }
        loadTask?.cancel()
    }

    func waitForInitialLoginRequiredLoadForTesting() async {
        await loadTask?.value
    }

    private func applyLoginRequired(_ required: Bool) {
        displayState = required ? .loginRequired : .networkWiring
    }

    private func applyInitialLoginRequired(_ required: Bool) {
        guard displayState == .loading else {
            return
        }
        applyLoginRequired(required)
    }
}
