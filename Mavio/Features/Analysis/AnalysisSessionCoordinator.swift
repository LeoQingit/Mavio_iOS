import AVFoundation
import Foundation
import MavioVideoClipper
import Observation
import Photos
import UIKit

@MainActor
struct RecordingFinalizationBackgroundTasks {
    typealias Expiration = @MainActor @Sendable () -> Void
    typealias End = @MainActor @Sendable () -> Void
    typealias Begin = @MainActor @Sendable (@escaping Expiration) -> End?

    let begin: Begin

    init(_ begin: @escaping Begin) {
        self.begin = begin
    }

    static let live = RecordingFinalizationBackgroundTasks { expiration in
        let identifier = UIApplication.shared.beginBackgroundTask(
            withName: "Recording finalization",
            expirationHandler: {
                Task { @MainActor in expiration() }
            }
        )
        guard identifier != .invalid else { return nil }
        return { UIApplication.shared.endBackgroundTask(identifier) }
    }
}

@MainActor
final class RecordingFinalizationBackgroundLease: @unchecked Sendable {
    private(set) var isExpired = false
    private var isSettled = false
    private var end: RecordingFinalizationBackgroundTasks.End?
    private var expirationHandler: (@MainActor () -> Void)?
    private var settlementTask: Task<Void, Never>?

    init(
        handle: RecordingFinalizationHandle,
        backgroundTasks: RecordingFinalizationBackgroundTasks
    ) {
        let acquiredEnd = backgroundTasks.begin { [weak self] in
            self?.expire()
        }
        guard let acquiredEnd else {
            expire()
            return
        }
        guard !isExpired else {
            acquiredEnd()
            return
        }
        end = acquiredEnd
        settlementTask = Task { @MainActor [handle, self] in
            _ = try? await handle.value()
            writerSettled()
        }
    }

    func attachExpirationHandler(_ handler: @escaping @MainActor () -> Void) -> Bool {
        guard !isExpired else {
            handler()
            return false
        }
        if !isSettled { expirationHandler = handler }
        return true
    }

    func detachExpirationHandler() {
        expirationHandler = nil
    }

    func writerSettled() {
        guard !isSettled else { return }
        isSettled = true
        expirationHandler = nil
        settlementTask = nil
        finish()
    }

    private func expire() {
        guard !isExpired, !isSettled else { return }
        isExpired = true
        expirationHandler?()
        expirationHandler = nil
        settlementTask?.cancel()
        settlementTask = nil
        finish()
    }

    private func finish() {
        let end = end
        self.end = nil
        end?()
    }
}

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

private struct AnalysisCheckpointStage: Decodable {
    let lastCompletedStage: TennisVideoAnalysisStage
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

enum SessionLeaveDestination: Sendable, Equatable {
    case home
}

struct AnalysisCameraReservation: Equatable, Sendable {
    let token: UUID
    let identity: UserSessionIdentity
}

struct AnalysisSessionDeletionRequest: Equatable, Sendable, Identifiable {
    let id: UUID
    let identity: UserSessionIdentity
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
    enum ThumbnailTaskWaitObservationEvent: Equatable, Sendable {
        case beforeAwait
        case afterAwait
    }
    typealias ThumbnailTaskWaitObservation = @MainActor @Sendable (
        ThumbnailTaskWaitObservationEvent
    ) -> Void
    typealias RecordedThumbnailGeneration = @Sendable (
        URL,
        URL,
        CMTime
    ) async throws -> Void
    typealias PersistencePreparation = @Sendable (
        AnalysisSession,
        AnalysisSession
    ) async -> Void
    typealias WorkerHandoffPreparation = @MainActor @Sendable (
        AnalysisExecutionLease
    ) async -> Void
    typealias WorkerStartValidation = @Sendable (
        AnalysisExecutionScheduler,
        AnalysisExecutionLease
    ) async -> Bool
    typealias ReloadSchedulerTaskCapturePreparation = @MainActor @Sendable () async -> Void
    typealias RecordedPromotionApplicationPreparation = @MainActor @Sendable () async -> Void
    typealias RecordedAnalysisStartPreparation = @MainActor @Sendable () async -> Void
    typealias RecordedDraftRecoveryPostCreatePreparation = @MainActor @Sendable () async -> Void
    typealias GuideStateClearing = @Sendable (String) async -> Void
    typealias PhotoLibraryAuthorizationLookup = @MainActor () -> PhotoLibraryAuthorization
    typealias SettingsURLOpener = @MainActor (URL) -> Void

    private struct ActiveWorker {
        let lease: AnalysisExecutionLease
        let task: Task<Void, Never>
    }

    private enum WorkerOutcome: Equatable {
        case stopped
        case completed
        case failed
        case released
    }

    private(set) var sessions: [AnalysisSession] = []
    private(set) var pathsBySessionID: [UUID: AnalysisSessionPaths] = [:]
    private(set) var completedSessionID: UUID?
    private var thumbnailRevisions: [UUID: UInt64] = [:]
    @ObservationIgnored private var sessionPublicationGeneration: UInt64 = 0

    @ObservationIgnored private let store: AnalysisSessionStore
    @ObservationIgnored private let userCore: UserCore
    @ObservationIgnored private let sourcePreparationService: VideoSourcePreparationService
    @ObservationIgnored private let recordedSourcePreparationService: RecordedSourcePreparationService
    @ObservationIgnored private let recordingFinalizationRegistry: RecordingFinalizationRegistry
    @ObservationIgnored private let reloadSchedulerTaskCapturePreparation:
        ReloadSchedulerTaskCapturePreparation
    @ObservationIgnored private let recordingFinalizationBackgroundTasks:
        RecordingFinalizationBackgroundTasks
    @ObservationIgnored private let recordedPromotionApplicationPreparation:
        RecordedPromotionApplicationPreparation
    @ObservationIgnored private let recordedAnalysisStartPreparation:
        RecordedAnalysisStartPreparation
    @ObservationIgnored private let recordedDraftRecoveryPostCreatePreparation:
        RecordedDraftRecoveryPostCreatePreparation
    @ObservationIgnored private let thumbnailDataPreparation: ThumbnailDataPreparation
    @ObservationIgnored private let thumbnailTaskWaitObservation: ThumbnailTaskWaitObservation
    @ObservationIgnored private let recordedThumbnailGeneration: RecordedThumbnailGeneration
    @ObservationIgnored private let persistencePreparation: PersistencePreparation
    @ObservationIgnored private let workerHandoffPreparation: WorkerHandoffPreparation
    @ObservationIgnored private let workerStartValidation: WorkerStartValidation
    @ObservationIgnored private let guideStateClearing: GuideStateClearing
    @ObservationIgnored private let fileManager: FileManager
    @ObservationIgnored private let thumbnailImageCache: AnalysisSessionThumbnailCache
    @ObservationIgnored private let analysisRunner: AnalysisRunner
    @ObservationIgnored private let photoLibraryAuthorization: PhotoLibraryAuthorizationLookup
    @ObservationIgnored private let settingsURLOpener: SettingsURLOpener
    @ObservationIgnored private let scheduler: AnalysisExecutionScheduler
    @ObservationIgnored private var activeWorker: ActiveWorker?
    @ObservationIgnored private var drainingWorker: ActiveWorker?
    @ObservationIgnored private var pendingStartLease: AnalysisExecutionLease?
    @ObservationIgnored private var startInstallationGenerations: [UUID: UInt64] = [:]
    @ObservationIgnored private var startValidationCounts: [UUID: Int] = [:]
    @ObservationIgnored private var startValidationWaiters:
        [UUID: [CheckedContinuation<Void, Never>]] = [:]
    @ObservationIgnored private var retiringSessionIDs: Set<UUID> = []
    @ObservationIgnored private var schedulerCommandTask: Task<Void, Never>?
    @ObservationIgnored private let implicitCameraRequestID = UUID()
    @ObservationIgnored private var cameraReservation: AnalysisCameraReservation?
    @ObservationIgnored private var issuedCameraReservations: [UUID: AnalysisCameraReservation] = [:]
    @ObservationIgnored private var cameraReservationsByRequestID: [UUID: AnalysisCameraReservation] = [:]
    @ObservationIgnored private var visibleSessionID: UUID?
    @ObservationIgnored private var pendingSessionVisibility: [UUID: Bool] = [:]
    @ObservationIgnored private var thumbnailTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var recordedPreparations: [UUID: CameraUploadPreparation] = [:]
    @ObservationIgnored private var isApplicationForeground = true
    @ObservationIgnored private var foregroundGeneration: UInt64 = 0

    private(set) var recordingPresentationSessionID: UUID?
    private var recordingPresentationToast: CameraToast?
    private var recordingPresentationIdentity: UserSessionIdentity?

    var recordingFailureSessionID: UUID? {
        recordingPresentationToast == .recordingFailed
            ? recordingPresentationSessionID
            : nil
    }

