import CoreMedia
import MavioVideoClipper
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
        XCTAssertEqual(decoded.finalizationState, .recording)
    }

    func testLegacyManifestDefaultsToRecordingAndPreparedMovePreservesIdentity() throws {
        let sessionID = UUID(uuidString: "A16BBD9A-061F-4EAE-A41C-EB80DF65777F")!
        let draft = RecordingDraft(
            sessionID: sessionID,
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: Date(timeIntervalSince1970: 1_000)
        )
        var legacyObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any]
        )
        legacyObject.removeValue(forKey: "finalizationState")
        let legacy = try JSONDecoder().decode(
            RecordingDraft.self,
            from: JSONSerialization.data(withJSONObject: legacyObject)
        )
        let prepared = legacy.preparingSourceMove()

        XCTAssertEqual(legacy.finalizationState, .recording)
        XCTAssertEqual(prepared.finalizationState, .sourceMovePrepared)
        XCTAssertEqual(prepared.sessionID, legacy.sessionID)
        XCTAssertEqual(prepared.ownerUserID, legacy.ownerUserID)
        XCTAssertEqual(prepared.userSessionGeneration, legacy.userSessionGeneration)
        XCTAssertEqual(prepared.startedAt, legacy.startedAt)
        XCTAssertEqual(prepared.outputFileName, legacy.outputFileName)
    }

    func testDiscardTombstonePreservesImmutableDraftOwnership() {
        let draft = RecordingDraft(
            sessionID: UUID(),
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: Date(timeIntervalSince1970: 1_000)
        )

        let discarded = draft.discarding()

        XCTAssertEqual(discarded.finalizationState, .discarded)
        XCTAssertEqual(discarded.sessionID, draft.sessionID)
        XCTAssertEqual(discarded.ownerUserID, draft.ownerUserID)
        XCTAssertEqual(discarded.userSessionGeneration, draft.userSessionGeneration)
        XCTAssertEqual(
            discarded.finalizationOwnerGeneration,
            draft.finalizationOwnerGeneration
        )
        XCTAssertEqual(discarded.outputFileName, draft.outputFileName)
    }

    func testLegacyManifestDefaultsImmutableFinalizationOwnerAndAdoptionPreservesIt() throws {
        let sessionID = UUID(uuidString: "A16BBD9A-061F-4EAE-A41C-EB80DF65777F")!
        let original = RecordingDraft(
            sessionID: sessionID,
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: Date(timeIntervalSince1970: 1_000)
        )
        var legacyObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any]
        )
        legacyObject.removeValue(forKey: "finalizationOwnerGeneration")

        let legacy = try JSONDecoder().decode(
            RecordingDraft.self,
            from: JSONSerialization.data(withJSONObject: legacyObject)
        )
        let adopted = legacy.adopting(userSessionGeneration: 43)
        let prepared = adopted.preparingSourceMove()

        XCTAssertEqual(original.finalizationOwnerGeneration, 42)
        XCTAssertEqual(legacy.finalizationOwnerGeneration, 42)
        XCTAssertEqual(adopted.userSessionGeneration, 43)
        XCTAssertEqual(adopted.finalizationOwnerGeneration, 42)
        XCTAssertEqual(prepared.userSessionGeneration, 43)
        XCTAssertEqual(prepared.finalizationOwnerGeneration, 42)
        XCTAssertEqual(prepared.finalizationState, .sourceMovePrepared)
    }

    func testCanonicalOutputNameAndValidationRejectTamperedManifest() throws {
        let sessionID = UUID(uuidString: "A16BBD9A-061F-4EAE-A41C-EB80DF65777F")!
        let draft = RecordingDraft(
            sessionID: sessionID,
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: Date(timeIntervalSince1970: 1_000)
        )
        var manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any]
        )
        manifest["outputFileName"] = "recording_other.mov"
        let tampered = try JSONDecoder().decode(
            RecordingDraft.self,
            from: JSONSerialization.data(withJSONObject: manifest)
        )

        XCTAssertEqual(
            RecordingDraft.canonicalOutputFileName(for: sessionID),
            "recording_a16bbd9a-061f-4eae-a41c-eb80df65777f.mov"
        )
        XCTAssertTrue(draft.isValid(sessionID: sessionID, ownerUserID: "user-a"))
        XCTAssertFalse(tampered.isValid(sessionID: sessionID, ownerUserID: "user-a"))
        XCTAssertFalse(draft.isValid(sessionID: sessionID, ownerUserID: "user-b"))
    }

    func testProvisionalRecordedSessionUsesDraftStartAndCommonSampleDuration() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let startedAt = calendar.date(
            from: DateComponents(year: 2026, month: 7, day: 15, hour: 18)
        )!
        let sessionID = UUID(uuidString: "A16BBD9A-061F-4EAE-A41C-EB80DF65777F")!
        let draft = RecordingDraft(
            sessionID: sessionID,
            ownerUserID: "user-a",
            userSessionGeneration: 42,
            startedAt: startedAt
        )
        let duration = CMTime(value: 18_018, timescale: 600)

        let session = AnalysisSession.provisionalRecorded(
            from: draft,
            duration: duration,
            calendar: calendar
        )

        XCTAssertEqual(session.id, sessionID)
        XCTAssertEqual(session.ownerUserID, "user-a")
        XCTAssertEqual(session.title, "Wednesday Evening Session")
        XCTAssertEqual(session.createdAt, startedAt)
        XCTAssertEqual(session.sourceFileName, "source.mov")
        XCTAssertEqual(session.cardThumbnailFileName, "session.png")
        XCTAssertEqual(session.sourceByteCount, 0)
        XCTAssertEqual(session.sourceModificationDate, startedAt)
        XCTAssertEqual(session.originalDuration.cmTime, duration)
        XCTAssertEqual(session.analysisOptionsVersion, TennisVideoAnalysisOptions.currentVersion)
        XCTAssertEqual(session.state, .paused)
        XCTAssertEqual(session.phase, .preparingVideo)
        XCTAssertNil(session.failureKind)
        XCTAssertEqual(session.sourceAvailability, .localFile)
        XCTAssertNil(session.sourceAssetIdentifier)
        XCTAssertEqual(session.stageName, TennisVideoAnalysisStage.preparingVideo.title)
        XCTAssertEqual(session.stageFraction, 0)
        XCTAssertEqual(session.overallFraction, 0)
        XCTAssertTrue(session.hits.isEmpty)
        XCTAssertTrue(session.clips.isEmpty)
        XCTAssertEqual(session.activeDuration.cmTime, .zero)
        XCTAssertEqual(session.deadDuration.cmTime, .zero)
    }

    func testSessionTitleUsesExactDaypartBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let cases = [
            (hour: 4, title: "Wednesday Night Session"),
            (hour: 5, title: "Wednesday Morning Session"),
            (hour: 12, title: "Wednesday Afternoon Session"),
            (hour: 17, title: "Wednesday Evening Session"),
            (hour: 22, title: "Wednesday Night Session")
        ]

        for value in cases {
            let date = calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 15, hour: value.hour)
            )!
            XCTAssertEqual(
                AnalysisSession.sessionTitle(for: date, calendar: calendar),
                value.title
            )
        }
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
