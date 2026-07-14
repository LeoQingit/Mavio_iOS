import AVFoundation
import Foundation
import MavioVideoClipper
import Observation

private final class AnalysisProgressInput: @unchecked Sendable {
    private let lock = NSLock()
    private let continuation: AsyncStream<TennisVideoAnalysisProgress>.Continuation
    private var isOpen = true

    init(continuation: AsyncStream<TennisVideoAnalysisProgress>.Continuation) {
        self.continuation = continuation
    }

    func enqueue(_ progress: TennisVideoAnalysisProgress) {
        lock.lock()
        defer { lock.unlock() }
        guard isOpen else { return }
        continuation.yield(progress)
    }

    func close() {
        lock.lock()
        guard isOpen else {
            lock.unlock()
            return
        }
        isOpen = false
        lock.unlock()
        continuation.finish()
    }
}

private final class OrderedAnalysisProgressPipeline: @unchecked Sendable {
    private let input: AnalysisProgressInput
    private let consumer: Task<Void, any Error>

    init(
        apply: @escaping @Sendable (TennisVideoAnalysisProgress) async throws -> Void
    ) {
        let pair = AsyncStream<TennisVideoAnalysisProgress>.makeStream()
        let input = AnalysisProgressInput(continuation: pair.continuation)
        self.input = input
        consumer = Task.detached {
            do {
                for await progress in pair.stream {
                    try await apply(progress)
                }
            } catch {
                input.close()
                throw error
            }
        }
    }

    func enqueue(_ progress: TennisVideoAnalysisProgress) {
        input.enqueue(progress)
    }

    func closeAndDrain() async throws {
        input.close()
        try await consumer.value
    }

    func cancelAndDrain() async {
        input.close()
        consumer.cancel()
        _ = await consumer.result
    }
}

private actor PreparationProgressFailure {
    private var error: (any Error)?

    func record(_ error: any Error) {
        if self.error == nil { self.error = error }
    }

    func recordedError() -> (any Error)? {
        error
    }
}

private actor AnalysisCommitGate {
    private var accepting = true
    private var claimed = false
    private var operation: Task<Void, any Error>?

    func submit(
        _ body: @escaping @Sendable () async throws -> Void
    ) async throws {
        guard accepting, !claimed else { return }
        accepting = false
        claimed = true
        let operation = Task { try await body() }
        self.operation = operation
        try await operation.value
    }

    func requireCommitted() async throws {
        guard claimed, let operation else {
            accepting = false
            throw AnalysisSessionCoordinatorError.missingAnalysisCommit
        }
        try await operation.value
    }

    func resolveClaimed() async throws -> Bool {
        guard claimed, let operation else {
            accepting = false
            return false
        }
        try await operation.value
        return true
    }
}

private enum AnalysisSessionPersistenceError: Error, Equatable {
    case candidateRestored
}

enum AnalysisSessionCoordinatorError: Error, LocalizedError, Equatable {
    case missingUser
    case staleUser
    case insufficientStorage
    case missingAnalysisCommit

    var errorDescription: String? {
        switch self {
        case .missingUser: "A signed-in user is required."
        case .staleUser: "The signed-in account changed before analysis completed."
        case .insufficientStorage: "There is not enough storage to prepare this video."
        case .missingAnalysisCommit: "Analysis finished without committing a result."
        }
    }
}

enum SessionLeaveDestination: Sendable {
    case home
}

@MainActor
@Observable
final class AnalysisSessionCoordinator {
    struct AnalysisCallbacks: Sendable {
        let progress: TennisVideoAnalysisProgressHandler
        let commit: TennisVideoAnalysisCommitHandler
    }

    typealias AnalysisRunner = @Sendable (
        URL,
        URL,
        URL,
        AnalysisCallbacks
    ) async throws -> Void

    typealias ThumbnailDataPreparation = @Sendable (Data?) async -> Data?
    typealias PersistencePreparation = @Sendable (
        AnalysisSession,
        AnalysisSession
    ) async -> Void

    private struct AnalysisTaskHandle {
        let token: UUID
        let task: Task<Void, Never>
    }

    private(set) var sessions: [AnalysisSession] = []
    private(set) var pathsBySessionID: [UUID: AnalysisSessionPaths] = [:]
    private(set) var completedSessionID: UUID?

    @ObservationIgnored private let store: AnalysisSessionStore
    @ObservationIgnored private let userCore: UserCore
    @ObservationIgnored private let sourcePreparationService: VideoSourcePreparationService
    @ObservationIgnored private let thumbnailDataPreparation: ThumbnailDataPreparation
    @ObservationIgnored private let persistencePreparation: PersistencePreparation
    @ObservationIgnored private let analysisRunner: AnalysisRunner
    @ObservationIgnored private var analysisTasks: [UUID: AnalysisTaskHandle] = [:]
    @ObservationIgnored private var thumbnailTasks: [UUID: Task<Void, Never>] = [:]