    init(
        store: AnalysisSessionStore = AnalysisSessionStore(),
        userCore: UserCore = .shared,
        sourcePreparationService: VideoSourcePreparationService = VideoSourcePreparationService(
            source: PhotoLibraryVideoService(),
            validator: AVFoundationVideoValidator()
        ),
        recordedSourcePreparationService: RecordedSourcePreparationService = RecordedSourcePreparationService(),
        recordingFinalizationRegistry: RecordingFinalizationRegistry = .shared,
        reloadSchedulerTaskCapturePreparation: @escaping
            ReloadSchedulerTaskCapturePreparation = {},
        recordingFinalizationBackgroundTasks: RecordingFinalizationBackgroundTasks = .live,
        recordedPromotionApplicationPreparation: @escaping
            RecordedPromotionApplicationPreparation = {},
        recordedAnalysisStartPreparation: @escaping RecordedAnalysisStartPreparation = {},
        recordedDraftRecoveryPostCreatePreparation: @escaping
            RecordedDraftRecoveryPostCreatePreparation = {},
        thumbnailDataPreparation: @escaping ThumbnailDataPreparation = { $0 },
        thumbnailTaskWaitObservation: @escaping ThumbnailTaskWaitObservation = { _ in },
        recordedThumbnailGeneration: @escaping RecordedThumbnailGeneration = {
            sourceURL, destinationURL, requestedTime in
            try await AnalysisSessionThumbnailGenerator().generate(
                sourceURL: sourceURL,
                destinationURL: destinationURL,
                requestedTime: requestedTime
            )
        },
        persistencePreparation: @escaping PersistencePreparation = { _, _ in },
        workerHandoffPreparation: @escaping WorkerHandoffPreparation = { _ in },
        workerStartValidation: @escaping WorkerStartValidation = { scheduler, lease in
            await scheduler.isCurrent(lease)
        },
        guideStateClearing: @escaping GuideStateClearing = { userID in
            RecordingGuideStore().clear(userID: userID)
        },
        fileManager: FileManager = .default,
        thumbnailImageCache: AnalysisSessionThumbnailCache = .shared,
        scheduler: AnalysisExecutionScheduler = AnalysisExecutionScheduler(),
        analysisRunner: @escaping AnalysisRunner = { source, checkpoint, artifacts, callbacks in
            _ = try await TennisVideoAnalyzer().analyze(
                sourceURL: source,
                checkpointURL: checkpoint,
                artifactDirectoryURL: artifacts,
                progress: callbacks.progress,
                commitResult: callbacks.commit
            )
        },
        photoLibraryAuthorization: @escaping PhotoLibraryAuthorizationLookup = {
            PhotoLibraryAuthorization(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        },
        settingsURLOpener: @escaping SettingsURLOpener = { UIApplication.shared.open($0) }
    ) {
        self.store = store
        self.userCore = userCore
        self.sourcePreparationService = sourcePreparationService
        self.recordedSourcePreparationService = recordedSourcePreparationService
        self.recordingFinalizationRegistry = recordingFinalizationRegistry
        self.reloadSchedulerTaskCapturePreparation = reloadSchedulerTaskCapturePreparation
        self.recordingFinalizationBackgroundTasks = recordingFinalizationBackgroundTasks
        self.recordedPromotionApplicationPreparation = recordedPromotionApplicationPreparation
        self.recordedAnalysisStartPreparation = recordedAnalysisStartPreparation
        self.recordedDraftRecoveryPostCreatePreparation =
            recordedDraftRecoveryPostCreatePreparation
        self.thumbnailDataPreparation = thumbnailDataPreparation
        self.thumbnailTaskWaitObservation = thumbnailTaskWaitObservation
        self.recordedThumbnailGeneration = recordedThumbnailGeneration
        self.persistencePreparation = persistencePreparation
        self.workerHandoffPreparation = workerHandoffPreparation
        self.workerStartValidation = workerStartValidation
        self.guideStateClearing = guideStateClearing
        self.fileManager = fileManager
        self.thumbnailImageCache = thumbnailImageCache
        self.scheduler = scheduler
        self.analysisRunner = analysisRunner
        self.photoLibraryAuthorization = photoLibraryAuthorization
        self.settingsURLOpener = settingsURLOpener
    }

    func reload() async {
        let schedulerTask = schedulerCommandTask
        let publicationGeneration = sessionPublicationGeneration
        await reloadSchedulerTaskCapturePreparation()
        await schedulerTask?.value
        await prepareForLogout()
        guard let identity = await userCore.currentIdentity() else {
            sessions = []
            pathsBySessionID = [:]
            return
        }

        do {
            try await store.removeOrphanRecordingTemporaryFiles(
                ownerUserID: identity.userID,
                includingUncommittedOutputs: true
            )
            guard await userCore.currentIdentity() == identity else { return }
            let loaded = try await store.list(ownerUserID: identity.userID)
            guard await userCore.currentIdentity() == identity else { return }
            let recordingDrafts = try await store.listRecordingDrafts(
                ownerUserID: identity.userID
            )
            guard await userCore.currentIdentity() == identity else { return }
            var recovered: [AnalysisSession] = []
            var paths: [UUID: AnalysisSessionPaths] = [:]
            for loadedSession in loaded {
                var session = loadedSession
                if session.state == .active {
                    let interrupted = Self.checkpointed(session, state: .paused)
                    try await store.save(
                        interrupted,
                        replacing: session,
                        expectedOwnerUserID: identity.userID
                    )
                    session = interrupted
                }
                let sessionPaths = try await store.paths(
                    id: session.id,
                    ownerUserID: identity.userID
                )
                if unresolvedRecordingDraft(for: session, paths: sessionPaths) != nil {
                    if session.state == .completed {
                        try? await store.removeCommittedRecordingDraft(
                            for: session,
                            expectedOwnerUserID: identity.userID
                        )
                    } else if session.state != .failed {
                        session = Self.recordedPreparationFailed(session)
                        try await store.save(session, expectedOwnerUserID: identity.userID)
                    }
                }
                paths[session.id] = sessionPaths
                try? StagedDerivedMediaDeletion.recover(
                    session: session,
                    paths: sessionPaths
                )
                recovered.append(session)
            }
            for draftPaths in recordingDrafts {
                do {
                    let prepared = try await recordedSourcePreparationService
                        .prepareFinalizedFile(outputURL: draftPaths.output)
                    guard await userCore.currentIdentity() == identity else { return }
                    var session = AnalysisSession.provisionalRecorded(
                        from: draftPaths.draft,
                        duration: prepared.duration
                    )
                    session = session.correctedSourceMetadata(
                        byteCount: prepared.byteCount,
                        modificationDate: prepared.modificationDate,
                        duration: prepared.duration
                    )
                    session = Self.recordedPreparationFailed(session)
                    let sessionPaths = try await store.createProvisional(session)
                    await recordedDraftRecoveryPostCreatePreparation()
                    guard await userCore.currentIdentity() == identity else {
                        try await store.rollbackRecoveredRecordingProvisional(
                            session,
                            expectedOwnerUserID: identity.userID
                        )
                        return
                    }
                    paths[session.id] = sessionPaths
                    recovered.append(session)
                } catch let error as RecordedSourcePreparationError where !error.isRecoverable {
                    guard await userCore.currentIdentity() == identity else { return }
                    let recordingIdentity = UserSessionIdentity(
                        userID: draftPaths.draft.ownerUserID,
                        generation: draftPaths.draft.userSessionGeneration
                    )
                    try? await store.removeRecordingDraft(
                        draftPaths.draft,
                        expectedIdentity: recordingIdentity
                    )
                    guard await userCore.currentIdentity() == identity else { return }
                } catch is CancellationError {
                    return
                } catch {
                    continue
                }
            }
            guard await userCore.currentIdentity() == identity else { return }
            let restoredSessions = recovered.sorted { $0.createdAt > $1.createdAt }
            let previousThumbnailRevisions = thumbnailRevisions
            let restoredThumbnailRevisions: [UUID: UInt64] = restoredSessions.reduce(into: [:]) {
                revisions, session in
                guard let fileName = session.cardThumbnailFileName,
                      let sessionPaths = paths[session.id],
                      fileManager.fileExists(
                          atPath: sessionPaths.thumbnails.appendingPathComponent(fileName).path
                      ) else {
                    return
                }
                revisions[session.id] = previousThumbnailRevisions[session.id] ?? 1
            }
            let prewarmKeys: [AnalysisSessionThumbnailKey] = restoredSessions.compactMap {
                session in
                guard let revision = restoredThumbnailRevisions[session.id],
                      let fileName = session.cardThumbnailFileName,
                      let sessionPaths = paths[session.id] else {
                    return nil
                }
                return AnalysisSessionThumbnailKey(
                    url: sessionPaths.thumbnails.appendingPathComponent(fileName),
                    revision: revision
                )
            }
            await thumbnailImageCache.prepare(
                Array(prewarmKeys.prefix(AnalysisSessionThumbnailPolicy.coldStartPrewarmLimit))
            )
            guard await userCore.currentIdentity() == identity,
                  sessionPublicationGeneration == publicationGeneration else { return }
            sessions = restoredSessions
            pathsBySessionID = paths
            if thumbnailRevisions != restoredThumbnailRevisions {
                thumbnailRevisions = restoredThumbnailRevisions
            }
        } catch {
            guard await userCore.currentIdentity() == identity,
                  sessionPublicationGeneration == publicationGeneration else { return }
            sessions = []
            pathsBySessionID = [:]
        }
    }

    func createSession(from importedURL: URL, captureDate: Date?) async throws -> UUID {
        defer { try? FileManager.default.removeItem(at: importedURL) }
        guard let identity = await userCore.currentAccountWriteIdentity() else {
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
            title: AnalysisSession.sessionTitle(for: date),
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
                destinationURL: paths.thumbnails.appendingPathComponent(thumbnailFileName),
                requestedTime: PreparedRecordedSource.thumbnailTime(for: duration)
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
        guard let identity = await userCore.currentAccountWriteIdentity() else {
            throw AnalysisSessionCoordinatorError.missingUser
        }

        let id = UUID()
        let date = asset.creationDate ?? Date()
        let thumbnailFileName = "session.png"
        let session = AnalysisSession(
            id: id,
            ownerUserID: identity.userID,
            title: AnalysisSession.sessionTitle(for: date),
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
            do {
                try preparedData.write(to: destination, options: .atomic)
            } catch {
                return
            }
            let revision = (self.thumbnailRevisions[id] ?? 0) &+ 1
            _ = await self.thumbnailImageCache.prepare(
                AnalysisSessionThumbnailKey(url: destination, revision: revision)
            )
            guard !Task.isCancelled,
                  await self.userCore.currentIdentity() == identity,
                  self.session(id: id)?.ownerUserID == identity.userID else {
                return
            }
            self.thumbnailRevisions[id] = revision
        }
        thumbnailTasks[id] = thumbnailTask
        return id
    }

    func startAnalysis(sessionID: UUID) {
        enterSession(sessionID)
    }

    func createRecordingDraft(
        startedAt: Date,
        identity: UserSessionIdentity
    ) async throws -> RecordingDraftPaths {
        guard await userCore.currentIdentity() == identity else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        let paths = try await store.createRecordingDraft(startedAt: startedAt, identity: identity)
        guard await userCore.currentIdentity() == identity else {
            try? await store.removeRecordingDraft(paths.draft, expectedIdentity: identity)
            throw AnalysisSessionCoordinatorError.staleUser
        }
        return paths
    }

    func removeRecordingDraft(
        _ paths: RecordingDraftPaths,
        expectedIdentity: UserSessionIdentity
    ) async {
        guard paths.draft.ownerUserID == expectedIdentity.userID,
              paths.draft.userSessionGeneration == expectedIdentity.generation,
              await userCore.currentIdentity() == expectedIdentity else {
            return
        }
        try? await store.removeRecordingDraft(
            paths.draft,
            expectedIdentity: expectedIdentity
        )
    }

    func discardRecordingDraft(
        _ paths: RecordingDraftPaths,
        expectedIdentity: UserSessionIdentity
    ) async -> Bool {
        guard paths.draft.ownerUserID == expectedIdentity.userID,
              paths.draft.userSessionGeneration == expectedIdentity.generation else {
            return false
        }
        do {
            let tombstone = try await store.markRecordingDraftDiscarded(
                paths.draft,
                expectedIdentity: expectedIdentity
            )
            try? await store.removeRecordingDraft(
                tombstone,
                expectedIdentity: expectedIdentity
            )
            return true
        } catch AnalysisSessionStoreError.ownerMismatch {
            return false
        } catch AnalysisSessionStoreError.invalidRecordingDraft {
            return false
        } catch {
            return false
        }
    }

    func beginRecordedSourcePreparation(
        _ preparation: CameraUploadPreparation
    ) async throws -> UUID {
        let identity = preparation.reservation.identity
        let draft = preparation.draftPaths.draft
        guard await userCore.currentIdentity() == identity,
              issuedCameraReservations[preparation.reservation.token] == preparation.reservation,
              draft.ownerUserID == identity.userID,
              draft.userSessionGeneration == identity.generation else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        let session = AnalysisSession.provisionalRecorded(
            from: draft,
            duration: preparation.provisionalDuration
        )
        await recordingFinalizationRegistry.register(
            preparation.finalizationHandle,
            sessionID: session.id,
            identity: UserSessionIdentity(
                userID: draft.ownerUserID,
                generation: draft.finalizationOwnerGeneration
            )
        )
        let paths: AnalysisSessionPaths
        do {
            paths = try await store.createProvisional(session)
        } catch {
            clearSessionVisibilityState(for: session.id)
            if (try? await store.load(id: session.id, ownerUserID: identity.userID)) == nil {
                await releaseCameraReservationAfterProvisionalFailure(preparation.reservation)
            }
            throw error
        }
        do {
            guard await userCore.currentIdentity() == identity,
                  issuedCameraReservations[preparation.reservation.token]
                    == preparation.reservation else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
        } catch {
            try? await store.delete(id: session.id, ownerUserID: identity.userID)
            clearSessionVisibilityState(for: session.id)
            throw error
        }

        sessions.insert(session, at: 0)
        pathsBySessionID[session.id] = paths
        recordedPreparations[session.id] = preparation
        clearRecordingPresentation()
        let wasLeftBeforePersistence = pendingSessionVisibility.removeValue(
            forKey: session.id
        ) == false
        if !wasLeftBeforePersistence { visibleSessionID = session.id }
        let promoted = await promoteCameraReservation(preparation.reservation, to: session.id)
        let currentIdentity = await userCore.currentIdentity()
        guard promoted, currentIdentity == identity else {
            await apply(await scheduler.logout())
            await rollbackRecordedProvisional(session, ownerUserID: identity.userID)
            throw AnalysisSessionCoordinatorError.staleUser
        }
        return session.id
    }

    private func releaseCameraReservationAfterProvisionalFailure(
        _ reservation: AnalysisCameraReservation
    ) async {
        let task = enqueueSchedulerOperation { coordinator in
            guard coordinator.removeIssuedCameraReservation(reservation) else { return }
            if coordinator.cameraReservation == reservation {
                coordinator.cameraReservation = nil
            }
            guard await coordinator.userCore.currentIdentity() == reservation.identity else {
                await coordinator.apply(await coordinator.scheduler.logout())
                return
            }
            await coordinator.apply(
                await coordinator.scheduler.cancelCameraReservation(token: reservation.token)
            )
        }
        await task.value
    }

    func resumeAnalysis(sessionID: UUID) {
        if session(id: sessionID)?.state == .failed {
            retrySession(sessionID)
        } else {
            enterSession(sessionID)
        }
    }

    func beginCameraReservation() async -> AnalysisCameraReservation? {
        guard let identity = await userCore.currentAccountWriteIdentity() else { return nil }
        return await beginCameraReservation(
            requestID: implicitCameraRequestID,
            expectedIdentity: identity
        )
    }

    func beginCameraReservation(
        expectedIdentity identity: UserSessionIdentity
    ) async -> AnalysisCameraReservation? {
        await beginCameraReservation(
            requestID: implicitCameraRequestID,
            expectedIdentity: identity
        )
    }

    func beginCameraReservation(
        requestID: UUID,
        expectedIdentity identity: UserSessionIdentity
    ) async -> AnalysisCameraReservation? {
        guard await userCore.currentIdentity() == identity else { return nil }
        var result: AnalysisCameraReservation?
        let task = enqueueSchedulerOperation { coordinator in
            guard await coordinator.userCore.currentIdentity() == identity else { return }
            if let current = coordinator.cameraReservation,
               current.identity != identity {
                coordinator.cameraReservation = nil
                coordinator.issuedCameraReservations.removeAll()
                coordinator.cameraReservationsByRequestID.removeAll()
                await coordinator.apply(await coordinator.scheduler.logout())
            }
            if let existing = coordinator.cameraReservationsByRequestID[requestID],
               existing.identity == identity,
               coordinator.issuedCameraReservations[existing.token] == existing {
                result = existing
                return
            }
            coordinator.cameraReservationsByRequestID[requestID] = nil
            let start = await coordinator.scheduler.beginCameraReservation(requestID: requestID)
            let reservation = AnalysisCameraReservation(
                token: start.token,
                identity: identity
            )
            coordinator.cameraReservation = reservation
            coordinator.issuedCameraReservations[reservation.token] = reservation
            coordinator.cameraReservationsByRequestID[requestID] = reservation
            await coordinator.apply(start.directives)
            guard await coordinator.userCore.currentIdentity() == identity,
                  coordinator.cameraReservation == reservation else {
                if coordinator.cameraReservation == reservation {
                    coordinator.cameraReservation = nil
                }
                coordinator.issuedCameraReservations.removeAll()
                coordinator.cameraReservationsByRequestID.removeAll()
                await coordinator.apply(await coordinator.scheduler.logout())
                return
            }
            result = reservation
        }
        await task.value
        return result
    }

    func cancelCameraReservation(_ reservation: AnalysisCameraReservation) {
        enqueueSchedulerOperation { coordinator in
            guard coordinator.removeIssuedCameraReservation(reservation) else { return }
            if coordinator.cameraReservation == reservation {
                coordinator.cameraReservation = nil
            }
            guard await coordinator.userCore.currentIdentity() == reservation.identity else {
                await coordinator.apply(await coordinator.scheduler.logout())
                return
            }
            await coordinator.apply(
                await coordinator.scheduler.cancelCameraReservation(token: reservation.token)
            )
        }
    }

    @discardableResult
    func promoteCameraReservation(
        _ reservation: AnalysisCameraReservation,
        to sessionID: UUID
    ) async -> Bool {
        var promoted = false
        let task = enqueueSchedulerOperation { coordinator in
            guard coordinator.issuedCameraReservations[reservation.token] == reservation else {
                return
            }
            guard await coordinator.userCore.currentIdentity() == reservation.identity else {
                coordinator.issuedCameraReservations.removeAll()
                coordinator.cameraReservationsByRequestID.removeAll()
                coordinator.cameraReservation = nil
                await coordinator.apply(await coordinator.scheduler.logout())
                return
            }
            guard let session = coordinator.session(id: sessionID),
                  session.ownerUserID == reservation.identity.userID,
                  session.state != .completed else {
                _ = coordinator.removeIssuedCameraReservation(reservation)
                if coordinator.cameraReservation == reservation {
                    coordinator.cameraReservation = nil
                }
                await coordinator.apply(
                    await coordinator.scheduler.cancelCameraReservation(
                        token: reservation.token
                    )
                )
                return
            }
            _ = coordinator.removeIssuedCameraReservation(reservation)
            if coordinator.cameraReservation == reservation {
                coordinator.cameraReservation = nil
            }
            let directives = await coordinator.scheduler.promoteCameraReservation(
                token: reservation.token,
                to: sessionID
            )
            await coordinator.recordedPromotionApplicationPreparation()
            await coordinator.apply(directives)
            guard await coordinator.userCore.currentIdentity() == reservation.identity,
                  let promotedSession = coordinator.session(id: sessionID),
                  promotedSession.ownerUserID == reservation.identity.userID else {
                await coordinator.apply(await coordinator.scheduler.logout())
                return
            }
            promoted = true
        }
        await task.value
        return promoted
    }

    private func rollbackRecordedProvisional(
        _ session: AnalysisSession,
        ownerUserID: String
    ) async {
        try? await store.delete(id: session.id, ownerUserID: ownerUserID)
        recordedPreparations[session.id] = nil
        thumbnailTasks.removeValue(forKey: session.id)?.cancel()
        sessions.removeAll { $0.id == session.id }
        pathsBySessionID[session.id] = nil
        thumbnailRevisions[session.id] = nil
        clearSessionVisibilityState(for: session.id)
    }

    func enterSession(_ id: UUID) {
        pendingSessionVisibility[id] = true
        visibleSessionID = id
        enqueueSchedulerOperation { coordinator in
            guard let session = coordinator.session(id: id), session.state != .completed else {
                return
            }
            coordinator.pendingSessionVisibility[id] = nil
            guard let writeIdentity = await coordinator.userCore.currentAccountWriteIdentity(),
                  writeIdentity.userID == session.ownerUserID else {
                return
            }
            let directives = session.state == .failed
                ? await coordinator.scheduler.enterFailedPriority(id)
                : await coordinator.scheduler.enter(id)
            await coordinator.apply(directives)
        }
    }

    func retrySession(_ id: UUID) {
        enqueueSchedulerOperation { coordinator in
            guard let identity = await coordinator.userCore.currentAccountWriteIdentity(),
                  coordinator.session(id: id)?.ownerUserID == identity.userID,
                  coordinator.session(id: id)?.state == .failed else { return }
            await coordinator.apply(await coordinator.scheduler.retryFailedPriority(id))
        }
    }

    func consumeRecordingFailurePresentation(for sessionID: UUID) async -> CameraToast? {
        guard recordingFailureSessionID == sessionID else { return nil }
        return await consumeRecordingPresentation(for: sessionID)
    }

    func consumeRecordingPresentation(for sessionID: UUID) async -> CameraToast? {
        guard recordingPresentationSessionID == sessionID,
              let toast = recordingPresentationToast,
              let identity = recordingPresentationIdentity else { return nil }
        let currentIdentity = await userCore.currentIdentity()
        let isCurrentEvent = recordingPresentationSessionID == sessionID
            && recordingPresentationToast == toast
            && recordingPresentationIdentity == identity
        guard isCurrentEvent, currentIdentity == identity else {
            if isCurrentEvent { clearRecordingPresentation() }
            return nil
        }
        if toast != .recordingFailed {
            guard self.session(id: sessionID)?.ownerUserID == identity.userID else {
                clearRecordingPresentation()
                return nil
            }
        }
        clearRecordingPresentation()
        return toast
    }

    func currentPhotoLibraryAuthorization() -> PhotoLibraryAuthorization {
        photoLibraryAuthorization()
    }

    func openSettingsForRetry(_ sessionID: UUID) {
        guard let session = session(id: sessionID),
              session.state == .failed,
              session.resolvedSourceAvailability == .photoAsset,
              let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        settingsURLOpener(settingsURL)
    }

    func waitForThumbnailPersistence(sessionID: UUID) async {
        guard let task = thumbnailTasks[sessionID] else { return }
        await task.value
        thumbnailTasks[sessionID] = nil
    }

    func waitForAnalysisWorker(sessionID: UUID) async {
        await schedulerCommandTask?.value
        let workerTasks = [activeWorker, drainingWorker].compactMap { worker in
            worker?.lease.sessionID == sessionID ? worker?.task : nil
        }
        for workerTask in workerTasks {
            await workerTask.value
        }
    }

    func analysisTaskToken(sessionID: UUID) -> UUID? {
        guard activeWorker?.lease.sessionID == sessionID else { return nil }
        return activeWorker?.lease.token
    }

    func waitForScheduling() async {
        await schedulerCommandTask?.value
    }

#if DEBUG
    func replaceAnalysisWorkerForTesting(
        sessionID: UUID,
        operation: @escaping @Sendable () async -> Void
    ) async -> (token: UUID, previousTask: Task<Void, Never>) {
        let previous = activeWorker!
        let lease = await scheduler.replaceCurrentLeaseForTesting(previous.lease)!
        let task = Task { [weak self] in
            await operation()
            guard let self, self.activeWorker?.lease == lease else { return }
            self.activeWorker = nil
            _ = await self.scheduler.logout()
        }
        activeWorker = ActiveWorker(lease: lease, task: task)
        return (lease.token, previous.task)
    }
#endif

    func leaveSession(_ id: UUID, destination: SessionLeaveDestination) {
        guard destination == .home else { return }
        if session(id: id) == nil { pendingSessionVisibility[id] = false }
        if visibleSessionID == id { visibleSessionID = nil }
        guard session(id: id)?.state == .failed else { return }
        enqueueSchedulerOperation { coordinator in
            await coordinator.apply(await coordinator.scheduler.releaseFailedPriority(id))
        }
    }

    func session(id: UUID) -> AnalysisSession? {
        sessions.first { $0.id == id }
    }

    func deletionRequest(
        for sessionID: UUID,
        identity: UserSessionIdentity
    ) async -> AnalysisSessionDeletionRequest? {
        guard await userCore.currentIdentity() == identity,
              session(id: sessionID)?.ownerUserID == identity.userID else {
            return nil
        }
        return AnalysisSessionDeletionRequest(id: sessionID, identity: identity)
    }

    func deleteSession(_ request: AnalysisSessionDeletionRequest) async throws {
        let result: Result<Void, any Error> = await withCheckedContinuation { continuation in
            enqueueSchedulerOperation { coordinator in
                do {
                    try await coordinator.performSessionDeletion(request)
                    continuation.resume(returning: .success(()))
                } catch {
                    continuation.resume(returning: .failure(error))
                }
            }
        }
        try result.get()
    }

    func thumbnailRevision(for sessionID: UUID) -> UInt64 {
        thumbnailRevisions[sessionID, default: 0]
    }

    #if DEBUG
    var pendingSessionDeletionFenceCount: Int {
        startInstallationGenerations.count
    }

    func installUIValidationFixture(
        session: AnalysisSession,
        paths: AnalysisSessionPaths
    ) {
        sessions = [session]
        pathsBySessionID = [session.id: paths]
    }
    #endif

    func consumeCompletedSessionID() -> UUID? {
        defer { completedSessionID = nil }
        return completedSessionID
    }

    func pauseForBackground() {
        isApplicationForeground = false
        foregroundGeneration &+= 1
    }

    func resumeAfterBackground() {
        isApplicationForeground = true
    }

    func pauseForLogout() async {
        let task = enqueueSchedulerOperation { coordinator in
            await coordinator.prepareForLogout()
            coordinator.clearPublishedAccountState()
        }
        await task.value
    }

    func pauseForRetiredLogout(capturedIdentity: UserSessionIdentity) async {
        let task = enqueueSchedulerOperation { coordinator in
            await coordinator.prepareForLogout(
                retiredIdentity: capturedIdentity
            )
            guard await coordinator.identityIsAuthorized(
                capturedIdentity,
                allowsRetiredLogout: true
            ) else { return }
            coordinator.clearPublishedAccountState()
        }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func identityDidDisappear() async {
        await pauseForLogout()
    }

    func hidePublishedAccountState() {
        clearPublishedAccountState()
    }

    func deleteAccountData(target: AnalysisAccountCleanupTarget) async throws {
        await schedulerCommandTask?.value
        await prepareForLogout()
        try await store.deleteAccountData(target: target)
        sessions.removeAll {
            AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0.ownerUserID) == target
        }
        let remainingIDs = Set(sessions.map(\.id))
        pathsBySessionID = pathsBySessionID.filter { remainingIDs.contains($0.key) }
        thumbnailRevisions = thumbnailRevisions.filter { remainingIDs.contains($0.key) }
    }

    @discardableResult
    private func enqueueSchedulerOperation(
        _ operation: @escaping @MainActor (AnalysisSessionCoordinator) async -> Void
    ) -> Task<Void, Never> {
        let previous = schedulerCommandTask
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { return }
            await operation(self)
        }
        schedulerCommandTask = task
        return task
    }

    private func performSessionDeletion(
        _ request: AnalysisSessionDeletionRequest
    ) async throws {
        guard await userCore.currentIdentity() == request.identity,
              session(id: request.id)?.ownerUserID == request.identity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        retiringSessionIDs.insert(request.id)
        sessionPublicationGeneration &+= 1
        startInstallationGenerations[request.id, default: 0] &+= 1
        var deletionCommitted = false
        defer {
            if !deletionCommitted {
                startInstallationGenerations[request.id, default: 0] &+= 1
                retiringSessionIDs.remove(request.id)
            }
        }

        let workerTasks = [activeWorker, drainingWorker].compactMap { worker in
            worker?.lease.sessionID == request.id ? worker?.task : nil
        }
        await apply(await scheduler.retire(request.id))
        await waitForStartValidations(sessionID: request.id)
        for workerTask in workerTasks {
            await workerTask.value
        }
        await waitForStartValidations(sessionID: request.id)
        let workersCreatedDuringRetirement = [activeWorker, drainingWorker].compactMap { worker in
            worker?.lease.sessionID == request.id ? worker?.task : nil
        }
        for workerTask in workersCreatedDuringRetirement {
            await workerTask.value
        }
        await waitForStartValidations(sessionID: request.id)

        await recordingFinalizationRegistry.waitUntilSettled(
            sessionID: request.id,
            ownerUserID: request.identity.userID
        )

        if let thumbnailTask = thumbnailTasks.removeValue(forKey: request.id) {
            thumbnailTask.cancel()
            thumbnailTaskWaitObservation(.beforeAwait)
            await thumbnailTask.value
            thumbnailTaskWaitObservation(.afterAwait)
        }

        guard await userCore.currentIdentity() == request.identity,
              let target = session(id: request.id),
              target.ownerUserID == request.identity.userID,
              let paths = pathsBySessionID[request.id] else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        let thumbnailKey = target.cardThumbnailFileName.map {
            AnalysisSessionThumbnailKey(
                url: paths.thumbnails.appendingPathComponent($0),
                revision: thumbnailRevisions[request.id, default: 0]
            )
        }

        do {
            try await store.delete(id: request.id, ownerUserID: request.identity.userID)
        } catch {
            await waitForStartValidations(sessionID: request.id)
            retiringSessionIDs.remove(request.id)
            startInstallationGenerations[request.id] = nil
            deletionCommitted = true
            throw error
        }
        await waitForStartValidations(sessionID: request.id)
        retiringSessionIDs.remove(request.id)
        startInstallationGenerations[request.id] = nil
        deletionCommitted = true

        sessions.removeAll { $0.id == request.id }
        pathsBySessionID[request.id] = nil
        thumbnailRevisions[request.id] = nil
        recordedPreparations[request.id] = nil
        clearSessionVisibilityState(for: request.id)
        if completedSessionID == request.id { completedSessionID = nil }
        if recordingPresentationSessionID == request.id { clearRecordingPresentation() }
        if let thumbnailKey { thumbnailImageCache.remove(thumbnailKey) }
    }

    private func apply(_ directives: [AnalysisSchedulerDirective]) async {
        for directive in directives {
            switch directive {
            case .cancel(let lease):
                if pendingStartLease == lease {
                    pendingStartLease = nil
                    await apply(
                        await scheduler.workerStopped(
                            lease,
                            discardingSession: retiringSessionIDs.contains(lease.sessionID)
                        )
                    )
                    continue
                }
                if activeWorker?.lease == lease {
                    activeWorker?.task.cancel()
                    continue
                }
                guard drainingWorker?.lease != lease else { continue }
                await apply(
                    await scheduler.workerStopped(
                        lease,
                        discardingSession: retiringSessionIDs.contains(lease.sessionID)
                    )
                )
            case .start(let lease):
                guard await validateStartInstallation(lease) else { continue }
                guard activeWorker == nil, drainingWorker == nil else {
                    pendingStartLease = lease
                    continue
                }
                pendingStartLease = nil
                startWorker(lease)
            }
        }
    }

    private func startWorker(_ lease: AnalysisExecutionLease) {
        guard activeWorker == nil, drainingWorker == nil else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.runSession(lease: lease)
        }
        activeWorker = ActiveWorker(lease: lease, task: task)
    }

