import Foundation

enum AccountCleanupJournalError: Error {
    case corruptData
}

final class AccountCleanupJournal: @unchecked Sendable {
    typealias DataWriter = @Sendable (Data, URL) throws -> Void

    static let shared = AccountCleanupJournal()

    private let fileURL: URL
    private let fileManager: FileManager
    private let dataWriter: DataWriter
    private let lock = NSLock()

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        dataWriter: @escaping DataWriter = { data, url in
            try data.write(to: url, options: .atomic)
        }
    ) {
        self.fileManager = fileManager
        self.dataWriter = dataWriter
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let support = fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
            self.fileURL = support
                .appendingPathComponent("Mavio", isDirectory: true)
                .appendingPathComponent("account-cleanup.json")
        }
    }

    func pendingTargets() -> [AnalysisAccountCleanupTarget] {
        lock.lock()
        defer { lock.unlock() }
        return ((try? readTargets()) ?? []).sorted { $0.rawValue < $1.rawValue }
    }

    func append(_ target: AnalysisAccountCleanupTarget) throws {
        lock.lock()
        defer { lock.unlock() }
        var targets = try readTargets()
        guard targets.insert(target).inserted else { return }
        try writeTargets(targets)
    }

    func remove(_ target: AnalysisAccountCleanupTarget) throws {
        lock.lock()
        defer { lock.unlock() }
        var targets = try readTargets()
        guard targets.remove(target) != nil else { return }
        try writeTargets(targets)
    }

    func retryPending(
        purge: @escaping @Sendable (AnalysisAccountCleanupTarget) async throws -> Void
    ) async {
        for target in pendingTargets() {
            do {
                try await purge(target)
                try remove(target)
            } catch {
                continue
            }
        }
    }

    private func readTargets() throws -> Set<AnalysisAccountCleanupTarget> {
        guard fileManager.fileExists(atPath: fileURL.path) else { return [] }
        do {
            return Set(try JSONDecoder().decode(
                [AnalysisAccountCleanupTarget].self,
                from: Data(contentsOf: fileURL)
            ))
        } catch {
            throw AccountCleanupJournalError.corruptData
        }
    }

    private func writeTargets(_ targets: Set<AnalysisAccountCleanupTarget>) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sorted = targets.sorted { $0.rawValue < $1.rawValue }
        try dataWriter(JSONEncoder().encode(sorted), fileURL)
    }
}
