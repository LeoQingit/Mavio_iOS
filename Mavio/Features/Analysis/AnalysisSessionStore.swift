import CryptoKit
import Foundation

enum AnalysisSessionStoreError: Error, Equatable {
    case ownerMismatch
    case missingSession
    case staleWrite
    case invalidRecordingDraft
    case invalidRecordedSourceLocation
}

struct AnalysisAccountCleanupTarget: RawRepresentable, Hashable, Sendable, Codable {
    let rawValue: String

    init?(rawValue: String) {
        guard rawValue.utf8.count == 64,
              rawValue.utf8.allSatisfy({
                  (48...57).contains($0) || (97...102).contains($0)
              }) else {
            return nil
        }
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        let rawValue = try decoder.singleValueContainer().decode(String.self)
        guard let target = Self(rawValue: rawValue) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Invalid cleanup target")
            )
        }
        self = target
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct AnalysisSessionPaths: Sendable {
    let directory: URL
    let manifest: URL
    let source: URL
    let thumbnails: URL
    let exports: URL
    let checkpoint: URL
}

struct AnalysisSessionRestoreEntry: Sendable {
    let session: AnalysisSession
    let paths: AnalysisSessionPaths
}

actor AnalysisSessionStore {
    static let accountCleanupAdapter = AnalysisSessionStore()

    typealias SourceReplacement = @Sendable (
        FileManager,
        URL,
        URL,
        String
    ) throws -> Void
    typealias ManifestReplacement = SourceReplacement
    typealias RecordedSourceMove = @Sendable (FileManager, URL, URL) throws -> Void
    typealias RecordingDraftWrite = @Sendable (Data, URL) throws -> Void
    typealias RecordingOutputPolicy = @Sendable (
        FileManager,
        URL,
        FileProtectionType
    ) throws -> Void
    typealias SessionDirectoryMove = @Sendable (FileManager, URL, URL) throws -> Void
    typealias SessionDirectoryRemoval = @Sendable (FileManager, URL) throws -> Void

    private let rootURL: URL
    private let fileManager: FileManager
    private let sourceReplacement: SourceReplacement
    private let manifestReplacement: ManifestReplacement
    private let recordedSourceMove: RecordedSourceMove
    private let recordingDraftWrite: RecordingDraftWrite
    private let recordingOutputPolicy: RecordingOutputPolicy
    private let sessionDirectoryMove: SessionDirectoryMove
    private let sessionDirectoryRemoval: SessionDirectoryRemoval

    init(
        rootURL: URL? = nil,
        fileManager: FileManager = .default,
        sourceReplacement: @escaping SourceReplacement = { fileManager, final, partial, backup in
            _ = try fileManager.replaceItemAt(
                final,
                withItemAt: partial,
                backupItemName: backup,
                options: .withoutDeletingBackupItem
            )
        },
        manifestReplacement: @escaping ManifestReplacement = {
            fileManager, final, staging, backup in
            _ = try fileManager.replaceItemAt(
                final,
                withItemAt: staging,
                backupItemName: backup,
                options: .withoutDeletingBackupItem
            )
        },
        recordedSourceMove: @escaping RecordedSourceMove = { fileManager, input, source in
            try fileManager.moveItem(at: input, to: source)
        },
        recordingDraftWrite: @escaping RecordingDraftWrite = { data, url in
            try data.write(to: url, options: .atomic)
        },
        recordingOutputPolicy: @escaping RecordingOutputPolicy = { fileManager, url, protection in
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableURL = url
            try mutableURL.setResourceValues(values)
            try fileManager.setAttributes(
                [.protectionKey: protection],
                ofItemAtPath: url.path
            )
        },
        sessionDirectoryMove: @escaping SessionDirectoryMove = { fileManager, source, destination in
            try fileManager.moveItem(at: source, to: destination)
        },
        sessionDirectoryRemoval: @escaping SessionDirectoryRemoval = { fileManager, directory in
            try fileManager.removeItem(at: directory)
        }
    ) {
        self.fileManager = fileManager
        self.sourceReplacement = sourceReplacement
        self.manifestReplacement = manifestReplacement
        self.recordedSourceMove = recordedSourceMove
        self.recordingDraftWrite = recordingDraftWrite
        self.recordingOutputPolicy = recordingOutputPolicy
        self.sessionDirectoryMove = sessionDirectoryMove
        self.sessionDirectoryRemoval = sessionDirectoryRemoval
        if let rootURL {
            self.rootURL = rootURL
        } else {
            let applicationSupport = fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
            self.rootURL = applicationSupport
                .appendingPathComponent("Mavio", isDirectory: true)
                .appendingPathComponent("AnalysisSessions", isDirectory: true)
        }
    }

    nonisolated static func accountCleanupTarget(
        ownerUserID: String
    ) -> AnalysisAccountCleanupTarget {
        let digest = SHA256.hash(data: Data(ownerUserID.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return AnalysisAccountCleanupTarget(rawValue: digest)!
    }

    func create(_ session: AnalysisSession, sourceURL: URL) throws -> AnalysisSessionPaths {
        let paths = try createProvisional(session)
        do {
            try installSource(sourceURL, for: session, expectedOwnerUserID: session.ownerUserID)
            return paths
        } catch {
            try? fileManager.removeItem(at: paths.directory)
            throw error
        }
    }

    func createRecordingDraft(
        startedAt: Date,
        identity: UserSessionIdentity
    ) throws -> RecordingDraftPaths {
        let draft = RecordingDraft(
            sessionID: UUID(),
            ownerUserID: identity.userID,
            userSessionGeneration: identity.generation,
            startedAt: startedAt
        )
        let directory = sessionDirectory(id: draft.sessionID, ownerUserID: identity.userID)
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        let output = directory.appendingPathComponent(draft.outputFileName)

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try applyRecordingOutputPolicy(to: directory)
            try writeRecordingDraft(draft, to: manifest)
            return RecordingDraftPaths(
                draft: draft,
                directory: directory,
                manifest: manifest,
                output: output
            )
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }

    func removeRecordingDraft(
        _ draft: RecordingDraft,
        expectedIdentity: UserSessionIdentity
    ) throws {
        guard draft.ownerUserID == expectedIdentity.userID,
              draft.userSessionGeneration == expectedIdentity.generation else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let directory = sessionDirectory(
            id: draft.sessionID,
            ownerUserID: expectedIdentity.userID
        )
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        let sessionManifest = directory.appendingPathComponent("analysis.json")
        guard !fileManager.fileExists(atPath: sessionManifest.path),
              let data = try? Data(contentsOf: manifest),
              let persisted = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              persisted == draft,
              persisted.isValid(
                sessionID: draft.sessionID,
                ownerUserID: expectedIdentity.userID
              ) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        try fileManager.removeItem(at: directory)
    }

    func markRecordingDraftDiscarded(
        _ draft: RecordingDraft,
        expectedIdentity: UserSessionIdentity
    ) throws -> RecordingDraft {
        guard draft.ownerUserID == expectedIdentity.userID,
              draft.userSessionGeneration == expectedIdentity.generation else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let ownerDirectory = userDirectory(ownerUserID: expectedIdentity.userID)
        let sessionsDirectory = ownerDirectory.appendingPathComponent(
            "sessions",
            isDirectory: true
        )
        let directory = sessionDirectory(
            id: draft.sessionID,
            ownerUserID: expectedIdentity.userID
        )
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        let sessionManifest = directory.appendingPathComponent("analysis.json")
        let ownerDirectoryType = try fileType(at: ownerDirectory)
        if ownerDirectoryType == nil { return draft.discarding() }
        guard ownerDirectoryType == .typeDirectory else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        let sessionsDirectoryType = try fileType(at: sessionsDirectory)
        if sessionsDirectoryType == nil { return draft.discarding() }
        guard sessionsDirectoryType == .typeDirectory else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        let directoryType = try fileType(at: directory)
        if directoryType == nil {
            return draft.discarding()
        }
        guard directoryType == .typeDirectory,
              try fileType(at: sessionManifest) == nil,
              try fileType(at: manifest) == .typeRegular,
              let persisted = try? JSONDecoder().decode(
                RecordingDraft.self,
                from: Data(contentsOf: manifest)
              ),
              (persisted == draft || persisted == draft.discarding()),
              persisted.isValid(
                sessionID: draft.sessionID,
                ownerUserID: expectedIdentity.userID
              ) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        let tombstone = persisted.discarding()
        if persisted != tombstone {
            do {
                try writeRecordingDraft(tombstone, to: manifest)
            } catch {
                guard try fileType(at: ownerDirectory) == .typeDirectory,
                      try fileType(at: sessionsDirectory) == .typeDirectory,
                      try fileType(at: directory) == .typeDirectory,
                      try fileType(at: sessionManifest) == nil,
                      try fileType(at: manifest) == .typeRegular,
                      let current = try? JSONDecoder().decode(
                        RecordingDraft.self,
                        from: Data(contentsOf: manifest)
                      ),
                      (current == persisted || current == tombstone),
                      current.isValid(
                        sessionID: draft.sessionID,
                        ownerUserID: expectedIdentity.userID
                      ) else {
                    throw AnalysisSessionStoreError.invalidRecordingDraft
                }
                if current != tombstone {
                    try fileManager.removeItem(at: directory)
                }
            }
        }
        return tombstone
    }

    func adoptRecordingDraft(
        _ draft: RecordingDraft,
        expectedIdentity: UserSessionIdentity
    ) throws -> RecordingDraft {
        guard draft.ownerUserID == expectedIdentity.userID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        _ = try load(id: draft.sessionID, ownerUserID: expectedIdentity.userID)
        let directory = sessionDirectory(
            id: draft.sessionID,
            ownerUserID: expectedIdentity.userID
        )
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              let persisted = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              persisted == draft,
              persisted.isValid(
                sessionID: draft.sessionID,
                ownerUserID: expectedIdentity.userID
              ) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        let adopted = persisted.adopting(userSessionGeneration: expectedIdentity.generation)
        try writeRecordingDraft(adopted, to: manifest)
        return adopted
    }

    func createProvisional(_ session: AnalysisSession) throws -> AnalysisSessionPaths {
        let paths = try makePaths(
            id: session.id,
            ownerUserID: session.ownerUserID,
            sourceFileName: session.sourceFileName,
            createDirectories: true
        )
        guard !fileManager.fileExists(atPath: paths.manifest.path) else {
            throw CocoaError(.fileWriteFileExists)
        }

        do {
            try write(session, to: paths.manifest)
            return paths
        } catch {
            if !hasValidRecordingDraft(
                in: paths.directory,
                sessionID: session.id,
                ownerUserID: session.ownerUserID
            ) {
                try? fileManager.removeItem(at: paths.directory)
            }
            throw error
        }
    }

    func installSource(
        _ input: URL,
        for session: AnalysisSession,
        expectedOwnerUserID: String
    ) throws {
        guard session.ownerUserID == expectedOwnerUserID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let paths = try paths(id: session.id, ownerUserID: expectedOwnerUserID)
        let attemptID = UUID().uuidString.lowercased()
        let partial = paths.directory.appendingPathComponent(
            ".source-install-\(attemptID).partial"
        )
        let backupName = ".source-install-\(attemptID).backup"
        let backup = paths.directory.appendingPathComponent(backupName)
        let standardizedInput = input.standardizedFileURL
        let canMoveInput = standardizedInput.deletingLastPathComponent() ==
            paths.directory.standardizedFileURL
            && standardizedInput != paths.source.standardizedFileURL
            && !standardizedInput.lastPathComponent.hasSuffix(".partial")

        do {
            if canMoveInput {
                try fileManager.moveItem(at: input, to: partial)
            } else {
                try fileManager.copyItem(at: input, to: partial)
            }
            try applyStoragePolicy(to: partial)
            if fileManager.fileExists(atPath: paths.source.path) {
                try sourceReplacement(
                    fileManager,
                    paths.source,
                    partial,
                    backupName
                )
                try? fileManager.removeItem(at: backup)
            } else {
                try fileManager.moveItem(at: partial, to: paths.source)
            }
        } catch {
            let installationError = error
            var rollbackError: (any Error)?
            if fileManager.fileExists(atPath: backup.path) {
                do {
                    if fileManager.fileExists(atPath: paths.source.path) {
                        try fileManager.removeItem(at: paths.source)
                    }
                    try fileManager.moveItem(at: backup, to: paths.source)
                } catch {
                    rollbackError = error
                }
            }
            do {
                if fileManager.fileExists(atPath: partial.path) {
                    try fileManager.removeItem(at: partial)
                }
            } catch {
                if rollbackError == nil { rollbackError = error }
            }
            if let rollbackError { throw rollbackError }
            throw installationError
        }
    }

    func finalizeRecordedSourceByMoving(
        _ input: URL,
        for session: AnalysisSession,
        expectedOwnerUserID: String
    ) throws {
        guard session.ownerUserID == expectedOwnerUserID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let persistedSession = try load(
            id: session.id,
            ownerUserID: expectedOwnerUserID
        )
        let directory = sessionDirectory(id: session.id, ownerUserID: expectedOwnerUserID)
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              let draft = try? JSONDecoder().decode(RecordingDraft.self, from: data) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        try finalizeRecordedSourceByMoving(
            input,
            correctedSession: session,
            replacing: persistedSession,
            expectedIdentity: UserSessionIdentity(
                userID: expectedOwnerUserID,
                generation: draft.userSessionGeneration
            )
        )
    }

    func finalizeRecordedSourceByMoving(
        _ input: URL,
        correctedSession: AnalysisSession,
        replacing expectedSession: AnalysisSession,
        expectedIdentity: UserSessionIdentity,
        removeRecordingDraft: Bool = true
    ) throws {
        guard correctedSession.ownerUserID == expectedIdentity.userID,
              expectedSession.ownerUserID == expectedIdentity.userID,
              correctedSession.id == expectedSession.id else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let persistedSession = try load(
            id: correctedSession.id,
            ownerUserID: expectedIdentity.userID
        )
        guard persistedSession == expectedSession else {
            throw AnalysisSessionStoreError.staleWrite
        }
        guard correctedSession.sourceFileName == "source.mov",
              persistedSession.sourceFileName == "source.mov" else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        let paths = try makePaths(
            id: correctedSession.id,
            ownerUserID: expectedIdentity.userID,
            sourceFileName: "source.mov",
            createDirectories: false
        )

        let manifest = paths.directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              var draft = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              draft.isValid(
                sessionID: correctedSession.id,
                ownerUserID: expectedIdentity.userID
              ) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        guard draft.userSessionGeneration == expectedIdentity.generation else {
            throw AnalysisSessionStoreError.ownerMismatch
        }

        let expectedInput = paths.directory.appendingPathComponent(draft.outputFileName)
            .standardizedFileURL
        let standardizedInput = input.standardizedFileURL
        guard input.isFileURL, standardizedInput == expectedInput else {
            throw AnalysisSessionStoreError.invalidRecordedSourceLocation
        }
        let inputType = try fileType(at: standardizedInput)
        let sourceType = try fileType(at: paths.source)
        if draft.finalizationState == .sourceMovePrepared,
           inputType == nil,
           sourceType == .typeRegular {
            // The prior attempt completed the same-volume rename. Finish its journaled manifest.
        } else {
            guard inputType == .typeRegular,
                  sourceType == nil,
                  standardizedInput.resolvingSymlinksInPath().deletingLastPathComponent()
                    == paths.directory.standardizedFileURL.resolvingSymlinksInPath() else {
                throw AnalysisSessionStoreError.invalidRecordedSourceLocation
            }

            if draft.finalizationState == .recording {
                draft = draft.preparingSourceMove()
                try writeRecordingDraft(draft, to: manifest)
            }

            try applyRecordingOutputPolicy(to: standardizedInput)
            try recordedSourceMove(fileManager, standardizedInput, paths.source)
        }

        try write(correctedSession, to: paths.manifest)
        if removeRecordingDraft {
            try fileManager.removeItem(at: manifest)
        }
    }

    func removeCommittedRecordingDraft(
        for session: AnalysisSession,
        expectedOwnerUserID: String
    ) throws {
        guard session.ownerUserID == expectedOwnerUserID,
              session.state == .completed,
              session.sourceFileName == "source.mov" else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let persisted = try load(id: session.id, ownerUserID: expectedOwnerUserID)
        guard persisted == session else {
            throw AnalysisSessionStoreError.staleWrite
        }
        let paths = try makePaths(
            id: session.id,
            ownerUserID: expectedOwnerUserID,
            sourceFileName: session.sourceFileName,
            createDirectories: false
        )
        let manifest = paths.directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              let draft = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              draft.isValid(sessionID: session.id, ownerUserID: expectedOwnerUserID),
              draft.finalizationState == .sourceMovePrepared,
              try fileType(at: paths.source) == .typeRegular,
              try fileType(
                at: paths.directory.appendingPathComponent(draft.outputFileName)
              ) == nil else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        try fileManager.removeItem(at: manifest)
    }

    func load(id: UUID, ownerUserID: String) throws -> AnalysisSession {
        let directory = sessionDirectory(id: id, ownerUserID: ownerUserID)
        let manifest = directory.appendingPathComponent("analysis.json")
        guard fileManager.fileExists(atPath: manifest.path) else {
            throw AnalysisSessionStoreError.missingSession
        }
        let session = try JSONDecoder().decode(AnalysisSession.self, from: Data(contentsOf: manifest))
        guard session.ownerUserID == ownerUserID, session.id == id else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        return session
    }

    func list(ownerUserID: String) throws -> [AnalysisSession] {
        try restoreEntries(ownerUserID: ownerUserID).map(\.session)
    }

    func restoreEntries(ownerUserID: String) throws -> [AnalysisSessionRestoreEntry] {
        let ownerURL = userDirectory(ownerUserID: ownerUserID)
        let sessionsURL = ownerURL.appendingPathComponent("sessions", isDirectory: true)
        guard try fileType(at: ownerURL) == .typeDirectory,
              try fileType(at: sessionsURL) == .typeDirectory else {
            return []
        }
        purgePendingSessionDeletions(in: sessionsURL)

        return try fileManager.contentsOfDirectory(
            at: sessionsURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        .compactMap { directory in
            let values = try directory.resourceValues(forKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey
            ])
            guard values.isDirectory == true,
                  values.isSymbolicLink != true,
                  let directorySessionID = UUID(uuidString: directory.lastPathComponent),
                  directory.lastPathComponent == directorySessionID.uuidString.lowercased() else {
                return nil
            }
            let manifest = directory.appendingPathComponent("analysis.json")
            guard let data = try? Data(contentsOf: manifest),
                  let session = try? JSONDecoder().decode(AnalysisSession.self, from: data),
                  session.ownerUserID == ownerUserID,
                  session.id == directorySessionID else {
                return nil
            }
            return AnalysisSessionRestoreEntry(
                session: session,
                paths: try makePaths(
                    id: session.id,
                    ownerUserID: ownerUserID,
                    sourceFileName: session.sourceFileName,
                    createDirectories: false
                )
            )
        }
        .sorted { $0.session.createdAt > $1.session.createdAt }
    }

    func listRecordingDrafts(ownerUserID: String) throws -> [RecordingDraftPaths] {
        let sessionsURL = userDirectory(ownerUserID: ownerUserID)
            .appendingPathComponent("sessions", isDirectory: true)
        guard fileManager.fileExists(atPath: sessionsURL.path) else { return [] }

        return try fileManager.contentsOfDirectory(
            at: sessionsURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        .compactMap { directory in
            let values = try directory.resourceValues(forKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey
            ])
            guard values.isDirectory == true,
                  values.isSymbolicLink != true,
                  let sessionID = UUID(uuidString: directory.lastPathComponent),
                  try fileType(at: directory.appendingPathComponent("analysis.json")) == nil else {
                return nil
            }

            let manifest = directory.appendingPathComponent(".recording-draft.json")
            guard try fileType(at: manifest) == .typeRegular,
                  let draft = try? JSONDecoder().decode(
                    RecordingDraft.self,
                    from: Data(contentsOf: manifest)
                  ),
                  draft.isValid(sessionID: sessionID, ownerUserID: ownerUserID),
                  draft.finalizationState != .discarded,
                  try fileType(
                    at: directory.appendingPathComponent(draft.outputFileName)
                  ) == .typeRegular else {
                return nil
            }
            return RecordingDraftPaths(
                draft: draft,
                directory: directory,
                manifest: manifest,
                output: directory.appendingPathComponent(draft.outputFileName)
            )
        }
        .sorted { $0.draft.startedAt > $1.draft.startedAt }
    }

    func save(_ session: AnalysisSession, expectedOwnerUserID: String) throws {
        guard session.ownerUserID == expectedOwnerUserID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let existing = try load(id: session.id, ownerUserID: expectedOwnerUserID)
        guard existing.ownerUserID == session.ownerUserID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }

        let manifest = sessionDirectory(id: session.id, ownerUserID: expectedOwnerUserID)
            .appendingPathComponent("analysis.json")
        try write(session, to: manifest)
    }

    func rollbackRecoveredRecordingProvisional(
        _ session: AnalysisSession,
        expectedOwnerUserID: String
    ) throws {
        guard session.ownerUserID == expectedOwnerUserID else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let current = try load(id: session.id, ownerUserID: expectedOwnerUserID)
        guard current == session else { throw AnalysisSessionStoreError.staleWrite }
        let directory = sessionDirectory(id: session.id, ownerUserID: expectedOwnerUserID)
        guard hasValidRecordingDraft(
            in: directory,
            sessionID: session.id,
            ownerUserID: expectedOwnerUserID
        ) else {
            throw AnalysisSessionStoreError.invalidRecordingDraft
        }
        try fileManager.removeItem(at: directory.appendingPathComponent("analysis.json"))
    }

    func save(
        _ session: AnalysisSession,
        replacing expected: AnalysisSession,
        expectedOwnerUserID: String
    ) throws {
        guard session.ownerUserID == expectedOwnerUserID,
              expected.ownerUserID == expectedOwnerUserID,
              session.id == expected.id else {
            throw AnalysisSessionStoreError.ownerMismatch
        }
        let current = try load(id: session.id, ownerUserID: expectedOwnerUserID)
        guard current == expected else {
            throw AnalysisSessionStoreError.staleWrite
        }

        let manifest = sessionDirectory(id: session.id, ownerUserID: expectedOwnerUserID)
            .appendingPathComponent("analysis.json")
        try write(session, to: manifest)
    }

    func delete(id: UUID, ownerUserID: String) throws {
        _ = try load(id: id, ownerUserID: ownerUserID)
        let ownerDirectory = userDirectory(ownerUserID: ownerUserID)
        let sessionsDirectory = ownerDirectory.appendingPathComponent(
            "sessions",
            isDirectory: true
        )
        let liveDirectory = sessionDirectory(id: id, ownerUserID: ownerUserID)
        guard try fileType(at: ownerDirectory) == .typeDirectory,
              try fileType(at: sessionsDirectory) == .typeDirectory,
              try fileType(at: liveDirectory) == .typeDirectory else {
            throw AnalysisSessionStoreError.missingSession
        }
        let tombstone = sessionsDirectory.appendingPathComponent(
            ".session-delete-\(id.uuidString.lowercased())_"
                + "\(UUID().uuidString.lowercased()).pending",
            isDirectory: true
        )
        try sessionDirectoryMove(fileManager, liveDirectory, tombstone)
        try? sessionDirectoryRemoval(fileManager, tombstone)
    }

    func deleteAccountData(target: AnalysisAccountCleanupTarget) async throws {
        await Task.yield()
        let directory = rootURL.appendingPathComponent(target.rawValue, isDirectory: true)
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
    }

    func removeOrphanRecordingTemporaryFiles(
        ownerUserID: String,
        includingUncommittedOutputs: Bool = false
    ) throws {
        let sessionsDirectory = userDirectory(ownerUserID: ownerUserID)
            .appendingPathComponent("sessions", isDirectory: true)
        guard fileManager.fileExists(atPath: sessionsDirectory.path) else { return }

        let directories = try fileManager.contentsOfDirectory(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        for directory in directories {
            let values = try directory.resourceValues(forKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey
            ])
            guard values.isDirectory == true, values.isSymbolicLink != true,
                  !hasValidManifest(in: directory, ownerUserID: ownerUserID) else {
                continue
            }
            guard let sessionID = UUID(uuidString: directory.lastPathComponent) else { continue }
            let draftManifest = directory.appendingPathComponent(".recording-draft.json")
            if try fileType(at: draftManifest) == .typeRegular,
               let draft = try? JSONDecoder().decode(
                    RecordingDraft.self,
                    from: Data(contentsOf: draftManifest)
               ),
               draft.isValid(sessionID: sessionID, ownerUserID: ownerUserID),
               !hasRecoverableRecordingDraft(
                    in: directory,
                    sessionID: sessionID,
                    ownerUserID: ownerUserID
               ) {
                try fileManager.removeItem(at: directory)
                continue
            }
            for entry in try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
            ) where Self.isRecordingArtifact(
                entry,
                includingUncommittedOutputs: includingUncommittedOutputs
            ) {
                let entryValues = try entry.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ])
                guard entryValues.isRegularFile == true,
                      entryValues.isSymbolicLink != true else {
                    continue
                }
                try fileManager.removeItem(at: entry)
            }
            if try fileType(at: draftManifest) == .typeRegular,
               !hasRecoverableRecordingDraft(
                    in: directory,
                    sessionID: sessionID,
                    ownerUserID: ownerUserID
               ) {
                let markerValues = try draftManifest.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ])
                if markerValues.isRegularFile == true, markerValues.isSymbolicLink != true {
                    try fileManager.removeItem(at: draftManifest)
                }
            }
            if try fileManager.contentsOfDirectory(atPath: directory.path).isEmpty {
                try fileManager.removeItem(at: directory)
            }
        }
    }

    func paths(id: UUID, ownerUserID: String) throws -> AnalysisSessionPaths {
        let session = try load(id: id, ownerUserID: ownerUserID)
        return try makePaths(
            id: id,
            ownerUserID: ownerUserID,
            sourceFileName: session.sourceFileName,
            createDirectories: false
        )
    }

    private func makePaths(
        id: UUID,
        ownerUserID: String,
        sourceFileName: String,
        createDirectories: Bool
    ) throws -> AnalysisSessionPaths {
        let directory = sessionDirectory(id: id, ownerUserID: ownerUserID)
        let thumbnails = directory.appendingPathComponent("thumbnails", isDirectory: true)
        let exports = directory.appendingPathComponent("exports", isDirectory: true)
        if createDirectories {
            try fileManager.createDirectory(at: thumbnails, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: exports, withIntermediateDirectories: true)
            try applyStoragePolicy(to: directory)
        }

        return AnalysisSessionPaths(
            directory: directory,
            manifest: directory.appendingPathComponent("analysis.json"),
            source: directory.appendingPathComponent(sourceFileName),
            thumbnails: thumbnails,
            exports: exports,
            checkpoint: directory.appendingPathComponent("checkpoint.json")
        )
    }

    private func userDirectory(ownerUserID: String) -> URL {
        rootURL.appendingPathComponent(
            Self.accountCleanupTarget(ownerUserID: ownerUserID).rawValue,
            isDirectory: true
        )
    }

    private func sessionDirectory(id: UUID, ownerUserID: String) -> URL {
        userDirectory(ownerUserID: ownerUserID)
            .appendingPathComponent("sessions", isDirectory: true)
            .appendingPathComponent(id.uuidString.lowercased(), isDirectory: true)
    }

    private func purgePendingSessionDeletions(in sessionsDirectory: URL) {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]
        ) else {
            return
        }
        for entry in entries where Self.isPendingSessionDeletionName(entry.lastPathComponent) {
            guard let values = try? entry.resourceValues(forKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey
            ]),
                  values.isDirectory == true,
                  values.isSymbolicLink != true else {
                continue
            }
            try? sessionDirectoryRemoval(fileManager, entry)
        }
    }

    private static func isPendingSessionDeletionName(_ name: String) -> Bool {
        let prefix = ".session-delete-"
        let suffix = ".pending"
        guard name.hasPrefix(prefix), name.hasSuffix(suffix) else { return false }
        let start = name.index(name.startIndex, offsetBy: prefix.count)
        let end = name.index(name.endIndex, offsetBy: -suffix.count)
        let components = name[start..<end].split(separator: "_", omittingEmptySubsequences: false)
        return components.count == 2
            && UUID(uuidString: String(components[0])) != nil
            && UUID(uuidString: String(components[1])) != nil
    }

    private func writeRecordingDraft(_ draft: RecordingDraft, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try recordingDraftWrite(encoder.encode(draft), url)
        try applyStoragePolicy(to: url)
    }

    private func fileType(at url: URL) throws -> FileAttributeType? {
        do {
            return try fileManager.attributesOfItem(atPath: url.path)[.type]
                as? FileAttributeType
        } catch {
            let cocoaError = error as NSError
            guard cocoaError.domain == NSCocoaErrorDomain,
                  [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(cocoaError.code) else {
                throw error
            }
            return nil
        }
    }

    private func write(_ session: AnalysisSession, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let transactionID = UUID().uuidString.lowercased()
        let staging = url.deletingLastPathComponent().appendingPathComponent(
            ".analysis-manifest-\(transactionID).staging"
        )
        let backupName = ".analysis-manifest-\(transactionID).backup"
        let backup = url.deletingLastPathComponent().appendingPathComponent(backupName)

        do {
            try encoder.encode(session).write(to: staging)
            try applyStoragePolicy(to: staging)
            if fileManager.fileExists(atPath: url.path) {
                try manifestReplacement(fileManager, url, staging, backupName)
                try? fileManager.removeItem(at: backup)
            } else {
                try fileManager.moveItem(at: staging, to: url)
            }
        } catch {
            let transactionError = error
            var rollbackError: (any Error)?
            if fileManager.fileExists(atPath: backup.path) {
                do {
                    if fileManager.fileExists(atPath: url.path) {
                        try fileManager.removeItem(at: url)
                    }
                    try fileManager.moveItem(at: backup, to: url)
                } catch {
                    rollbackError = error
                }
            }
            do {
                if fileManager.fileExists(atPath: staging.path) {
                    try fileManager.removeItem(at: staging)
                }
            } catch {
                if rollbackError == nil { rollbackError = error }
            }
            if let rollbackError { throw rollbackError }
            throw transactionError
        }
    }

    private func hasValidManifest(in directory: URL, ownerUserID: String) -> Bool {
        guard let sessionID = UUID(uuidString: directory.lastPathComponent) else { return false }
        let sessionManifest = directory.appendingPathComponent("analysis.json")
        if let data = try? Data(contentsOf: sessionManifest),
           let session = try? JSONDecoder().decode(AnalysisSession.self, from: data),
           session.id == sessionID,
           session.ownerUserID == ownerUserID {
            return true
        }

        if hasRecoverableRecordingDraft(
            in: directory,
            sessionID: sessionID,
            ownerUserID: ownerUserID
        ) {
            return true
        }
        return false
    }

    private static func isRecordingArtifact(
        _ url: URL,
        includingUncommittedOutputs: Bool
    ) -> Bool {
        let name = url.lastPathComponent.drop(while: { $0 == "." })
        let fileExtension = url.pathExtension.lowercased()
        return name.hasPrefix("recording_")
            && (["partial", "tmp", "temp"].contains(fileExtension)
                || (includingUncommittedOutputs && fileExtension == "mov"))
    }

    private func hasValidRecordingDraft(
        in directory: URL,
        sessionID: UUID,
        ownerUserID: String
    ) -> Bool {
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        guard let data = try? Data(contentsOf: manifest),
              let draft = try? JSONDecoder().decode(RecordingDraft.self, from: data) else {
            return false
        }
        return draft.isValid(sessionID: sessionID, ownerUserID: ownerUserID)
            && draft.finalizationState != .discarded
    }

    private func hasRecoverableRecordingDraft(
        in directory: URL,
        sessionID: UUID,
        ownerUserID: String
    ) -> Bool {
        let manifest = directory.appendingPathComponent(".recording-draft.json")
        guard (try? fileType(at: manifest)) == .typeRegular,
              let data = try? Data(contentsOf: manifest),
              let draft = try? JSONDecoder().decode(RecordingDraft.self, from: data),
              draft.isValid(sessionID: sessionID, ownerUserID: ownerUserID),
              draft.finalizationState != .discarded else {
            return false
        }
        let output = directory.appendingPathComponent(draft.outputFileName)
        return (try? fileType(at: output)) == .typeRegular
    }

    private func applyStoragePolicy(to url: URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        try fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
    }

    private func applyRecordingOutputPolicy(to url: URL) throws {
        try recordingOutputPolicy(
            fileManager,
            url,
            .completeUnlessOpen
        )
    }
}
