import AVFoundation
import Foundation
import MavioVideoClipper
import Observation

enum AnalysisSessionCoordinatorError: Error, LocalizedError {
    case missingUser
    case staleUser
    case insufficientStorage

    var errorDescription: String? {
        switch self {
        case .missingUser: "A signed-in user is required."
        case .staleUser: "The signed-in account changed before analysis completed."
        case .insufficientStorage: "There is not enough storage to prepare this video."
        }
    }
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

    private struct AnalysisTaskHandle {
        let token: UUID
        let task: Task<Void, Never>
    }

    private(set) var sessions: [AnalysisSession] = []
    private(set) var pathsBySessionID: [UUID: AnalysisSessionPaths] = [:]
    private(set) var completedSessionID: UUID?

    @ObservationIgnored private let store: AnalysisSessionStore
    @ObservationIgnored private let userCore: UserCore
    @ObservationIgnored private let analysisRunner: AnalysisRunner
    @ObservationIgnored private var analysisTasks: [UUID: AnalysisTaskHandle] = [:]

    init(
        store: AnalysisSessionStore = AnalysisSessionStore(),
        userCore: UserCore = .shared,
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

    func startAnalysis(sessionID: UUID) {
        guard analysisTasks[sessionID] == nil else { return }
        let token = UUID()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.runAnalysis(sessionID: sessionID, taskToken: token)
        }
        analysisTasks[sessionID] = AnalysisTaskHandle(token: token, task: task)
    }

    func resumeAnalysis(sessionID: UUID) {
        startAnalysis(sessionID: sessionID)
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

    private func runAnalysis(sessionID: UUID, taskToken: UUID) async {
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

        session.state = .active
        session.errorMessage = nil
        replace(session)
        try? await store.save(session, expectedOwnerUserID: identity.userID)

        do {
            try await analysisRunner(
                paths.source,
                paths.checkpoint,
                paths.thumbnails,
                AnalysisCallbacks(
                    progress: { [weak self] progress in
                        Task { @MainActor in
                            await self?.apply(
                                progress: progress,
                                sessionID: sessionID,
                                capturedIdentity: identity
                            )
                        }
                    },
                    commit: { [weak self] result in
                        guard let self else { return }
                        try await self.commit(
                            result: result,
                            sessionID: sessionID,
                            capturedIdentity: identity
                        )
                    }
                )
            )
        } catch is CancellationError {
            return
        } catch AnalysisSessionCoordinatorError.staleUser {
            return
        } catch {
            guard await userCore.currentIdentity() == identity,
                  var failed = self.session(id: sessionID),
                  failed.ownerUserID == identity.userID else { return }
            failed.state = .failed
            failed.errorMessage = error.localizedDescription
            replace(failed)
            try? await store.save(failed, expectedOwnerUserID: identity.userID)
        }
    }

    private func apply(
        progress: TennisVideoAnalysisProgress,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity
    ) async {
        guard await userCore.currentIdentity() == capturedIdentity else { return }
        guard var session = session(id: sessionID), session.state == .active else { return }
        session.stageName = progress.stage.title
        session.stageFraction = progress.stageFraction
        session.overallFraction = progress.overallFraction
        session.detectedHitCount = progress.detectedHitCount
        session.detectedClipCount = progress.clipCount
        replace(session)
    }

    private func commit(
        result: TennisVideoAnalysisResult,
        sessionID: UUID,
        capturedIdentity: UserSessionIdentity
    ) async throws {
        guard await userCore.currentIdentity() == capturedIdentity,
              var session = session(id: sessionID) else {
            throw AnalysisSessionCoordinatorError.staleUser
        }

        session.state = .completed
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

        try await store.save(session, expectedOwnerUserID: capturedIdentity.userID)
        replace(session)
        if !session.clips.isEmpty {
            completedSessionID = session.id
        }
    }

    private func replace(_ session: AnalysisSession) {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index] = session
    }

    func saveSession(_ session: AnalysisSession) async throws {
        guard let identity = await userCore.currentIdentity(),
              identity.userID == session.ownerUserID else {
            throw AnalysisSessionCoordinatorError.staleUser
        }
        try await store.save(session, expectedOwnerUserID: identity.userID)
        guard await userCore.currentIdentity() == identity else {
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
        analysisTasks.removeAll()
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
