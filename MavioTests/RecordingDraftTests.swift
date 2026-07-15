import XCTest
@testable import Mavio

final class RecordingDraftTests: XCTestCase {
    func testManifestRoundTripsOwnerGenerationStartTimeAndOutputName() throws {
        let sessionID = UUID(uuidString: "A16BBD9A-061F-4EAE-A41C-EB80DF65777F")!
        let startedAt = Date(timeIntervalSince1970: 1_721_024_400)
        let draft = RecordingDraft(
            sessionID: sessionID,
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: startedAt
        )

        let decoded = try JSONDecoder().decode(
            RecordingDraft.self,
            from: JSONEncoder().encode(draft)
        )

        XCTAssertEqual(decoded, draft)
        XCTAssertEqual(decoded.outputFileName, "recording_a16bbd9a-061f-4eae-a41c-eb80df65777f.mov")
    }

    func testStoreCreatesRecoverableDraftBeforeWriterOutputInOwningSessionDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let policy = RecordingPolicyProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingOutputPolicy: { fileManager, url, protection in
                policy.record(protection: protection, at: url)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var mutableURL = url
                try mutableURL.setResourceValues(values)
                try fileManager.setAttributes(
                    [.protectionKey: protection],
                    ofItemAtPath: url.path
                )
            }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 17)
        let startedAt = Date(timeIntervalSince1970: 2_000)

        let paths = try await store.createRecordingDraft(startedAt: startedAt, identity: identity)

        XCTAssertEqual(paths.output.deletingLastPathComponent(), paths.directory)
        XCTAssertEqual(paths.manifest.deletingLastPathComponent(), paths.directory)
        XCTAssertEqual(paths.manifest.lastPathComponent, ".recording-draft.json")
        XCTAssertEqual(paths.output.lastPathComponent, paths.draft.outputFileName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.output.path))
        XCTAssertEqual(
            try JSONDecoder().decode(RecordingDraft.self, from: Data(contentsOf: paths.manifest)),
            paths.draft
        )
        XCTAssertEqual(paths.draft.ownerUserID, "user-a")
        XCTAssertEqual(paths.draft.userSessionGeneration, 17)
        XCTAssertEqual(paths.draft.startedAt, startedAt)
        XCTAssertEqual(policy.protection(at: paths.directory), .completeUnlessOpen)
        XCTAssertTrue(
            try paths.manifest.resourceValues(forKeys: [.isExcludedFromBackupKey])
                .isExcludedFromBackup == true
        )
    }

    func testDefaultStoreUsesApplicationSupportAndSeparatesAccounts() async throws {
        let store = AnalysisSessionStore()
        let first = try await store.createRecordingDraft(
            startedAt: Date(),
            identity: UserSessionIdentity(userID: "draft-user-a-\(UUID())", generation: 1)
        )
        let second = try await store.createRecordingDraft(
            startedAt: Date(),
            identity: UserSessionIdentity(userID: "draft-user-b-\(UUID())", generation: 1)
        )
        defer {
            try? FileManager.default.removeItem(
                at: first.directory.deletingLastPathComponent().deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: second.directory.deletingLastPathComponent().deletingLastPathComponent()
            )
        }
        let expectedRoot = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        .appendingPathComponent("Mavio", isDirectory: true)
        .appendingPathComponent("AnalysisSessions", isDirectory: true)

        XCTAssertTrue(first.directory.path.hasPrefix(expectedRoot.path + "/"))
        XCTAssertTrue(second.directory.path.hasPrefix(expectedRoot.path + "/"))
        XCTAssertNotEqual(
            first.directory.deletingLastPathComponent().deletingLastPathComponent(),
            second.directory.deletingLastPathComponent().deletingLastPathComponent()
        )
    }
}

private final class RecordingPolicyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var protections: [URL: FileProtectionType] = [:]

    func record(protection: FileProtectionType, at url: URL) {
        lock.withLock { protections[url] = protection }
    }

    func protection(at url: URL) -> FileProtectionType? {
        lock.withLock { protections[url] }
    }
}
