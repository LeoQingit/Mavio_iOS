import Foundation
import Observation

enum HomeRoute: Hashable {
    case videoPicker
    case analysis(UUID)
    case clips(UUID)
    case credits
}

enum HomeSessionRoute {
    static func route(
        sessionID: UUID,
        state: AnalysisSessionState,
        hasClips: Bool
    ) -> HomeRoute {
        state == .completed && hasClips ? .clips(sessionID) : .analysis(sessionID)
    }
}

@MainActor
@Observable
final class HomeAnalysisFlow {
    var path: [HomeRoute] = []

    func showPicker() {
        path.append(.videoPicker)
    }

    func showCredits() {
        path.append(.credits)
    }

    func showAnalysis(_ id: UUID) {
        path = [.analysis(id)]
    }

    func showSession(
        _ id: UUID,
        state: AnalysisSessionState,
        hasClips: Bool
    ) {
        path = [HomeSessionRoute.route(sessionID: id, state: state, hasClips: hasClips)]
    }

    func showClips(_ id: UUID) {
        path = [.clips(id)]
    }

    @discardableResult
    func showClipsAfterCompletion(_ id: UUID) -> Bool {
        guard path == [.analysis(id)] else { return false }
        showClips(id)
        return true
    }

    func showHome() {
        path.removeAll()
    }
}