    private func completeWorkerHandoff(_ drainingLease: AnalysisExecutionLease) async {
        guard drainingWorker?.lease == drainingLease else { return }
        while activeWorker == nil, let lease = pendingStartLease {
            pendingStartLease = nil
            let isCurrent = await validateStartInstallation(lease)
            guard drainingWorker?.lease == drainingLease else { return }
            guard isCurrent, pendingStartLease == nil else { continue }
            drainingWorker = nil
            startWorker(lease)
            return
        }
        drainingWorker = nil
    }

    private func validateStartInstallation(
        _ lease: AnalysisExecutionLease
    ) async -> Bool {
        let sessionID = lease.sessionID
        let generation = startInstallationGenerations[sessionID, default: 0]
        startValidationCounts[sessionID, default: 0] += 1

        let isCurrent = await workerStartValidation(scheduler, lease)
        let isFenced = startInstallationGenerations[sessionID, default: 0] != generation
            || retiringSessionIDs.contains(sessionID)
        if isFenced {
            await apply(
                await scheduler.workerStopped(
                    lease,
                    discardingSession: retiringSessionIDs.contains(sessionID)
                )
            )
        }

        finishStartValidation(sessionID: sessionID)
        return isCurrent && !isFenced
    }

    private func finishStartValidation(sessionID: UUID) {
        let remaining = startValidationCounts[sessionID, default: 1] - 1
        guard remaining == 0 else {
            startValidationCounts[sessionID] = remaining
            return
        }
        startValidationCounts[sessionID] = nil
        startValidationWaiters.removeValue(forKey: sessionID)?.forEach { $0.resume() }
    }