    init(
        store: AnalysisSessionStore = AnalysisSessionStore(),
        userCore: UserCore = .shared,
        sourcePreparationService: VideoSourcePreparationService = VideoSourcePreparationService(
            source: PhotoLibraryVideoService(),
            validator: AVFoundationVideoValidator()
        ),
        thumbnailDataPreparation: @escaping ThumbnailDataPreparation = { $0 },
        persistencePreparation: @escaping PersistencePreparation = { _, _ in },
        analysisRunner: @escaping AnalysisRunner = { source, checkpoint, artifacts, callbacks in
            _ = try await TennisVideoAnalyzer().analyze(
                sourceURL: source,
                checkpointURL: checkpoint,
                artifactDirectoryURL: artifacts,
                progress: callbacks.progress,
                commitResult: callbacks.commit
            )
        }
    ) {
        self.store = store
        self.userCore = userCore
        self.sourcePreparationService = sourcePreparationService
        self.thumbnailDataPreparation = thumbnailDataPreparation
        self.persistencePreparation = persistencePreparation
        self.analysisRunner = analysisRunner
    }

    func reload() async {
        guard let identity = await userCore.currentIdentity() else {
            sessions = []
            pathsBySessionID = [:]
            return
        }

        do {
            let loaded = try await store.list(ownerUserID: identity.userID)
            var paths: [UUID: AnalysisSessionPaths] = [:]
            for session in loaded {
                let sessionPaths = try await store.paths(
                    id: session.id,
                    ownerUserID: identity.userID
                )
                paths[session.id] = sessionPaths
                try? StagedDerivedMediaDeletion.recover(
                    session: session,
                    paths: sessionPaths
                )
            }
            guard await userCore.currentIdentity() == identity else { return }
            sessions = loaded
            pathsBySessionID = paths
        } catch {
            guard await userCore.currentIdentity() == identity else { return }
            sessions = []
            pathsBySessionID = [:]
        }
    }

    func createSession(from importedURL: URL, captureDate: Date?) async throws -> UUID {
        defer { try? FileManager.default.removeItem(at: importedURL) }
        guard let identity = await userCore.currentIdentity() else {
            throw AnalysisSessionCoordinatorError.missingUser
        }

        let fileValues = try importedURL.resourceValues(forKeys: [
            .fileSizeKey,
            .contentModificationDateKey,
            .volumeAvailableCapacityForImportantUsageKey
        ])
        let byteCount = Int64(fileValues.fileSize ?? 0)
        if let available = fileValues.volumeAvailableCapacityForImportantUsage,
           available < byteCount {
            throw AnalysisSessionCoordinatorError.insufficientStorage
        }

        let asset = AVURLAsset(url: importedURL)
        let duration = try await asset.load(.duration)
        guard await userCore.currentIdentity() == identity else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        let id = UUID()
        let fileExtension = importedURL.pathExtension.isEmpty ? "mov" : importedURL.pathExtension
        let sourceFileName = "source.\(fileExtension)"
        let thumbnailFileName = "session.png"
        let date = captureDate ?? Date()
        let session = AnalysisSession(
            id: id,
            ownerUserID: identity.userID,
            title: Self.sessionTitle(for: date),
            createdAt: date,
            sourceFileName: sourceFileName,
            cardThumbnailFileName: thumbnailFileName,
            sourceByteCount: byteCount,
            sourceModificationDate: fileValues.contentModificationDate ?? date,
            originalDuration: PersistedMediaTime(duration),
            analysisOptionsVersion: TennisVideoAnalysisOptions.currentVersion,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: TennisVideoAnalysisStage.preparingVideo.title,
            stageFraction: 0,
            overallFraction: 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )

        do {
            let paths = try await store.create(session, sourceURL: importedURL)
            try await AnalysisSessionThumbnailGenerator().generate(
                sourceURL: paths.source,
                destinationURL: paths.thumbnails.appendingPathComponent(thumbnailFileName)
            )
            guard await userCore.currentIdentity() == identity else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            sessions.insert(session, at: 0)
            pathsBySessionID[id] = paths
            return id
        } catch {
            try? await store.delete(id: id, ownerUserID: identity.userID)
            throw error
        }
    }

