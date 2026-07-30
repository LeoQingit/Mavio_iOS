enum AnalysisProgressPresentation {
    struct Counts: Equatable {
        let hits: Int
        let clips: Int
    }

    enum StageState: Hashable {
        case completed, loading, failed, inactive
    }

    static func status(
        state: AnalysisSessionState,
        phase: AnalysisPhase,
        failure: AnalysisFailureKind?
    ) -> String {
        switch state {
        case .completed:
            return "complete"
        case .failed:
            switch failure ?? inferredFailure(for: phase) {
            case .download: return "download failed"
            case .preparing: return "preparing failed"
            case .analysis: return "analysis failed"
            }
        case .active, .paused:
            return phase == .downloadingSource ? "downloading" : "analyzing"
        }
    }

    static func percent(_ fraction: Double) -> Int {
        Int((min(max(fraction, 0), 1) * 100).rounded(.down))
    }

    static func reliableCounts(phase: AnalysisPhase, hits: Int, clips: Int) -> Counts {
        switch phase {
        case .downloadingSource, .preparingVideo, .detectingBallHits:
            return .init(hits: 0, clips: 0)
        case .creatingClips:
            return .init(hits: hits, clips: 0)
        case .generatingSummary, .finalizingResults:
            return .init(hits: hits, clips: clips)
        }
    }

    static func stageStates(
        state: AnalysisSessionState,
        phase: AnalysisPhase
    ) -> [StageState] {
        guard state != .completed else {
            return Array(repeating: .completed, count: 5)
        }

        let currentIndex = stageIndex(for: phase)
        return (0..<5).map { index in
            if index < currentIndex { return .completed }
            if index > currentIndex { return .inactive }
            return state == .failed ? .failed : .loading
        }
    }

    static func requiresPhotosPermissionForRetry(
        sourceAvailability: AnalysisSourceAvailability,
        authorization: PhotoLibraryAuthorization
    ) -> Bool {
        sourceAvailability == .photoAsset && authorization == .denied
    }

    private static func inferredFailure(for phase: AnalysisPhase) -> AnalysisFailureKind {
        switch phase {
        case .downloadingSource: return .download
        case .preparingVideo: return .preparing
        case .detectingBallHits, .creatingClips, .generatingSummary, .finalizingResults:
            return .analysis
        }
    }

    private static func stageIndex(for phase: AnalysisPhase) -> Int {
        switch phase {
        case .downloadingSource, .preparingVideo: return 0
        case .detectingBallHits: return 1
        case .creatingClips: return 2
        case .generatingSummary: return 3
        case .finalizingResults: return 4
        }
    }
}