    private func waitForStartValidations(sessionID: UUID) async {
        guard startValidationCounts[sessionID, default: 0] > 0 else { return }
        await withCheckedContinuation { continuation in
            startValidationWaiters[sessionID, default: []].append(continuation)
        }
    }

    private func prepareForLogout(
        retiredIdentity: UserSessionIdentity? = nil
    ) async {
        if let retiredIdentity {
            guard await identityIsAuthorized(
                retiredIdentity,
                allowsRetiredLogout: true
            ) else { return }
        }
        recordedPreparations.removeAll()
        let checkpointIdentity: UserSessionIdentity?
        if let retiredIdentity {
            checkpointIdentity = retiredIdentity
        } else {
            checkpointIdentity = await userCore.currentIdentity()
        }
        if let worker = activeWorker,
           await scheduler.isCurrent(worker.lease),
           let identity = checkpointIdentity {
            if let retiredIdentity {
                guard await identityIsAuthorized(
                    retiredIdentity,
                    allowsRetiredLogout: true
                ) else { return }
            }
            await persistPausedCheckpointUntilDurable(
                sessionID: worker.lease.sessionID,
                capturedIdentity: identity,
                lease: worker.lease,
                allowsRetiredLogout: retiredIdentity != nil
            )
        }
        if let retiredIdentity {
            guard await identityIsAuthorized(
                retiredIdentity,
                allowsRetiredLogout: true
            ) else { return }
        }
        cameraReservation = nil
        issuedCameraReservations.removeAll()
        cameraReservationsByRequestID.removeAll()
        let directives = await scheduler.logout()
        pendingStartLease = nil
        await apply(directives)
        visibleSessionID = nil
        pendingSessionVisibility.removeAll()
        completedSessionID = nil
    }

