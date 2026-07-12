import Foundation
import Observation

enum HomeRoute: Hashable {
    case videoPicker
    case analysis(UUID)
    case clips(UUID)
}

@MainActor
@Observable
final class HomeAnalysisFlow {
    var path: [HomeRoute] = []

    func showPicker() {
        path.append(.videoPicker)
    }

    func showAnalysis(_ id: UUID) {
        path = [.analysis(id)]
    }

    func showClips(_ id: UUID) {
        path = [.clips(id)]
    }

    func showHome() {
        path.removeAll()
    }
}
