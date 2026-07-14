import CryptoKit
import Foundation

enum AnalysisSessionStoreError: Error, Equatable {
    case ownerMismatch
    case missingSession
    case staleWrite
}

struct AnalysisSessionPaths: Sendable {
    let directory: URL
    let manifest: URL
    let source: URL
    let thumbnails: URL
    let exports: URL
    let checkpoint: URL
}

actor AnalysisSessionStore {
    typealias SourceReplacement = @Sendable (
        FileManager,
        URL,
        URL,
        String
    ) throws -> Void
    typealias ManifestReplacement = SourceReplacement

    private let rootURL: URL
    private let fileManager: FileManager
    private let sourceReplacement: SourceReplacement
    private let manifestReplacement: ManifestReplacement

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
        }
    ) {
        self.fileManager = fileManager
        self.sourceReplacement = sourceReplacement
        self.manifestReplacement = manifestReplacement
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
            try? fileManager.removeItem(at: paths.directory)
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
        let sessionsURL = userDirectory(ownerUserID: ownerUserID)
            .appendingPathComponent("sessions", isDirectory: true)
        guard fileManager.fileExists(atPath: sessionsURL.path) else { return [] }

        return try fileManager.contentsOfDirectory(
            at: sessionsURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .compactMap { directory in
            let manifest = directory.appendingPathComponent("analysis.json")
            guard let data = try? Data(contentsOf: manifest),
                  let session = try? JSONDecoder().decode(AnalysisSession.self, from: data),
                  session.ownerUserID == ownerUserID else {
                return nil
            }
            return session
        }
        .sorted { $0.createdAt > $1.createdAt }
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
        try fileManager.removeItem(at: sessionDirectory(id: id, ownerUserID: ownerUserID))
    }

    func deleteAll(ownerUserID: String) throws {
        let directory = userDirectory(ownerUserID: ownerUserID)
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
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
        let digest = SHA256.hash(data: Data(ownerUserID.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return rootURL.appendingPathComponent(digest, isDirectory: true)
    }

    private func sessionDirectory(id: UUID, ownerUserID: String) -> URL {
        userDirectory(ownerUserID: ownerUserID)
            .appendingPathComponent("sessions", isDirectory: true)
            .appendingPathComponent(id.uuidString.lowercased(), isDirectory: true)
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
}