    private func clearPublishedAccountState() {
        sessions = []
        pathsBySessionID = [:]
        thumbnailRevisions = [:]
        visibleSessionID = nil
        pendingSessionVisibility.removeAll()
        completedSessionID = nil
        clearRecordingPresentation()
    }

    private func runSession(lease: AnalysisExecutionLease) async {
        let outcome = await executeSession(lease: lease)
        await finishWorker(lease: lease, outcome: outcome)
    }

    private func executeSession(lease: AnalysisExecutionLease) async -> WorkerOutcome {
        let sessionID = lease.sessionID
        guard let identity = await userCore.currentIdentity(),
              var session = session(id: sessionID),
              let paths = pathsBySessionID[sessionID],
              session.ownerUserID == identity.userID,
              await isCurrentWorker(lease) else {
            return .released
        }

        let hasRecordedPreparation = recordedPreparations[sessionID] != nil
        var interruptedRecordingDraft = hasRecordedPreparation
            ? nil
            : unresolvedRecordingDraft(for: session, paths: paths)
        let interruptedRecordingIdentity = interruptedRecordingDraft.map {
            UserSessionIdentity(
                userID: $0.ownerUserID,
                generation: $0.finalizationOwnerGeneration
            )
        }
        let hasInterruptedRecordedPreparation = interruptedRecordingDraft != nil
        var analysisStarted = session.resolvedSourceAvailability == .localFile
            && !hasRecordedPreparation
            && !hasInterruptedRecordedPreparation
        var progressPipeline: OrderedAnalysisProgressPipeline?
        var commitGate: AnalysisCommitGate?
        do {
            if let draft = interruptedRecordingDraft,
               draft.userSessionGeneration != identity.generation {
                interruptedRecordingDraft = try await store.adoptRecordingDraft(
                    draft,
                    expectedIdentity: identity
                )
                guard await userCore.currentIdentity() == identity,
                      await isCurrentWorker(lease),
                      self.session(id: sessionID) == session else {
                    throw AnalysisSessionCoordinatorError.staleUser
                }
            }
            if session.state == .failed {
                try cleanupCurrentAttemptArtifacts(sessionID: sessionID)
                session = Self.checkpointed(session, state: .paused)
                try await persistAndReplace(
                    session,
                    capturedIdentity: identity,
                    lease: lease
                )
            }
            session.state = .active
            session.failureKind = nil
            session.errorMessage = nil
            if session.resolvedSourceAvailability == .localFile,
               !hasRecordedPreparation,
               !hasInterruptedRecordedPreparation,
               session.overallFraction < 0.20 {
                session.phase = .detectingBallHits
                session.stageName = TennisVideoAnalysisStage.detectingBallHits.title
                session.stageFraction = 0
                session.overallFraction = 0.20
            }
            try await persistAndReplace(
                session,
                capturedIdentity: identity,
                lease: lease
            )
            if let recordedPreparation = recordedPreparations[sessionID] {
                session = try await prepareRecordedSource(
                    preparation: recordedPreparation,
                    session: session,
                    paths: paths,
                    identity: identity,
                    lease: lease
                )
                try await waitForRecordedAnalysisStart(
                    expectedSession: session,
                    capturedIdentity: identity,
                    lease: lease
                )
            } else if let interruptedRecordingDraft {
                session = try await prepareInterruptedRecordedSource(
                    draft: interruptedRecordingDraft,
                    recordingIdentity: interruptedRecordingIdentity ?? identity,
                    session: session,
                    paths: paths,
                    identity: identity,
                    lease: lease
                )
                try await waitForRecordedAnalysisStart(
                    expectedSession: session,
                    capturedIdentity: identity,
                    lease: lease
                )
            } else if session.resolvedSourceAvailability == .photoAsset {
                session = try await prepareSource(
                    session: session,
                    paths: paths,
                    identity: identity,
                    lease: lease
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
                    lease: lease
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
                                lease: lease
                            )
                        }
                    }
                )
            )
            try await gate.requireCommitted()
            return .completed
        } catch {
            var workerError: any Error = error
            if let commitGate {
                do {
                    if try await commitGate.resolveClaimed() {
                        return self.session(id: sessionID)?.state == .completed
                            ? .completed
                            : .released
                    }
                } catch {
                    workerError = error
                }
            }
            if workerError is CancellationError
                || isWorkerCancelled(lease) {
                await progressPipeline?.cancelAndDrain()
                guard await cleanupCurrentAttemptArtifactsUntilSuccessful(
                    sessionID: sessionID,
                    lease: lease
                ) else { return .released }
                await persistPausedCheckpointUntilDurable(
                    sessionID: sessionID,
                    capturedIdentity: identity,
                    lease: lease,
                    allowCancelled: true
                )
                return .stopped
            }
            if let preparationError = workerError as? RecordedSourcePreparationError,
               !preparationError.isRecoverable {
                do {
                    try await discardUnrecoverableRecording(
                        sessionID: sessionID,
                        capturedIdentity: identity,
                        lease: lease
                    )
                    return .released
                } catch {
                    workerError = error
                }
            }
            if workerError as? RecordedSourcePreparationError == .writerFinalizationFailed {
                recordedPreparations[sessionID] = nil
            }
            if workerError as? RecordedSourcePreparationError == .writerFinalizationExpired,
               let preparation = recordedPreparations[sessionID] {
                recordedPreparations[sessionID] = preparation.withoutFinalizationLease()
            }
            if workerError as? AnalysisSessionCoordinatorError == .staleUser
                || workerError as? AnalysisSessionStoreError == .staleWrite
                || workerError as? AnalysisSessionPersistenceError == .candidateRestored {
                await progressPipeline?.cancelAndDrain()
                return .released
            }
            if let progressPipeline {
                do {
                    try await progressPipeline.closeAndDrain()
                } catch {
                    workerError = error
                }
            }
            await persistFailureUntilDurable(
                workerError,
                analysisStarted: analysisStarted,
                sessionID: sessionID,
                capturedIdentity: identity,
                lease: lease
            )
            return self.session(id: sessionID)?.state == .failed ? .failed : .released
        }
    }

    private func finishWorker(
        lease: AnalysisExecutionLease,
        outcome: WorkerOutcome
    ) async {
        guard let worker = activeWorker, worker.lease == lease else { return }
        activeWorker = nil
        drainingWorker = worker
        await workerHandoffPreparation(lease)

        let directives: [AnalysisSchedulerDirective]
        switch outcome {
        case .stopped:
            directives = await scheduler.workerStopped(lease)
        case .completed, .released:
            let released = await scheduler.completed(lease)
            directives = await scheduler.isCurrent(lease)
                ? await scheduler.workerStopped(lease, discardingSession: true)
                : released
        case .failed:
            let failed = await scheduler.failed(
                lease,
                pageVisible: visibleSessionID == lease.sessionID
            )
            directives = await scheduler.isCurrent(lease)
                ? await scheduler.workerStopped(lease)
                : failed
        }
        await apply(directives)

        if outcome == .completed,
           visibleSessionID == lease.sessionID,
           let completed = session(id: lease.sessionID),
           !completed.clips.isEmpty {
            completedSessionID = lease.sessionID
        }
        await completeWorkerHandoff(lease)
    }

    private func prepareRecordedSource(
        preparation: CameraUploadPreparation,
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        identity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws -> AnalysisSession {
        let draftPaths = preparation.draftPaths
        let validationURL = fileManager.fileExists(atPath: draftPaths.output.path)
            ? draftPaths.output
            : paths.source
        let prepared = try await prepareRecordedFinalization(
            outputURL: validationURL,
            handle: preparation.finalizationHandle,
            transferredLease: preparation.finalizationLease
        )
        let updated = try await formalizeRecordedSource(
            prepared,
            draft: draftPaths.draft,
            inputURL: draftPaths.output,
            session: session,
            paths: paths,
            identity: identity,
            lease: lease
        )
        if preparation.terminalEvent.toast == .recordingStoppedIfValidOtherwiseRecordingFailed {
            try await publishRecordingStopped(
                for: updated,
                capturedIdentity: identity,
                lease: lease
            )
        }
        return updated
    }

    private func prepareInterruptedRecordedSource(
        draft: RecordingDraft,
        recordingIdentity: UserSessionIdentity,
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        identity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws -> AnalysisSession {
        guard draft.userSessionGeneration == identity.generation else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        let inputURL = paths.directory.appendingPathComponent(draft.outputFileName)
        let validationURL = fileManager.fileExists(atPath: inputURL.path)
            ? inputURL
            : paths.source
        let prepared: PreparedRecordedSource
        if let handle = await recordingFinalizationRegistry.handle(
            sessionID: session.id,
            recordingIdentity: recordingIdentity,
            requestingIdentity: identity
        ) {
            prepared = try await prepareRecordedFinalization(
                outputURL: validationURL,
                handle: handle,
                transferredLease: nil
            )
        } else {
            prepared = try await recordedSourcePreparationService.prepareFinalizedFile(
                outputURL: validationURL
            )
        }
        return try await formalizeRecordedSource(
            prepared,
            draft: draft,
            inputURL: inputURL,
            session: session,
            paths: paths,
            identity: identity,
            lease: lease
        )
    }

    private func prepareRecordedFinalization(
        outputURL: URL,
        handle: RecordingFinalizationHandle,
        transferredLease: RecordingFinalizationBackgroundLease?
    ) async throws -> PreparedRecordedSource {
        let outcome = try await awaitRecordedFinalization(
            handle,
            transferredLease: transferredLease
        )
        return try await recordedSourcePreparationService.prepare(
            outputURL: outputURL,
            finalizationOutcome: outcome
        )
    }

    private func awaitRecordedFinalization(
        _ handle: RecordingFinalizationHandle,
        transferredLease: RecordingFinalizationBackgroundLease?
    ) async throws -> RecordingFinalizationOutcome {
        if handle.isCompleted {
            if transferredLease?.isExpired == true {
                throw RecordedSourcePreparationError.writerFinalizationExpired
            }
            transferredLease?.writerSettled()
            return try await recordedSourcePreparationService.awaitFinalization(handle)
        }
        let task = Task {
            try await recordedSourcePreparationService.awaitFinalization(handle)
        }
        let lease = transferredLease ?? RecordingFinalizationBackgroundLease(
            handle: handle,
            backgroundTasks: recordingFinalizationBackgroundTasks
        )
        let attached = lease.attachExpirationHandler { task.cancel() }
        defer { lease.detachExpirationHandler() }
        guard attached else {
            throw RecordedSourcePreparationError.writerFinalizationExpired
        }
        do {
            let outcome = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            lease.writerSettled()
            return outcome
        } catch is CancellationError where lease.isExpired {
            throw RecordedSourcePreparationError.writerFinalizationExpired
        } catch {
            throw error
        }
    }

    private func formalizeRecordedSource(
        _ prepared: PreparedRecordedSource,
        draft: RecordingDraft,
        inputURL: URL,
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        identity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws -> AnalysisSession {
        guard await userCore.currentIdentity() == identity,
              await isCurrentWorker(lease),
              let current = self.session(id: session.id),
              current.ownerUserID == identity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        do {
            let metadata = PreparedVideoSource(
                temporaryURL: paths.source,
                duration: prepared.duration,
                byteCount: prepared.byteCount,
                modificationDate: prepared.modificationDate
            )
            let updated = Self.installing(metadata, in: current, state: .active)
            await persistencePreparation(current, updated)
            guard await userCore.currentIdentity() == identity,
                  await isCurrentWorker(lease),
                  !isWorkerCancelled(lease),
                  self.session(id: session.id) == current,
                  draft.userSessionGeneration == identity.generation else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            try await store.finalizeRecordedSourceByMoving(
                inputURL,
                correctedSession: updated,
                replacing: current,
                expectedIdentity: identity,
                removeRecordingDraft: false
            )
            guard await userCore.currentIdentity() == identity,
                  await isCurrentWorker(lease),
                  !isWorkerCancelled(lease),
                  let index = sessions.firstIndex(where: { $0 == current }) else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            sessions[index] = updated
            recordedPreparations[session.id] = nil
            startRecordedThumbnail(
                session: updated,
                paths: paths,
                requestedTime: prepared.thumbnailTime,
                identity: identity
            )
            return updated
        } catch {
            if let durable = try? await store.load(
                id: current.id,
                ownerUserID: identity.userID
            ), await userCore.currentIdentity() == identity,
               await isCurrentWorker(lease),
               self.session(id: current.id) == current {
                replace(durable)
            }
            if VideoSourcePreparationService.isCapacityError(error) {
                throw VideoSourcePreparationError.insufficientStorage
            }
            throw error
        }
    }

    private func startRecordedThumbnail(
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        requestedTime: CMTime,
        identity: UserSessionIdentity
    ) {
        guard let fileName = session.cardThumbnailFileName else { return }
        let generate = recordedThumbnailGeneration
        let task = Task { [weak self] in
            defer { self?.thumbnailTasks[session.id] = nil }
            guard let self,
                  await self.userCore.currentIdentity() == identity,
                  self.session(id: session.id)?.ownerUserID == identity.userID else {
                return
            }
            do {
                try await generate(
                    paths.source,
                    paths.thumbnails.appendingPathComponent(fileName),
                    requestedTime
                )
            } catch {
                return
            }
            guard await self.userCore.currentIdentity() == identity,
                  self.session(id: session.id)?.ownerUserID == identity.userID else {
                return
            }
            let destination = paths.thumbnails.appendingPathComponent(fileName)
            let revision = (self.thumbnailRevisions[session.id] ?? 0) &+ 1
            _ = await self.thumbnailImageCache.prepare(
                AnalysisSessionThumbnailKey(url: destination, revision: revision)
            )
            guard !Task.isCancelled,
                  await self.userCore.currentIdentity() == identity,
                  self.session(id: session.id)?.ownerUserID == identity.userID else {
                return
            }
            self.thumbnailRevisions[session.id] = revision
        }
        thumbnailTasks[session.id] = task
    }

    private func publishRecordingStopped(
        for expectedSession: AnalysisSession,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        guard await isCurrentWorker(lease),
              !isWorkerCancelled(lease),
              session(id: expectedSession.id) == expectedSession,
              expectedSession.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        guard await userCore.currentIdentity() == capturedIdentity,
              !isWorkerCancelled(lease),
              session(id: expectedSession.id) == expectedSession else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        recordingPresentationToast = .recordingStopped
        recordingPresentationIdentity = capturedIdentity
        recordingPresentationSessionID = expectedSession.id
    }

    private func clearRecordingPresentation() {
        recordingPresentationSessionID = nil
        recordingPresentationToast = nil
        recordingPresentationIdentity = nil
    }

    private func waitForRecordedAnalysisStart(
        expectedSession: AnalysisSession,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        while true {
            while !isApplicationForeground {
                try await Task.sleep(for: .milliseconds(50))
                try Task.checkCancellation()
            }
            let generation = foregroundGeneration
            await recordedAnalysisStartPreparation()
            try Task.checkCancellation()
            guard await userCore.currentIdentity() == capturedIdentity,
                  await isCurrentWorker(lease) else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            guard !isWorkerCancelled(lease),
                  expectedSession.ownerUserID == capturedIdentity.userID,
                  session(id: expectedSession.id) == expectedSession else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            guard isApplicationForeground,
                  foregroundGeneration == generation else { continue }
            return
        }
    }

    private func discardUnrecoverableRecording(
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              await isCurrentWorker(lease),
              session(id: sessionID)?.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        try await store.delete(id: sessionID, ownerUserID: capturedIdentity.userID)
        recordedPreparations[sessionID] = nil
        thumbnailTasks.removeValue(forKey: sessionID)?.cancel()
        sessions.removeAll { $0.id == sessionID }
        pathsBySessionID[sessionID] = nil
        thumbnailRevisions[sessionID] = nil
        clearSessionVisibilityState(for: sessionID)
        recordingPresentationToast = .recordingFailed
        recordingPresentationIdentity = capturedIdentity
        recordingPresentationSessionID = sessionID
    }

    private func removeIssuedCameraReservation(
        _ reservation: AnalysisCameraReservation
    ) -> Bool {
        guard issuedCameraReservations.removeValue(forKey: reservation.token)
            == reservation else { return false }
        if let requestID = cameraReservationsByRequestID.first(where: {
            $0.value == reservation
        })?.key {
            cameraReservationsByRequestID[requestID] = nil
        }
        return true
    }

    private func clearSessionVisibilityState(for sessionID: UUID) {
        pendingSessionVisibility[sessionID] = nil
        if visibleSessionID == sessionID { visibleSessionID = nil }
    }

    private func unresolvedRecordingDraft(
        for session: AnalysisSession,
        paths: AnalysisSessionPaths
    ) -> RecordingDraft? {
        guard session.resolvedSourceAvailability == .localFile,
              session.sourceFileName == "source.mov" else {
            return nil
        }
        let manifest = paths.directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              let draft = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              draft.isValid(sessionID: session.id, ownerUserID: session.ownerUserID) else {
            return nil
        }
        return draft
    }

    private static func recordedPreparationFailed(
        _ session: AnalysisSession
    ) -> AnalysisSession {
        var failed = retainingReliableCounts(session)
        failed.state = .failed
        failed.phase = .preparingVideo
        failed.failureKind = .preparing
        failed.stageName = TennisVideoAnalysisStage.preparingVideo.title
        failed.stageFraction = 0
        failed.overallFraction = 0
        failed.errorMessage = nil
        return failed
    }

    private func prepareSource(
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        identity: UserSessionIdentity,
        lease: AnalysisExecutionLease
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
                            lease: lease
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
              await isCurrentWorker(lease),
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
                  await isCurrentWorker(lease) else {
                throw AnalysisSessionCoordinatorError.staleUser
            }

            var updated = Self.installing(
                prepared,
                in: current,
                state: isWorkerCancelled(lease)
                    ? .paused
                    : .active
            )
            try await persistAndReplace(
                updated,
                capturedIdentity: identity,
                lease: lease,
                allowCancelled: true
            )
            if isWorkerCancelled(lease) {
                if updated.state != .paused {
                    updated = Self.installing(prepared, in: current, state: .paused)
                    try await persistAndReplace(
                        updated,
                        capturedIdentity: identity,
                        lease: lease,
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
            guard await isCurrentWorker(lease) else {
                throw mappedError
            }
            throw mappedError
        }
    }

    private func apply(
        preparationEvent: VideoSourcePreparationEvent,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        guard !isWorkerCancelled(lease) else {
            throw CancellationError()
        }
        guard await userCore.currentIdentity() == capturedIdentity,
              lease.sessionID == sessionID,
              await isCurrentWorker(lease),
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
            lease: lease
        )
    }

    private func apply(
        progress: TennisVideoAnalysisProgress,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        guard progress.stage != .preparingVideo else { return }
        guard !isWorkerCancelled(lease) else {
            throw CancellationError()
        }
        guard await userCore.currentIdentity() == capturedIdentity,
              lease.sessionID == sessionID,
              await isCurrentWorker(lease),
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
            lease: lease
        )
    }

    private func commit(
        result: TennisVideoAnalysisResult,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              lease.sessionID == sessionID,
              await isCurrentWorker(lease),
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
            lease: lease,
            allowCancelled: true
        )
        if let paths = pathsBySessionID[sessionID],
           unresolvedRecordingDraft(for: session, paths: paths) != nil {
            try? await store.removeCommittedRecordingDraft(
                for: session,
                expectedOwnerUserID: capturedIdentity.userID
            )
        }
    }

    private func persistAndReplace(
        _ candidate: AnalysisSession,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease,
        allowCancelled: Bool = false,
        allowsRetiredLogout: Bool = false
    ) async throws {
        guard await identityIsAuthorized(
                  capturedIdentity,
                  allowsRetiredLogout: allowsRetiredLogout
              ),
              lease.sessionID == candidate.id,
              await isCurrentWorker(lease),
              allowCancelled || !isWorkerCancelled(lease),
              let previous = session(id: candidate.id),
              previous.ownerUserID == capturedIdentity.userID,
              candidate.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        await persistencePreparation(previous, candidate)
        guard await identityIsAuthorized(
                  capturedIdentity,
                  allowsRetiredLogout: allowsRetiredLogout
              ),
              await isCurrentWorker(lease),
              allowCancelled || !isWorkerCancelled(lease),
              session(id: candidate.id) == previous else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        try await store.save(
            candidate,
            replacing: previous,
            expectedOwnerUserID: capturedIdentity.userID
        )
        guard await identityIsAuthorized(
                  capturedIdentity,
                  allowsRetiredLogout: allowsRetiredLogout
              ),
              await isCurrentWorker(lease),
              allowCancelled || !isWorkerCancelled(lease),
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
        lease: AnalysisExecutionLease,
        allowCancelled: Bool = false
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              lease.sessionID == sessionID,
              await isCurrentWorker(lease),
              var failed = session(id: sessionID),
              failed.ownerUserID == capturedIdentity.userID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        guard failed.state != .completed else { return }

        failed = Self.retainingReliableCounts(failed)
        failed.state = .failed
        failed.failureKind = Self.failureKind(
            for: error,
            analysisStarted: analysisStarted,
            phase: failed.resolvedPhase
        )
        if failed.failureKind == .preparing {
            failed.phase = .preparingVideo
            failed.stageName = TennisVideoAnalysisStage.preparingVideo.title
        }
        failed.errorMessage = Self.errorMessage(for: error)
        try await persistAndReplace(
            failed,
            capturedIdentity: capturedIdentity,
            lease: lease,
            allowCancelled: allowCancelled
        )
    }

    private func persistFailureUntilDurable(
        _ error: any Error,
        analysisStarted: Bool,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async {
        do {
            try await persistFailure(
                error,
                analysisStarted: analysisStarted,
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                lease: lease,
                allowCancelled: true
            )
            return
        } catch {
            // The retry below retains the lease only while all live ownership fences still match.
        }

        while true {
            guard await ownsTerminalPersistence(
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                lease: lease
            ) else { return }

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

            guard await ownsTerminalPersistence(
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                lease: lease
            ), durable.ownerUserID == capturedIdentity.userID,
               durable.state == .active else { return }

            var failed = Self.retainingReliableCounts(durable)
            failed.state = .failed
            failed.failureKind = Self.failureKind(
                for: error,
                analysisStarted: analysisStarted,
                phase: failed.resolvedPhase
            )
            if failed.failureKind == .preparing {
                failed.phase = .preparingVideo
                failed.stageName = TennisVideoAnalysisStage.preparingVideo.title
            }
            failed.errorMessage = Self.errorMessage(for: error)

            guard await ownsTerminalPersistence(
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                lease: lease
            ) else { return }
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

            guard await ownsTerminalPersistence(
                sessionID: sessionID,
                capturedIdentity: capturedIdentity,
                lease: lease
            ), session(id: sessionID) == durable else {
                await restoreTerminalCandidate(
                    failed,
                    to: durable,
                    ownerUserID: capturedIdentity.userID
                )
                return
            }
            replace(failed)
            return
        }
    }

    private func ownsTerminalPersistence(
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease
    ) async -> Bool {
        guard await userCore.currentIdentity() == capturedIdentity,
              lease.sessionID == sessionID,
              activeWorker?.lease == lease,
              session(id: sessionID)?.ownerUserID == capturedIdentity.userID else {
            return false
        }
        return await scheduler.isCurrent(lease)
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

    private func isCurrentWorker(_ lease: AnalysisExecutionLease) async -> Bool {
        guard activeWorker?.lease == lease else { return false }
        return await scheduler.isCurrent(lease)
    }

    private func isWorkerCancelled(_ lease: AnalysisExecutionLease) -> Bool {
        guard let worker = activeWorker, worker.lease == lease else { return true }
        return worker.task.isCancelled
    }

    private func persistPausedCheckpoint(
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease,
        allowCancelled: Bool = false,
        allowsRetiredLogout: Bool = false
    ) async throws {
        guard lease.sessionID == sessionID,
              await identityIsAuthorized(
                  capturedIdentity,
                  allowsRetiredLogout: allowsRetiredLogout
              ),
              await isCurrentWorker(lease),
              let current = session(id: sessionID),
              current.ownerUserID == capturedIdentity.userID,
              current.state != .completed,
              current.state != .failed else { return }
        try await persistAndReplace(
            Self.checkpointed(current, state: .paused),
            capturedIdentity: capturedIdentity,
            lease: lease,
            allowCancelled: allowCancelled,
            allowsRetiredLogout: allowsRetiredLogout
        )
    }

    private func persistPausedCheckpointUntilDurable(
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity,
        lease: AnalysisExecutionLease,
        allowCancelled: Bool = false,
        allowsRetiredLogout: Bool = false
    ) async {
        while true {
            if allowsRetiredLogout, Task.isCancelled { return }
            guard await identityIsAuthorized(
                      capturedIdentity,
                      allowsRetiredLogout: allowsRetiredLogout
                  ),
                  await isCurrentWorker(lease),
                  let current = session(id: sessionID),
                  current.ownerUserID == capturedIdentity.userID else { return }
            guard current.state == .active else { return }

            do {
                try await persistPausedCheckpoint(
                    sessionID: sessionID,
                    capturedIdentity: capturedIdentity,
                    lease: lease,
                    allowCancelled: allowCancelled,
                    allowsRetiredLogout: allowsRetiredLogout
                )
                return
            } catch {
                // Keep the lease until its owner has a durable non-active checkpoint.
            }

            if allowsRetiredLogout, Task.isCancelled { return }

            do {
                let durable = try await store.load(
                    id: sessionID,
                    ownerUserID: capturedIdentity.userID
                )
                guard await identityIsAuthorized(
                          capturedIdentity,
                          allowsRetiredLogout: allowsRetiredLogout
                      ),
                      await isCurrentWorker(lease) else { return }
                if durable.state != .active { return }
                if durable != current, session(id: sessionID) == current {
                    replace(durable)
                }
            } catch AnalysisSessionStoreError.missingSession {
                return
            } catch {
                // Retry transient load and write failures while this lease still owns the work.
            }
            if allowsRetiredLogout {
                guard await Self.waitForRetiredLogoutRetry() else { return }
            } else {
                await Self.waitForTerminalizationRetry()
            }
        }
    }

    private nonisolated static func waitForRetiredLogoutRetry() async -> Bool {
        do {
            try await Task.sleep(for: .milliseconds(100))
            return true
        } catch {
            return false
        }
    }

    private func identityIsAuthorized(
        _ identity: UserSessionIdentity,
        allowsRetiredLogout: Bool
    ) async -> Bool {
        let currentIdentity = await userCore.currentIdentity()
        return allowsRetiredLogout
            ? currentIdentity == nil || currentIdentity == identity
            : currentIdentity == identity
    }

    private static func checkpointed(
        _ session: AnalysisSession,
        state: AnalysisSessionState
    ) -> AnalysisSession {
        var checkpointed = retainingReliableCounts(session)
        let phase = session.resolvedPhase
        checkpointed.state = state
        checkpointed.phase = phase
        checkpointed.failureKind = nil
        checkpointed.stageFraction = 0
        checkpointed.overallFraction = phase.baseFraction
        checkpointed.errorMessage = nil
        return checkpointed
    }

    private static func retainingReliableCounts(_ session: AnalysisSession) -> AnalysisSession {
        var reliable = session
        switch session.resolvedPhase {
        case .downloadingSource, .preparingVideo, .detectingBallHits:
            reliable.detectedHitCount = session.hits.count
            reliable.detectedClipCount = session.clips.count
        case .creatingClips:
            reliable.detectedClipCount = session.clips.count
        case .generatingSummary, .finalizingResults:
            break
        }
        return reliable
    }

    private static func failureKind(
        for error: any Error,
        analysisStarted: Bool,
        phase: AnalysisPhase
    ) -> AnalysisFailureKind {
        if analysisStarted { return .analysis }
        if error is VideoSourcePreparationError { return .preparing }
        return phase == .downloadingSource ? .download : .preparing
    }

    private func cleanupCurrentAttemptArtifactsUntilSuccessful(
        sessionID: UUID,
        lease: AnalysisExecutionLease
    ) async -> Bool {
        while activeWorker?.lease == lease {
            do {
                try cleanupCurrentAttemptArtifacts(sessionID: sessionID)
                return true
            } catch {
                await Self.waitForTerminalizationRetry()
            }
        }
        return false
    }

    private func cleanupCurrentAttemptArtifacts(sessionID: UUID) throws {
        guard let session = session(id: sessionID),
              session.resolvedPhase == .creatingClips,
              let paths = pathsBySessionID[sessionID] else { return }

        let completedStage: TennisVideoAnalysisStage?
        if fileManager.fileExists(atPath: paths.checkpoint.path) {
            completedStage = try JSONDecoder().decode(
                AnalysisCheckpointStage.self,
                from: Data(contentsOf: paths.checkpoint)
            ).lastCompletedStage
        } else {
            completedStage = nil
        }
        guard completedStage?.rawValue ?? -1 < TennisVideoAnalysisStage.creatingClips.rawValue else {
            return
        }

        let retained = Set(session.clips.map(\.thumbnailFileName))
        let entries = try fileManager.contentsOfDirectory(
            at: paths.thumbnails,
            includingPropertiesForKeys: nil
        )
        for entry in entries where entry.lastPathComponent.hasPrefix("clip-")
            && entry.pathExtension.lowercased() == "png"
            && !retained.contains(entry.lastPathComponent) {
            try fileManager.removeItem(at: entry)
        }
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
        guard let identity = await userCore.currentAccountWriteIdentity(),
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

    func savePlaybackSelection(
        sessionID: UUID,
        selectedClipID: UUID?,
        selectedPlaybackPosition: PersistedMediaTime?
    ) async throws {
        for _ in 0..<4 {
            guard let identity = await userCore.currentAccountWriteIdentity(),
                  let previous = session(id: sessionID),
                  previous.ownerUserID == identity.userID else {
                throw AnalysisSessionCoordinatorError.staleUser
            }

            var updated = previous
            let validClipID = selectedClipID.flatMap { candidate in
                previous.clips.contains { $0.id == candidate } ? candidate : nil
            }
            updated.selectedClipID = validClipID
            updated.selectedPlaybackPosition = validClipID == nil
                ? nil
                : selectedPlaybackPosition

            do {
                try await store.save(
                    updated,
                    replacing: previous,
                    expectedOwnerUserID: identity.userID
                )
            } catch AnalysisSessionStoreError.staleWrite {
                continue
            }

            guard await userCore.currentIdentity() == identity else {
                throw AnalysisSessionCoordinatorError.staleUser
            }
            guard session(id: sessionID) == previous else {
                continue
            }
            replace(updated)
            return
        }

        throw AnalysisSessionStoreError.staleWrite
    }

    func deleteClip(sessionID: UUID, clipID: UUID) async throws -> AnalysisSession {
        guard let identity = await userCore.currentAccountWriteIdentity(),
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