    func createProvisionalSession(
        asset: PhotoLibraryVideo,
        thumbnailData: Data?
    ) async throws -> UUID {
        guard let identity = await userCore.currentIdentity() else {
            throw AnalysisSessionCoordinatorError.missingUser
        }

        let id = UUID()
        let date = asset.creationDate ?? Date()
        let thumbnailFileName = "session.png"
        let session = AnalysisSession(
            id: id,
            ownerUserID: identity.userID,
            title: Self.sessionTitle(for: date),
            createdAt: date,
            sourceFileName: "source.mov",
            cardThumbnailFileName: thumbnailFileName,
            sourceByteCount: 0,
            sourceModificationDate: date,
            originalDuration: PersistedMediaTime(
                CMTime(seconds: asset.duration, preferredTimescale: 600)
            ),
            analysisOptionsVersion: TennisVideoAnalysisOptions.currentVersion,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .photoAsset,
            sourceAssetIdentifier: asset.id,
            stageName: TennisVideoAnalysisStage.preparingVideo.title,
            stageFraction: 0,
            overallFraction: 0,
            detectedHitCount: 0,
            detectedClipCount: 0,
            hits: [],
            clips: [],
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: 0
        )

        let paths: AnalysisSessionPaths
        do {
            paths = try await store.createProvisional(session)
            guard await userCore.currentIdentity() == identity else {
                try? await store.delete(id: id, ownerUserID: identity.userID)
                throw AnalysisSessionCoordinatorError.staleUser
            }
        } catch {
            try? await store.delete(id: id, ownerUserID: identity.userID)
            throw error
        }

        sessions.insert(session, at: 0)
        pathsBySessionID[id] = paths
        let prepareThumbnail = thumbnailDataPreparation
        let thumbnailTask = Task { [weak self] in
            let preparedData = await prepareThumbnail(thumbnailData)
            guard let self else { return }
            defer { self.thumbnailTasks[id] = nil }
            guard let preparedData,
                  await self.userCore.currentIdentity() == identity,
                  let current = self.session(id: id),
                  current.ownerUserID == identity.userID else { return }
            let destination = paths.thumbnails.appendingPathComponent(thumbnailFileName)
            try? preparedData.write(to: destination, options: .atomic)
        }
        thumbnailTasks[id] = thumbnailTask
        return id
    }

    func startAnalysis(sessionID: UUID) {
        guard analysisTasks[sessionID] == nil else { return }
        let token = UUID()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.runSession(sessionID: sessionID, taskToken: token)
        }
        analysisTasks[sessionID] = AnalysisTaskHandle(token: token, task: task)
    }

    func resumeAnalysis(sessionID: UUID) {
        startAnalysis(sessionID: sessionID)
    }

    func enterSession(_ id: UUID) {
        startAnalysis(sessionID: id)
    }

    func retrySession(_ id: UUID) {
        startAnalysis(sessionID: id)
    }

    func waitForThumbnailPersistence(sessionID: UUID) async {
        guard let task = thumbnailTasks[sessionID] else { return }
        await task.value
        thumbnailTasks[sessionID] = nil
    }

    func waitForAnalysisWorker(sessionID: UUID) async {
        await analysisTasks[sessionID]?.task.value
    }

    func analysisTaskToken(sessionID: UUID) -> UUID? {
        analysisTasks[sessionID]?.token
    }

#if DEBUG
    func replaceAnalysisWorkerForTesting(
        sessionID: UUID,
        operation: @escaping @Sendable () async -> Void
    ) -> (token: UUID, previousTask: Task<Void, Never>) {
        let previousTask = analysisTasks[sessionID]!.task
        let token = UUID()
        let task = Task { [weak self] in
            await operation()
            guard let self, self.analysisTasks[sessionID]?.token == token else { return }
            self.analysisTasks[sessionID] = nil
        }
        analysisTasks[sessionID] = AnalysisTaskHandle(token: token, task: task)
        return (token, previousTask)
    }
#endif

    // Task 8 defines priority release. Home is the only confirmed destination for this interim API.
    func leaveSession(_ id: UUID, destination: SessionLeaveDestination) {
        _ = (id, destination)
    }

    func session(id: UUID) -> AnalysisSession? {
        sessions.first { $0.id == id }
    }

    func consumeCompletedSessionID() -> UUID? {
        defer { completedSessionID = nil }
        return completedSessionID
    }

    func pauseForBackground() {
        cancelAnalysisTasks()
    }

    func pauseForLogout() {
        cancelAnalysisTasks()
    }

    func deleteAccountData(userID: String) async throws {
        cancelAnalysisTasks()
        try await store.deleteAll(ownerUserID: userID)
        sessions.removeAll { $0.ownerUserID == userID }
        let remainingIDs = Set(sessions.map(\.id))
        pathsBySessionID = pathsBySessionID.filter { remainingIDs.contains($0.key) }
    }

    private func runSession(sessionID: UUID, taskToken: UUID) async {
        defer {
            if analysisTasks[sessionID]?.token == taskToken {
                analysisTasks[sessionID] = nil
            }
        }
        guard let identity = await userCore.currentIdentity(),
              var session = session(id: sessionID),
              let paths = pathsBySessionID[sessionID],
              session.ownerUserID == identity.userID else {
            return
        }

        var analysisStarted = session.resolvedSourceAvailability == .localFile
        var progressPipeline: OrderedAnalysisProgressPipeline?
        var commitGate: AnalysisCommitGate?
        do {
            session.state = .active
            session.failureKind = nil
            session.errorMessage = nil
            if session.resolvedSourceAvailability == .localFile,
               session.overallFraction < 0.20 {
                session.phase = .detectingBallHits
                session.stageName = TennisVideoAnalysisStage.detectingBallHits.title
                session.stageFraction = 0
                session.overallFraction = 0.20
            }
            try await persistAndReplace(
                session,
                capturedIdentity: identity,
                taskToken: taskToken
            )

            if session.resolvedSourceAvailability == .photoAsset {
                session = try await prepareSource(
                    session: session,
                    paths: paths,
                    identity: identity,
                    taskToken: taskToken
                )
            }
            try Task.checkCancellation()
            analysisStarted = true
            let pipeline = OrderedAnalysisProgressPipeline { [weak self] progress in
                guard let self else {
                    throw AnalysisSessionCoordinatorError.staleUser
                }
                try await self.apply(
                    progress: progress,
                    sessionID: sessionID,
                    capturedIdentity: identity,
                    taskToken: taskToken
                )
            }
            progressPipeline = pipeline
            let gate = AnalysisCommitGate()
            commitGate = gate
            try await analysisRunner(
                paths.source,
                paths.checkpoint,
                paths.thumbnails,
                AnalysisCallbacks(
                    progress: { progress in
                        pipeline.enqueue(progress)
                    },
                    commit: { [weak self] result in
                        try await gate.submit { [weak self] in
                            guard let self else { return }
                            try await pipeline.closeAndDrain()
                            try await self.commit(
                                result: result,
                                sessionID: sessionID,
                                capturedIdentity: identity,
                                taskToken: taskToken
                            )
                        }
                    }
                )
            )
            try await gate.requireCommitted()
        } catch {
            var workerError: any Error = error
            let requiresDurableTerminalization =
                error as? AnalysisSessionCoordinatorError == .missingAnalysisCommit
            if let commitGate {
                do {
                    if try await commitGate.resolveClaimed() {
                        return
                    }
                } catch {
                    workerError = error
                }
            }
            if workerError is CancellationError
                || workerError as? AnalysisSessionCoordinatorError == .staleUser
                || workerError as? AnalysisSessionStoreError == .staleWrite
                || workerError as? AnalysisSessionPersistenceError == .candidateRestored {
                await progressPipeline?.cancelAndDrain()
                return
            }
            if let progressPipeline {
                do {
                    try await progressPipeline.closeAndDrain()
                } catch {
                    workerError = error
                }
            }
            if requiresDurableTerminalization {
                await persistFailureUntilDurable(
                    workerError,
                    analysisStarted: analysisStarted,
                    sessionID: sessionID,
                    capturedIdentity: identity,
                    taskToken: taskToken
                )
            } else {
                try? await persistFailure(
                    workerError,
                    analysisStarted: analysisStarted,
                    sessionID: sessionID,
                    capturedIdentity: identity,
                    taskToken: taskToken
                )
            }
        }
    }

    private func prepareSource(
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        identity: UserSessionIdentity,
        taskToken: UUID
    ) async throws -> AnalysisSession {
        guard let assetIdentifier = session.sourceAssetIdentifier else {
            throw VideoSourcePreparationError.assetUnavailable
        }
        let progressFailure = PreparationProgressFailure()
        let prepared: PreparedVideoSource
        do {
            prepared = try await sourcePreparationService.prepare(
                assetIdentifier: assetIdentifier,
                temporaryDirectory: paths.directory,
                progress: { [weak self] event in
                    guard let self else { return }
                    guard await progressFailure.recordedError() == nil else { return }
                    do {
                        try await self.apply(
                            preparationEvent: event,
                            sessionID: session.id,
                            capturedIdentity: identity,
                            taskToken: taskToken
                        )
                    } catch {
                        await progressFailure.record(error)
                    }
                }
            )
        } catch {
            if let progressError = await progressFailure.recordedError() {
                throw progressError
            }
            throw error
        }
        defer { try? FileManager.default.removeItem(at: prepared.temporaryURL) }
        if let progressError = await progressFailure.recordedError() {
            throw progressError
        }

        guard await userCore.currentIdentity() == identity,
              isCurrentTask(sessionID: session.id, token: taskToken),
              let current = self.session(id: session.id),
              current.ownerUserID == identity.userID,
              current.resolvedSourceAvailability == .photoAsset else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        var installed = false
        do {
            try await store.installSource(
                prepared.temporaryURL,
                for: current,
                expectedOwnerUserID: identity.userID
            )
            installed = true
            guard await userCore.currentIdentity() == identity,
                  isCurrentTask(sessionID: session.id, token: taskToken) else {
                throw AnalysisSessionCoordinatorError.staleUser
            }

            var updated = Self.installing(
                prepared,
                in: current,
                state: isTaskCancelled(sessionID: session.id, token: taskToken)
                    ? .paused
                    : .active
            )
            try await persistAndReplace(
                updated,
                capturedIdentity: identity,
                taskToken: taskToken,
                allowCancelled: true
            )
            if isTaskCancelled(sessionID: session.id, token: taskToken) {
                if updated.state != .paused {
                    updated = Self.installing(prepared, in: current, state: .paused)
                    try await persistAndReplace(
                        updated,
                        capturedIdentity: identity,
                        taskToken: taskToken,
                        allowCancelled: true
                    )
                }
                throw CancellationError()
            }
            return updated
        } catch AnalysisSessionPersistenceError.candidateRestored {
            if installed {
                try? FileManager.default.removeItem(at: paths.source)
            }
            throw AnalysisSessionCoordinatorError.staleUser
        } catch {
            let mappedError: any Error = VideoSourcePreparationService.isCapacityError(error)
                ? VideoSourcePreparationError.insufficientStorage
                : error
            guard isCurrentTask(sessionID: session.id, token: taskToken) else {
                throw mappedError
            }
            throw mappedError
        }
    }

    private func apply(
        preparationEvent: VideoSourcePreparationEvent,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID
    ) async throws {
        guard !isTaskCancelled(sessionID: sessionID, token: taskToken) else {
            throw CancellationError()
        }
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: sessionID, token: taskToken),
              var session = session(id: sessionID),
              session.ownerUserID == capturedIdentity.userID,
              session.state == .active else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        switch preparationEvent {
        case let .downloading(fraction):
            session.phase = .downloadingSource
            session.stageName = "Downloading source"
            session.stageFraction = min(max(fraction ?? 0, 0), 1)
            session.overallFraction = 0
        case let .preparing(overallFraction):
            let clamped = min(max(overallFraction, 0), 0.20)
            session.phase = .preparingVideo
            session.stageName = TennisVideoAnalysisStage.preparingVideo.title
            session.stageFraction = clamped / 0.20
            session.overallFraction = clamped
        }
        try await persistAndReplace(
            session,
            capturedIdentity: capturedIdentity,
            taskToken: taskToken
        )
    }

    private func apply(
        progress: TennisVideoAnalysisProgress,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID
    ) async throws {
        guard progress.stage != .preparingVideo else { return }
        guard !isTaskCancelled(sessionID: sessionID, token: taskToken) else {
            throw CancellationError()
        }
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: sessionID, token: taskToken),
              var session = session(id: sessionID),
              session.ownerUserID == capturedIdentity.userID,
              session.state == .active else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        let fraction = min(max(progress.stageFraction, 0), 1)
        let mapping = Self.mapping(for: progress.stage)
        session.phase = mapping.phase
        session.stageName = progress.stage.title
        session.stageFraction = fraction
        session.overallFraction = mapping.base + fraction * 0.20
        session.detectedHitCount = progress.detectedHitCount
        session.detectedClipCount = progress.clipCount
        try await persistAndReplace(
            session,
            capturedIdentity: capturedIdentity,
            taskToken: taskToken
        )
    }

    private func commit(
        result: TennisVideoAnalysisResult,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: sessionID, token: taskToken),
              var session = session(id: sessionID),
              session.ownerUserID == capturedIdentity.userID,
              session.state == .active else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        session.state = .completed
        session.phase = .finalizingResults
        session.failureKind = nil
        session.stageName = TennisVideoAnalysisStage.finalizingResults.title
        session.stageFraction = 1
        session.overallFraction = 1
        session.detectedHitCount = result.hits.count
        session.detectedClipCount = result.clips.count
        session.hits = result.hits.map {
            AnalysisSessionHit(
                id: $0.id,
                timeRange: PersistedMediaTimeRange($0.timeRange),
                confidence: $0.confidence,
                label: $0.label
            )
        }
        session.clips = result.clips.map {
            AnalysisSessionClip(
                id: $0.id,
                displayOrder: $0.displayOrder,
                sourceRange: PersistedMediaTimeRange($0.sourceRange),
                memberHitIDs: $0.memberHitIDs,
                thumbnailFileName: $0.thumbnailURL.lastPathComponent,
                cachedExportFileName: nil
            )
        }
        session.keepRanges = result.keepRanges.map(PersistedMediaTimeRange.init)
        session.removedRanges = result.removedRanges.map(PersistedMediaTimeRange.init)
        session.activeDuration = PersistedMediaTime(result.activeDuration)
        session.deadDuration = PersistedMediaTime(result.deadDuration)
        session.reviewReductionFraction = result.reviewReductionFraction
        session.errorMessage = nil
        session.selectedClipID = result.clips.first?.id
        session.selectedPlaybackPosition = result.clips.first.map {
            PersistedMediaTime($0.sourceRange.start)
        }
        session.originalMaximumClipOrdinal = result.clips.map(\.displayOrder).max() ?? 0

        try await persistAndReplace(
            session,
            capturedIdentity: capturedIdentity,
            taskToken: taskToken,
            allowCancelled: true
        )
        if !session.clips.isEmpty {
            completedSessionID = session.id
        }
    }

    private func persistAndReplace(
        _ candidate: AnalysisSession,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID,
        allowCancelled: Bool = false
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: candidate.id, token: taskToken),
              allowCancelled || !isTaskCancelled(sessionID: candidate.id, token: taskToken),
              let previous = session(id: candidate.id),
              previous.ownerUserID == capturedIdentity.userID,
              candidate.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        await persistencePreparation(previous, candidate)
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: candidate.id, token: taskToken),
              allowCancelled || !isTaskCancelled(sessionID: candidate.id, token: taskToken),
              session(id: candidate.id) == previous else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        try await store.save(
            candidate,
            replacing: previous,
            expectedOwnerUserID: capturedIdentity.userID
        )
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: candidate.id, token: taskToken),
              allowCancelled || !isTaskCancelled(sessionID: candidate.id, token: taskToken),
              session(id: candidate.id) == previous else {
            do {
                try await store.save(
                    previous,
                    replacing: candidate,
                    expectedOwnerUserID: capturedIdentity.userID
                )
                throw AnalysisSessionPersistenceError.candidateRestored
            } catch AnalysisSessionStoreError.staleWrite {
                throw AnalysisSessionCoordinatorError.staleUser
            }
        }
        replace(candidate)
    }

    private func persistFailure(
        _ error: any Error,
        analysisStarted: Bool,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID,
        allowCancelled: Bool = false
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              isCurrentTask(sessionID: sessionID, token: taskToken),
              var failed = session(id: sessionID),
              failed.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        guard failed.state != .completed else { return }

        failed.state = .failed
        if analysisStarted {
            failed.failureKind = .analysis
        } else {
            failed.phase = .preparingVideo
            failed.failureKind = .preparing
            failed.stageName = TennisVideoAnalysisStage.preparingVideo.title
        }
        failed.errorMessage = Self.errorMessage(for: error)
        try await persistAndReplace(
            failed,
            capturedIdentity: capturedIdentity,
            taskToken: taskToken,
            allowCancelled: allowCancelled
        )
    }

    private func persistFailureUntilDurable(
        _ error: any Error,
        analysisStarted: Bool,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        taskToken: UUID
    ) async {
        do {
            try await persistFailure(
                error,
                analysisStarted: analysisStarted,
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                taskToken: taskToken,
                allowCancelled: true
            )
            return
        } catch {
            // Durable ownership, not the current UI identity, decides when this run may release.
        }

        while true {
            let durable: AnalysisSession
            do {
                durable = try await store.load(
                    id: sessionID,
                    ownerUserID: capturedIdentity.userID
                )
            } catch AnalysisSessionStoreError.missingSession {
                return
            } catch {
                await Self.waitForTerminalizationRetry()
                continue
            }

            guard durable.state == .active else { return }
            if let currentHandle = analysisTasks[sessionID],
               currentHandle.token != taskToken {
                return
            }

            var failed = durable
            failed.state = .failed
            if analysisStarted {
                failed.failureKind = .analysis
            } else {
                failed.phase = .preparingVideo
                failed.failureKind = .preparing
                failed.stageName = TennisVideoAnalysisStage.preparingVideo.title
            }
            failed.errorMessage = Self.errorMessage(for: error)

            do {
                try await store.save(
                    failed,
                    replacing: durable,
                    expectedOwnerUserID: capturedIdentity.userID
                )
            } catch {
                await Self.waitForTerminalizationRetry()
                continue
            }

            let currentIdentity = await userCore.currentIdentity()
            if let currentHandle = analysisTasks[sessionID],
               currentHandle.token != taskToken {
                await restoreTerminalCandidate(
                    failed,
                    to: durable,
                    ownerUserID: capturedIdentity.userID
                )
                continue
            }
            if currentIdentity == capturedIdentity,
               isCurrentTask(sessionID: sessionID, token: taskToken),
               session(id: sessionID) == durable {
                replace(failed)
            }
        }
    }

    private func restoreTerminalCandidate(
        _ candidate: AnalysisSession,
        to previous: AnalysisSession,
        ownerUserID: String
    ) async {
        while true {
            do {
                try await store.save(
                    previous,
                    replacing: candidate,
                    expectedOwnerUserID: ownerUserID
                )
                return
            } catch {
                let current: AnalysisSession
                do {
                    current = try await store.load(id: candidate.id, ownerUserID: ownerUserID)
                } catch AnalysisSessionStoreError.missingSession {
                    return
                } catch {
                    await Self.waitForTerminalizationRetry()
                    continue
                }
                guard current == candidate else { return }
                await Self.waitForTerminalizationRetry()
            }
        }
    }

    private nonisolated static func waitForTerminalizationRetry() async {
        await Task.detached { () -> Void in
            try? await Task.sleep(for: .milliseconds(100))
        }.value
    }

    private func isCurrentTask(sessionID: UUID, token: UUID) -> Bool {
        analysisTasks[sessionID]?.token == token
    }

    private func isTaskCancelled(sessionID: UUID, token: UUID) -> Bool {
        guard let handle = analysisTasks[sessionID], handle.token == token else { return true }
        return handle.task.isCancelled
    }

    private static func mapping(
        for stage: TennisVideoAnalysisStage
    ) -> (phase: AnalysisPhase, base: Double) {
        switch stage {
        case .preparingVideo: (.preparingVideo, 0)
        case .detectingBallHits: (.detectingBallHits, 0.20)
        case .creatingClips: (.creatingClips, 0.40)
        case .generatingSummary: (.generatingSummary, 0.60)
        case .finalizingResults: (.finalizingResults, 0.80)
        }
    }

    private static func installing(
        _ prepared: PreparedVideoSource,
        in session: AnalysisSession,
        state: AnalysisSessionState
    ) -> AnalysisSession {
        AnalysisSession(
            id: session.id,
            ownerUserID: session.ownerUserID,
            title: session.title,
            createdAt: session.createdAt,
            sourceFileName: session.sourceFileName,
            cardThumbnailFileName: session.cardThumbnailFileName,
            sourceByteCount: prepared.byteCount,
            sourceModificationDate: prepared.modificationDate,
            originalDuration: PersistedMediaTime(prepared.duration),
            analysisOptionsVersion: session.analysisOptionsVersion,
            state: state,
            phase: .detectingBallHits,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: TennisVideoAnalysisStage.detectingBallHits.title,
            stageFraction: 0,
            overallFraction: 0.20,
            detectedHitCount: session.detectedHitCount,
            detectedClipCount: session.detectedClipCount,
            hits: session.hits,
            clips: session.clips,
            keepRanges: session.keepRanges,
            removedRanges: session.removedRanges,
            activeDuration: session.activeDuration,
            deadDuration: session.deadDuration,
            reviewReductionFraction: session.reviewReductionFraction,
            errorMessage: nil,
            selectedClipID: session.selectedClipID,
            selectedPlaybackPosition: session.selectedPlaybackPosition,
            originalMaximumClipOrdinal: session.originalMaximumClipOrdinal
        )
    }

    private static func errorMessage(for error: any Error) -> String {
        switch error as? VideoSourcePreparationError {
        case .assetUnavailable: "The selected video is no longer available."
        case .insufficientStorage: "There is not enough storage to prepare this video."
        case .noVideoTrack: "The selected file does not contain a video track."
        case .invalidDuration: "The selected video has an invalid duration."
        case nil: error.localizedDescription
        }
    }

    private func replace(_ session: AnalysisSession) {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index] = session
    }

    func saveSession(_ session: AnalysisSession) async throws {
        guard let identity = await userCore.currentIdentity(),
              identity.userID == session.ownerUserID,
              let previous = self.session(id: session.id),
              previous.ownerUserID == identity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        try await store.save(
            session,
            replacing: previous,
            expectedOwnerUserID: identity.userID
        )
        guard await userCore.currentIdentity() == identity,
              self.session(id: session.id) == previous else {
            do {
                try await store.save(
                    previous,
                    replacing: session,
                    expectedOwnerUserID: identity.userID
                )
            } catch {
                // A newer durable manifest owns the Session and must remain untouched.
            }
            throw AnalysisSessionCoordinatorError.staleUser
        }
        replace(session)
    }

    func deleteClip(sessionID: UUID, clipID: UUID) async throws -> AnalysisSession {
        guard let identity = await userCore.currentIdentity(),
              var session = session(id: sessionID),
              session.ownerUserID == identity.userID,
              let paths = pathsBySessionID[sessionID],
              let removed = session.clips.first(where: { $0.id == clipID }) else {
            throw AnalysisSessionStoreError.missingSession
        }

        session.clips.removeAll { $0.id == clipID }
        let ranges = session.clips.map { $0.sourceRange.cmTimeRange }.sorted {
            CMTimeCompare($0.start, $1.start) < 0
        }
        session.keepRanges = ranges.map(PersistedMediaTimeRange.init)
        let active = ranges.reduce(CMTime.zero) { CMTimeAdd($0, $1.duration) }
        let original = session.originalDuration.cmTime
        let dead = CMTimeMaximum(.zero, CMTimeSubtract(original, active))
        session.activeDuration = PersistedMediaTime(active)
        session.deadDuration = PersistedMediaTime(dead)
        session.reviewReductionFraction = original.seconds > 0
            ? min(max(dead.seconds / original.seconds, 0), 1)
            : 0
        session.removedRanges = Self.complement(of: ranges, duration: original)
            .map(PersistedMediaTimeRange.init)

        let thumbnailURL = paths.thumbnails.appendingPathComponent(removed.thumbnailFileName)
        let cachedExportURL = removed.cachedExportFileName.map(paths.exports.appendingPathComponent)
        let staged = try StagedDerivedMediaDeletion.stage(
            thumbnailURL: thumbnailURL,
            cachedExportURL: cachedExportURL,
            sessionDirectory: paths.directory
        )
        do {
            guard await userCore.currentIdentity() == identity else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            try await store.save(session, expectedOwnerUserID: identity.userID)
        } catch {
            try staged?.rollback()
            throw error
        }
        let identityIsCurrent = await userCore.currentIdentity() == identity
        if identityIsCurrent {
            replace(session)
        }
        try? staged?.commit()
        return session
    }

    private func cancelAnalysisTasks() {
        analysisTasks.values.forEach { $0.task.cancel() }
    }

    static func sessionTitle(for date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let daypart: String
        switch hour {
        case 5..<12: daypart = "Morning"
        case 12..<17: daypart = "Afternoon"
        case 17..<22: daypart = "Evening"
        default: daypart = "Night"
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "EEEE"
        return "\(formatter.string(from: date)) \(daypart) Session"
    }

    private static func complement(of ranges: [CMTimeRange], duration: CMTime) -> [CMTimeRange] {
        var result: [CMTimeRange] = []
        var cursor = CMTime.zero
        for range in ranges {
            if CMTimeCompare(range.start, cursor) > 0 {
                result.append(CMTimeRange(start: cursor, end: range.start))
            }
            cursor = CMTimeMaximum(cursor, range.end)
        }
        if CMTimeCompare(cursor, duration) < 0 {
            result.append(CMTimeRange(start: cursor, end: duration))
        }
        return result
    }
}

private struct StagedDerivedMediaDeletion {
    private struct Move {
        let original: URL
        let staged: URL
    }

    private static let directoryPrefix = ".clip-deletion-"
    private let directory: URL
    private let moves: [Move]

    static func stage(
        thumbnailURL: URL,
        cachedExportURL: URL?,
        sessionDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> StagedDerivedMediaDeletion? {
        let candidates = [
            (thumbnailURL, "thumbnails"),
            cachedExportURL.map { ($0, "exports") }
        ].compactMap { $0 }
        .filter { fileManager.fileExists(atPath: $0.0.path) }
        guard !candidates.isEmpty else { return nil }

        let directory = sessionDirectory.appendingPathComponent(
            directoryPrefix + UUID().uuidString.lowercased(),
            isDirectory: true
        )
        var moves: [Move] = []
        do {
            for (original, category) in candidates {
                let categoryDirectory = directory.appendingPathComponent(category, isDirectory: true)
                try fileManager.createDirectory(
                    at: categoryDirectory,
                    withIntermediateDirectories: true
                )
                let staged = categoryDirectory.appendingPathComponent(original.lastPathComponent)
                try fileManager.moveItem(at: original, to: staged)
                moves.append(Move(original: original, staged: staged))
            }
            return StagedDerivedMediaDeletion(directory: directory, moves: moves)
        } catch {
            try? rollback(moves: moves, directory: directory, fileManager: fileManager)
            throw error
        }
    }

    func rollback(fileManager: FileManager = .default) throws {
        try Self.rollback(moves: moves, directory: directory, fileManager: fileManager)
    }

    func commit(fileManager: FileManager = .default) throws {
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
    }

    static func recover(
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        fileManager: FileManager = .default
    ) throws {
        let directories = try fileManager.contentsOfDirectory(
            at: paths.directory,
            includingPropertiesForKeys: nil,
            options: []
        )
        .filter { $0.lastPathComponent.hasPrefix(directoryPrefix) }

        let referencedThumbnails = Set(session.clips.map(\.thumbnailFileName))
        let referencedExports = Set(session.clips.compactMap(\.cachedExportFileName))
        for directory in directories {
            try recover(
                stagedDirectory: directory.appendingPathComponent("thumbnails", isDirectory: true),
                originalDirectory: paths.thumbnails,
                referencedNames: referencedThumbnails,
                fileManager: fileManager
            )
            try recover(
                stagedDirectory: directory.appendingPathComponent("exports", isDirectory: true),
                originalDirectory: paths.exports,
                referencedNames: referencedExports,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: directory)
        }
    }

    private static func rollback(
        moves: [Move],
        directory: URL,
        fileManager: FileManager
    ) throws {
        for move in moves.reversed() where fileManager.fileExists(atPath: move.staged.path) {
            if fileManager.fileExists(atPath: move.original.path) {
                try fileManager.removeItem(at: move.staged)
            } else {
                try fileManager.moveItem(at: move.staged, to: move.original)
            }
        }
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
    }

    private static func recover(
        stagedDirectory: URL,
        originalDirectory: URL,
        referencedNames: Set<String>,
        fileManager: FileManager
    ) throws {
        guard fileManager.fileExists(atPath: stagedDirectory.path) else { return }
        for staged in try fileManager.contentsOfDirectory(
            at: stagedDirectory,
            includingPropertiesForKeys: nil
        ) {
            let original = originalDirectory.appendingPathComponent(staged.lastPathComponent)
            if referencedNames.contains(staged.lastPathComponent),
               !fileManager.fileExists(atPath: original.path) {
                try fileManager.moveItem(at: staged, to: original)
            } else {
                try fileManager.removeItem(at: staged)
            }
        }
    }
}
