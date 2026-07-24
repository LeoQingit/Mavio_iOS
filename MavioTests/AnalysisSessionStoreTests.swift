import CoreMedia
import XCTest
@testable import Mavio

final class AnalysisSessionStoreTests: XCTestCase {
    func testRestoreEntriesReturnValidatedSessionsAndPathsForOneOwnerNewestFirst() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let older = makeSession(
            owner: "user-a",
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let newer = makeSession(
            owner: "user-a",
            createdAt: Date(timeIntervalSince1970: 2_000)
        )
        let otherOwner = makeSession(owner: "user-b")
        let olderPaths = try await store.createProvisional(older)
        let newerPaths = try await store.createProvisional(newer)
        _ = try await store.createProvisional(otherOwner)

        let entries = try await store.restoreEntries(ownerUserID: "user-a")

        XCTAssertEqual(entries.map(\.session), [newer, older])
        XCTAssertEqual(
            entries.map(\.paths.directory),
            [newerPaths.directory, olderPaths.directory]
        )
        XCTAssertEqual(entries.map(\.paths.source), [newerPaths.source, olderPaths.source])
    }

    func testRestoreEntriesIgnoreManifestWhoseSessionIDDoesNotMatchItsDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let persisted = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(persisted)
        let mismatched = makeSession(owner: persisted.ownerUserID)
        try JSONEncoder().encode(mismatched).write(to: paths.manifest, options: .atomic)

        let entries = try await store.restoreEntries(ownerUserID: persisted.ownerUserID)

        XCTAssertTrue(entries.isEmpty)
    }

    func testRestoreEntriesIgnoreNoncanonicalSessionDirectoryName() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let sessionID = try XCTUnwrap(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        let session = makeSession(owner: "user-a", id: sessionID)
        let paths = try await store.createProvisional(session)
        let noncanonicalDirectory = paths.directory.deletingLastPathComponent()
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try FileManager.default.moveItem(at: paths.directory, to: noncanonicalDirectory)

        let entries = try await store.restoreEntries(ownerUserID: session.ownerUserID)

        XCTAssertTrue(entries.isEmpty)
    }

    func testRestoreEntriesIgnoreCanonicalNameSymbolicLinkToExternalSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let externalDirectory = root.deletingLastPathComponent()
            .appendingPathComponent("external-session-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: externalDirectory) }
        let store = AnalysisSessionStore(rootURL: root)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        try FileManager.default.moveItem(at: paths.directory, to: externalDirectory)
        try FileManager.default.createSymbolicLink(
            at: paths.directory,
            withDestinationURL: externalDirectory
        )

        let entries = try await store.restoreEntries(ownerUserID: session.ownerUserID)

        XCTAssertTrue(entries.isEmpty)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: externalDirectory.appendingPathComponent("analysis.json").path
            )
        )
    }

    func testAccountCleanupTargetIsOpaqueStableLowercaseSHA256() {
        let target = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")

        XCTAssertEqual(
            target.rawValue,
            "fc95297aa4f56781f0decb7d4bf59b1447f09b3611039b80188b1c6beb03ee6a"
        )
        XCTAssertEqual(target.rawValue.count, 64)
        XCTAssertNotNil(AnalysisAccountCleanupTarget(rawValue: target.rawValue))
        XCTAssertNil(AnalysisAccountCleanupTarget(rawValue: "../user-a"))
        XCTAssertNil(AnalysisAccountCleanupTarget(rawValue: String(repeating: "A", count: 64)))
        XCTAssertNil(AnalysisAccountCleanupTarget(rawValue: String(repeating: "a", count: 63)))
    }

    func testAccountCleanupDeletesOnlyValidatedCapturedDirectory() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AccountCleanup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let target = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")
        let otherTarget = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-b")
        let capturedDirectory = root.appendingPathComponent(target.rawValue, isDirectory: true)
        let otherDirectory = root.appendingPathComponent(otherTarget.rawValue, isDirectory: true)
        let external = root.deletingLastPathComponent()
            .appendingPathComponent("external-\(UUID().uuidString).mov")
        let deviceSettings = root.deletingLastPathComponent()
            .appendingPathComponent("device-settings-\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: external)
            try? FileManager.default.removeItem(at: deviceSettings)
        }
        for component in [
            "sessions/source.mov", "clips/clip.mov", "thumbnails/card.png",
            "exports/export.mov", "drafts/draft.json", "checkpoints/state.json",
            "staging/upload.partial", "temp/work.tmp", "cache/result.bin"
        ] {
            let url = capturedDirectory.appendingPathComponent(component)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data([1]).write(to: url)
        }
        try FileManager.default.createDirectory(at: otherDirectory, withIntermediateDirectories: true)
        try Data([2]).write(to: otherDirectory.appendingPathComponent("sentinel"))
        try Data([3]).write(to: external)
        try Data([4]).write(to: deviceSettings)

        try await store.deleteAccountData(target: target)

        XCTAssertFalse(FileManager.default.fileExists(atPath: capturedDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: otherDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: external.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: deviceSettings.path))
    }

    func testPersistedMediaTimeRoundTripsExactly() {
        let time = CMTime(value: 1001, timescale: 30_000)
        XCTAssertEqual(PersistedMediaTime(time).cmTime, time)
    }

    func testCorrectedSourceMetadataReplacesOnlyFinalFileFacts() throws {
        var original = makeSession(owner: "user-a")
        original.state = .failed
        original.failureKind = .preparing
        original.errorMessage = "Retry manually"
        let modificationDate = Date(timeIntervalSince1970: 4_000)
        let duration = CMTime(value: 18_018, timescale: 600)

        let corrected = original.correctedSourceMetadata(
            byteCount: 9_876,
            modificationDate: modificationDate,
            duration: duration
        )

        XCTAssertEqual(corrected.sourceByteCount, 9_876)
        XCTAssertEqual(corrected.sourceModificationDate, modificationDate)
        XCTAssertEqual(corrected.originalDuration.cmTime, duration)
        XCTAssertEqual(
            try manifestWithoutSourceMetadata(corrected),
            try manifestWithoutSourceMetadata(original)
        )
    }

    func testUsersCannotLoadEachOthersSessions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let source = root.appendingPathComponent("source.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: source)
        let session = makeSession(owner: "user-a")

        _ = try await store.create(session, sourceURL: source)
        let loaded = try await store.load(id: session.id, ownerUserID: "user-a")

        XCTAssertEqual(loaded, session)
        do {
            _ = try await store.load(id: session.id, ownerUserID: "user-b")
            XCTFail("Cross-user load should fail")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }
    }

    func testDeleteMoveFailureLeavesCompleteSessionLoadable() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(
            rootURL: root,
            sessionDirectoryMove: { _, _, _ in throw SessionDeletionFailure.expected }
        )
        let fixture = try await makeStoredSession(in: root, store: store, owner: "user-a")

        do {
            try await store.delete(id: fixture.session.id, ownerUserID: fixture.session.ownerUserID)
            XCTFail("A failed tombstone move must fail deletion")
        } catch {
            XCTAssertEqual(error as? SessionDeletionFailure, .expected)
        }

        let loaded = try await store.load(
            id: fixture.session.id,
            ownerUserID: fixture.session.ownerUserID
        )
        let listed = try await store.list(ownerUserID: fixture.session.ownerUserID)
        XCTAssertEqual(loaded, fixture.session)
        XCTAssertEqual(listed, [fixture.session])
        for artifact in fixture.localArtifacts {
            XCTAssertTrue(FileManager.default.fileExists(atPath: artifact.path), artifact.path)
        }
    }

    func testDeleteCommitHidesSessionWhenPhysicalCleanupFails() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(
            rootURL: root,
            sessionDirectoryRemoval: { _, _ in throw SessionDeletionFailure.expected }
        )
        let fixture = try await makeStoredSession(in: root, store: store, owner: "user-a")
        let retained = try await makeStoredSession(in: root, store: store, owner: "user-a")

        try await store.delete(id: fixture.session.id, ownerUserID: fixture.session.ownerUserID)

        do {
            _ = try await store.load(
                id: fixture.session.id,
                ownerUserID: fixture.session.ownerUserID
            )
            XCTFail("A committed deletion must hide the live session")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }
        let listed = try await store.list(ownerUserID: fixture.session.ownerUserID)
        XCTAssertEqual(listed, [retained.session])
        let pending = try pendingSessionDeletions(beside: fixture.paths.directory)
        XCTAssertEqual(pending.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: pending[0].path))
    }

    func testListRecoversPendingSessionDeletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let interruptedStore = AnalysisSessionStore(
            rootURL: root,
            sessionDirectoryRemoval: { _, _ in throw SessionDeletionFailure.expected }
        )
        let deleted = try await makeStoredSession(
            in: root,
            store: interruptedStore,
            owner: "user-a"
        )
        let retained = try await makeStoredSession(
            in: root,
            store: interruptedStore,
            owner: "user-a"
        )
        try await interruptedStore.delete(
            id: deleted.session.id,
            ownerUserID: deleted.session.ownerUserID
        )
        let pending = try XCTUnwrap(pendingSessionDeletions(beside: deleted.paths.directory).first)
        let sessionsDirectory = deleted.paths.directory.deletingLastPathComponent()
        let malformed = sessionsDirectory.appendingPathComponent(
            ".session-delete-not-a-transaction.pending",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: malformed, withIntermediateDirectories: false)
        let externalDirectory = root.appendingPathComponent("external-directory", isDirectory: true)
        try FileManager.default.createDirectory(at: externalDirectory, withIntermediateDirectories: true)
        let symlink = sessionsDirectory.appendingPathComponent(
            ".session-delete-\(UUID().uuidString)_\(UUID().uuidString).pending"
        )
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: externalDirectory)

        let recovered = try await AnalysisSessionStore(rootURL: root).list(ownerUserID: "user-a")

        XCTAssertEqual(recovered, [retained.session])
        XCTAssertFalse(FileManager.default.fileExists(atPath: pending.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: malformed.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: symlink.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalDirectory.path))
    }

    func testDeleteRemovesOnlyExactOwnerAndSessionDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let sharedID = UUID()
        let deleted = try await makeStoredSession(
            in: root,
            store: store,
            owner: "user-a",
            id: sharedID
        )
        let retainedForOwner = try await makeStoredSession(in: root, store: store, owner: "user-a")
        let retainedForOtherOwner = try await makeStoredSession(
            in: root,
            store: store,
            owner: "user-b",
            id: sharedID
        )

        try await store.delete(id: deleted.session.id, ownerUserID: "user-a")

        let ownerSessions = try await store.list(ownerUserID: "user-a")
        let otherOwnerSessions = try await store.list(ownerUserID: "user-b")
        XCTAssertEqual(ownerSessions, [retainedForOwner.session])
        XCTAssertEqual(otherOwnerSessions, [retainedForOtherOwner.session])
        XCTAssertTrue(FileManager.default.fileExists(atPath: retainedForOwner.paths.directory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: retainedForOtherOwner.paths.directory.path))
    }

    func testDeleteRemovesLocalArtifactsButPreservesExternalMedia() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let fixture = try await makeStoredSession(in: root, store: store, owner: "user-a")
        let exportedToPhotosSentinel = root.deletingLastPathComponent()
            .appendingPathComponent("exported-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: exportedToPhotosSentinel) }
        try Data([9, 8, 7]).write(to: exportedToPhotosSentinel)

        try await store.delete(id: fixture.session.id, ownerUserID: fixture.session.ownerUserID)

        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.paths.directory.path))
        for artifact in fixture.localArtifacts {
            XCTAssertFalse(FileManager.default.fileExists(atPath: artifact.path), artifact.path)
        }
        XCTAssertEqual(try Data(contentsOf: exportedToPhotosSentinel), Data([9, 8, 7]))
    }

    func testDeleteRejectsWrongOwnerAndPreservesSessions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let owned = try await makeStoredSession(in: root, store: store, owner: "user-a")
        let other = try await makeStoredSession(in: root, store: store, owner: "user-b")

        do {
            try await store.delete(id: owned.session.id, ownerUserID: "user-b")
            XCTFail("A different owner must not delete the session")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .missingSession)
        }

        let ownerSessions = try await store.list(ownerUserID: "user-a")
        let otherOwnerSessions = try await store.list(ownerUserID: "user-b")
        XCTAssertEqual(ownerSessions, [owned.session])
        XCTAssertEqual(otherOwnerSessions, [other.session])
        XCTAssertTrue(FileManager.default.fileExists(atPath: owned.paths.directory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.paths.directory.path))
    }

    func testProvisionalSessionExistsBeforeSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        var session = makeSession(owner: "user-a")
        session.sourceAvailability = .photoAsset
        session.sourceAssetIdentifier = "photo-id"

        let paths = try await store.createProvisional(session)

        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
    }

    func testProvisionalManifestFailurePreservesRecoverableRecordingDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = ManifestStagingPolicyFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let identity = UserSessionIdentity(userID: "user-a", generation: 5)
        let draft = try await store.createRecordingDraft(
            startedAt: Date(timeIntervalSince1970: 3_000),
            identity: identity
        )
        try Data([1, 2, 3]).write(to: draft.output)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let analysisManifest = draft.directory.appendingPathComponent("analysis.json")
        fileManager.beginFailingManifestStagingPolicy()

        do {
            _ = try await store.createProvisional(session)
            XCTFail("The injected manifest policy failure should reject provisional creation")
        } catch {
            XCTAssertEqual(error as? ManifestTransactionFailure, .expected)
        }

        XCTAssertTrue(fileManager.fileExists(atPath: draft.manifest.path))
        XCTAssertTrue(fileManager.fileExists(atPath: draft.output.path))
        XCTAssertFalse(fileManager.fileExists(atPath: analysisManifest.path))
    }

    func testProvisionalManifestFailureRemovesOrdinarySessionDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = ManifestStagingPolicyFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let session = makeSession(owner: "user-a")
        fileManager.beginFailingManifestStagingPolicy()

        do {
            _ = try await store.createProvisional(session)
            XCTFail("The injected manifest policy failure should reject provisional creation")
        } catch {
            XCTAssertEqual(error as? ManifestTransactionFailure, .expected)
        }

        let remainingPaths = FileManager.default.enumerator(atPath: root.path)?.allObjects
            .compactMap { $0 as? String } ?? []
        XCTAssertFalse(remainingPaths.contains { $0.contains(session.id.uuidString.lowercased()) })
    }

    func testExternalSourceInstallCopiesAndLeavesInputInPlace() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = AnalysisSessionStore(rootURL: root)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        let incoming = root.appendingPathComponent("incoming.mov")
        try Data([1, 2, 3]).write(to: incoming)

        try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")

        XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: incoming.path))
        XCTAssertTrue(try partialFiles(in: paths.directory).isEmpty)
    }

    func testOwnerDirectorySourceInstallMovesAndConsumesInput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        let incoming = paths.directory.appendingPathComponent("source-preparation-attempt.mov")
        try Data([4, 5, 6]).write(to: incoming)

        try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")

        XCTAssertEqual(try Data(contentsOf: paths.source), Data([4, 5, 6]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: incoming.path))
        XCTAssertTrue(try partialFiles(in: paths.directory).isEmpty)
    }

    func testRecordedSourceFinalizationRenamesDraftOutputDirectlyWithoutCopying() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let draftPaths = try await store.createRecordingDraft(
            startedAt: Date(timeIntervalSince1970: 3_000),
            identity: identity
        )
        let session = makeSession(owner: identity.userID, id: draftPaths.draft.sessionID)
        let sessionPaths = try await store.createProvisional(session)
        try Data([7, 8, 9]).write(to: draftPaths.output)
        let inputFileNumber = try XCTUnwrap(
            FileManager.default.attributesOfItem(atPath: draftPaths.output.path)[.systemFileNumber]
                as? NSNumber
        )

        try await store.finalizeRecordedSourceByMoving(
            draftPaths.output,
            for: session,
            expectedOwnerUserID: identity.userID
        )

        XCTAssertEqual(try Data(contentsOf: sessionPaths.source), Data([7, 8, 9]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: draftPaths.output.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: draftPaths.manifest.path))
        XCTAssertEqual(
            try FileManager.default.attributesOfItem(atPath: sessionPaths.source.path)[
                .systemFileNumber
            ] as? NSNumber,
            inputFileNumber
        )
    }

    func testRecordedSourceFinalizationAppliesPolicyToExistingOutputAndFinalSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let probe = RecordedOutputPolicyProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordedSourceMove: { fileManager, input, source in
                try probe.inspect(fileManager: fileManager, input: input)
                try fileManager.moveItem(at: input, to: source)
            },
            recordingOutputPolicy: { fileManager, url, protection in
                try probe.applyPolicy(
                    fileManager: fileManager,
                    url: url,
                    protection: protection
                )
            }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        try Data([7, 8, 9]).write(to: draft.output)

        try await store.finalizeRecordedSourceByMoving(
            draft.output,
            for: session,
            expectedOwnerUserID: identity.userID
        )

        XCTAssertEqual(probe.policyURL, draft.output.standardizedFileURL)
        XCTAssertEqual(probe.protection, .completeUnlessOpen)
        XCTAssertEqual(probe.input, draft.output.standardizedFileURL)
        XCTAssertTrue(probe.isExcludedFromBackup)
        XCTAssertTrue(
            try paths.source.resourceValues(forKeys: [.isExcludedFromBackupKey])
                .isExcludedFromBackup == true
        )
    }

    func testRecordedSourceFinalizationRejectsExternalCrossSessionAndWrongOwnerInputs() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let first = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let firstSession = makeSession(owner: identity.userID, id: first.draft.sessionID)
        _ = try await store.createProvisional(firstSession)
        try Data([1]).write(to: first.output)
        let second = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([2]).write(to: second.output)
        let external = root.appendingPathComponent("external.mov")
        try Data([3]).write(to: external)

        for input in [external, second.output] {
            do {
                try await store.finalizeRecordedSourceByMoving(
                    input,
                    for: firstSession,
                    expectedOwnerUserID: identity.userID
                )
                XCTFail("Recorded finalization must reject non-Draft input")
            } catch {
                XCTAssertEqual(
                    error as? AnalysisSessionStoreError,
                    .invalidRecordedSourceLocation
                )
            }
        }
        do {
            try await store.finalizeRecordedSourceByMoving(
                first.output,
                for: firstSession,
                expectedOwnerUserID: "user-b"
            )
            XCTFail("Recorded finalization must reject an owner mismatch")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .ownerMismatch)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: first.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: external.path))
    }

    func testRecordedSourceFinalizationRejectsSymbolicLinkOutput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        let target = draft.directory.appendingPathComponent("recording-target.mov")
        try Data([1, 2, 3]).write(to: target)
        try FileManager.default.createSymbolicLink(at: draft.output, withDestinationURL: target)

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                for: session,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("Recorded finalization must reject symbolic links")
        } catch {
            XCTAssertEqual(
                error as? AnalysisSessionStoreError,
                .invalidRecordedSourceLocation
            )
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
    }

    func testRecordedSourceFinalizationRejectsNoncanonicalPersistedDestination() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 7)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        var persistedObject = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(
                    makeSession(owner: identity.userID, id: draft.draft.sessionID)
                )
            ) as? [String: Any]
        )
        persistedObject["sourceFileName"] = "alternate.mov"
        let persisted = try JSONDecoder().decode(
            AnalysisSession.self,
            from: JSONSerialization.data(withJSONObject: persistedObject)
        )
        _ = try await store.createProvisional(persisted)
        let canonical = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        try Data([1, 2, 3]).write(to: draft.output)

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                for: canonical,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("Recorded finalization must require a canonical persisted destination")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .invalidRecordingDraft)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: draft.directory.appendingPathComponent("alternate.mov").path
            )
        )
    }

    func testRecordedMoveFailurePreservesRecoverableDraftWithoutCopyFallback() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(
            rootURL: root,
            recordedSourceMove: { _, _, _ in throw RecordingMoveFailure.expected }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 9)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        try Data([4, 5, 6]).write(to: draft.output)

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                for: session,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("The injected rename failure should fail formalization")
        } catch {
            XCTAssertEqual(error as? RecordingMoveFailure, .expected)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
    }

    func testDraftManifestRemovalFailureSurfacesAndCanCleanJournalLater() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = RecordingManifestRemovalFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let identity = UserSessionIdentity(userID: "user-a", generation: 9)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        try Data([4, 5, 6]).write(to: draft.output)

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                for: session,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("Journal cleanup failure must keep formalization recoverable")
        } catch {
            XCTAssertEqual(error as? RecordingManifestRemovalFailure, .expected)
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([4, 5, 6]))
        let committed = try await store.load(id: session.id, ownerUserID: identity.userID)
        XCTAssertEqual(committed, session)
        XCTAssertEqual(
            try JSONDecoder().decode(
                RecordingDraft.self,
                from: Data(contentsOf: draft.manifest)
            ).finalizationState,
            .sourceMovePrepared
        )

        do {
            try await store.finalizeRecordedSourceByMoving(
                root.appendingPathComponent("missing-external.mov"),
                for: session,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("A resumed finalization must still require the exact Draft output path")
        } catch {
            XCTAssertEqual(
                error as? AnalysisSessionStoreError,
                .invalidRecordedSourceLocation
            )
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))

        try await store.finalizeRecordedSourceByMoving(
            draft.output,
            for: session,
            expectedOwnerUserID: identity.userID
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([4, 5, 6]))
    }

    func testRecordedManifestFailureAfterMoveReloadsAndReconcilesTransaction() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let replacement = OneShotRecordedManifestReplacement()
        let store = AnalysisSessionStore(
            rootURL: root,
            manifestReplacement: { fileManager, final, staging, backupName in
                try replacement.replace(
                    fileManager: fileManager,
                    final: final,
                    staging: staging,
                    backupName: backupName
                )
            }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 13)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        try Data([4, 5, 6, 7]).write(to: draft.output)
        let corrected = session.correctedSourceMetadata(
            byteCount: 4,
            modificationDate: Date(timeIntervalSince1970: 4_000),
            duration: CMTime(seconds: 4, preferredTimescale: 600)
        )

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                correctedSession: corrected,
                replacing: session,
                expectedIdentity: UserSessionIdentity(
                    userID: identity.userID,
                    generation: identity.generation + 1
                )
            )
            XCTFail("A stale account generation must not formalize the recording")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .ownerMismatch)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                correctedSession: corrected,
                replacing: session,
                expectedIdentity: identity
            )
            XCTFail("The injected manifest replacement failure should interrupt formalization")
        } catch {
            XCTAssertEqual(error as? RecordedManifestReplacementFailure, .expected)
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        let interrupted = try await store.load(id: session.id, ownerUserID: identity.userID)
        XCTAssertEqual(interrupted, session)

        let reloadedStore = AnalysisSessionStore(rootURL: root)
        let reloaded = try await reloadedStore.load(id: session.id, ownerUserID: identity.userID)
        try await reloadedStore.finalizeRecordedSourceByMoving(
            draft.output,
            correctedSession: corrected,
            replacing: reloaded,
            expectedIdentity: identity
        )

        let reconciled = try await reloadedStore.load(
            id: session.id,
            ownerUserID: identity.userID
        )
        XCTAssertEqual(reconciled, corrected)
        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([4, 5, 6, 7]))
    }

    func testRecordingDraftCannotConsumeSourceInstalledByPhotoCopyPath() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 9)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let session = makeSession(owner: identity.userID, id: draft.draft.sessionID)
        let paths = try await store.createProvisional(session)
        let external = root.appendingPathComponent("photo-import.mov")
        try Data([9, 8, 7]).write(to: external)
        try await store.installSource(
            external,
            for: session,
            expectedOwnerUserID: identity.userID
        )

        do {
            try await store.finalizeRecordedSourceByMoving(
                draft.output,
                for: session,
                expectedOwnerUserID: identity.userID
            )
            XCTFail("An unprepared Draft must not claim a source installed by copying")
        } catch {
            XCTAssertEqual(
                error as? AnalysisSessionStoreError,
                .invalidRecordedSourceLocation
            )
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: external.path))
        XCTAssertEqual(try Data(contentsOf: paths.source), Data([9, 8, 7]))
    }

    func testOrphanCleanupRemovesOnlyRecordingArtifactsWithoutValidManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        try Data([1]).write(to: draft.output)
        let recoverablePartial = draft.directory.appendingPathComponent("recording_trim.partial")
        try Data([2]).write(to: recoverablePartial)

        let sessionsDirectory = draft.directory.deletingLastPathComponent()
        let orphanDirectory = sessionsDirectory
            .appendingPathComponent(UUID().uuidString.lowercased(), isDirectory: true)
        try FileManager.default.createDirectory(
            at: orphanDirectory,
            withIntermediateDirectories: true
        )
        let orphanOutput = orphanDirectory.appendingPathComponent("recording_orphan.mov")
        let orphanPartial = orphanDirectory.appendingPathComponent("recording_orphan.tmp")
        let unrelated = orphanDirectory.appendingPathComponent("notes.txt")
        let corruptManifest = orphanDirectory.appendingPathComponent(".recording-draft.json")
        let artifactDirectory = orphanDirectory.appendingPathComponent(
            "recording_cache.tmp",
            isDirectory: true
        )
        let artifactDirectoryContents = artifactDirectory.appendingPathComponent("keep.txt")
        let symlinkTarget = orphanDirectory.appendingPathComponent("keep-target.txt")
        let artifactSymlink = orphanDirectory.appendingPathComponent("recording_link.temp")
        try Data([3]).write(to: orphanOutput)
        try Data([4]).write(to: orphanPartial)
        try Data([5]).write(to: unrelated)
        try Data("not-json".utf8).write(to: corruptManifest)
        try FileManager.default.createDirectory(
            at: artifactDirectory,
            withIntermediateDirectories: true
        )
        try Data([7]).write(to: artifactDirectoryContents)
        try Data([8]).write(to: symlinkTarget)
        try FileManager.default.createSymbolicLink(
            at: artifactSymlink,
            withDestinationURL: symlinkTarget
        )

        let formalSession = makeSession(owner: identity.userID)
        let formalPaths = try await store.createProvisional(formalSession)
        let formalPartial = formalPaths.directory.appendingPathComponent("recording_retry.temp")
        try Data([6]).write(to: formalPartial)

        try await store.removeOrphanRecordingTemporaryFiles(ownerUserID: identity.userID)

        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draft.output.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: recoverablePartial.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: orphanOutput.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphanPartial.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: artifactDirectoryContents.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: artifactSymlink.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: symlinkTarget.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: formalPartial.path))
    }

    func testOrphanCleanupRemovesValidDraftWhenCanonicalOutputIsMissing() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let draft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: draft.directory.path))
        let drafts = try await store.listRecordingDrafts(ownerUserID: identity.userID)
        XCTAssertTrue(drafts.isEmpty)
    }

    func testDiscardTombstoneSurvivesCrashAndColdCleanupRemovesLateValidOutput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)

        let tombstone = try await store.markRecordingDraftDiscarded(
            paths.draft,
            expectedIdentity: identity
        )
        try Data([1, 2, 3]).write(to: paths.output)

        XCTAssertEqual(tombstone.finalizationState, .discarded)
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.output.path))

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
        let recovered = try await store.listRecordingDrafts(ownerUserID: identity.userID)
        XCTAssertTrue(recovered.isEmpty)
    }

    func testDiscardTombstoneRejectsDifferentOwnerWithoutDeletingEitherDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let original = UserSessionIdentity(userID: "user-a", generation: 11)
        let other = UserSessionIdentity(userID: "user-b", generation: 12)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: original)

        do {
            _ = try await store.markRecordingDraftDiscarded(
                paths.draft,
                expectedIdentity: other
            )
            XCTFail("A different owner must not tombstone the Draft")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .ownerMismatch)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.directory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
    }

    func testDiscardTombstoneCleanupDoesNotFollowCanonicalOutputSymlink() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let outside = root.appendingPathComponent("outside.mov")
        try Data([9, 8, 7]).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: paths.output,
            withDestinationURL: outside
        )
        _ = try await store.markRecordingDraftDiscarded(
            paths.draft,
            expectedIdentity: identity
        )

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
        XCTAssertEqual(try Data(contentsOf: outside), Data([9, 8, 7]))
    }

    func testDiscardWriteFailureInvalidatesOwnedDraftWithoutFollowingOutputSymlink() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = RecordingDraftStoreWriteFailureProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingDraftWrite: { data, url in try writer.write(data, to: url) }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let outside = root.appendingPathComponent("outside.mov")
        try Data([9, 8, 7]).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: paths.output,
            withDestinationURL: outside
        )
        writer.startFailingWrites()

        let tombstone = try await store.markRecordingDraftDiscarded(
            paths.draft,
            expectedIdentity: identity
        )

        XCTAssertEqual(tombstone.finalizationState, .discarded)
        XCTAssertFalse(FileManager.default.fileExists(atPath: paths.directory.path))
        XCTAssertEqual(try Data(contentsOf: outside), Data([9, 8, 7]))
    }

    func testDiscardFallbackRejectsSymlinkedOwnerDirectoryWithoutDeletingOutsideDraft() async throws {
        let temporary = FileManager.default.temporaryDirectory
        let root = temporary.appendingPathComponent(UUID().uuidString)
        let outsideOwner = temporary.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outsideOwner)
        }
        let writer = RecordingDraftStoreWriteFailureProbe()
        let store = AnalysisSessionStore(
            rootURL: root,
            recordingDraftWrite: { data, url in try writer.write(data, to: url) }
        )
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let paths = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let ownerDirectory = paths.directory
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        try FileManager.default.moveItem(at: ownerDirectory, to: outsideOwner)
        try FileManager.default.createSymbolicLink(
            at: ownerDirectory,
            withDestinationURL: outsideOwner
        )
        writer.startFailingWrites()

        do {
            _ = try await store.markRecordingDraftDiscarded(
                paths.draft,
                expectedIdentity: identity
            )
            XCTFail("A symlinked owner directory must be rejected")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .invalidRecordingDraft)
        }

        let outsideDraft = outsideOwner
            .appendingPathComponent("sessions", isDirectory: true)
            .appendingPathComponent(paths.draft.sessionID.uuidString.lowercased(), isDirectory: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outsideDraft.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
    }

    func testOrphanCleanupRemovesInvalidDraftWithDirectoryOutputAndStructuralChildren() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let directoryOutputDraft = try await store.createRecordingDraft(
            startedAt: Date(),
            identity: identity
        )
        try FileManager.default.createDirectory(
            at: directoryOutputDraft.output,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: directoryOutputDraft.directory.appendingPathComponent("thumbnails"),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: directoryOutputDraft.directory.appendingPathComponent("exports"),
            withIntermediateDirectories: true
        )

        let missingOutputDraft = try await store.createRecordingDraft(
            startedAt: Date().addingTimeInterval(1),
            identity: identity
        )
        try FileManager.default.createDirectory(
            at: missingOutputDraft.directory.appendingPathComponent("thumbnails"),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: missingOutputDraft.directory.appendingPathComponent("exports"),
            withIntermediateDirectories: true
        )

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: directoryOutputDraft.directory.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: missingOutputDraft.directory.path))
        let drafts = try await store.listRecordingDrafts(ownerUserID: identity.userID)
        XCTAssertTrue(drafts.isEmpty)
    }

    func testOrphanCleanupRejectsSymlinkAndWrongOwnerDraftOutputsWithoutFollowingTargets() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let identity = UserSessionIdentity(userID: "user-a", generation: 11)
        let symlinkDraft = try await store.createRecordingDraft(startedAt: Date(), identity: identity)
        let target = root.appendingPathComponent("outside.mov")
        try Data([9, 8, 7]).write(to: target)
        try FileManager.default.createSymbolicLink(
            at: symlinkDraft.output,
            withDestinationURL: target
        )

        let wrongOwnerDraft = try await store.createRecordingDraft(
            startedAt: Date().addingTimeInterval(1),
            identity: identity
        )
        try Data([1, 2, 3]).write(to: wrongOwnerDraft.output)
        let wrongOwner = RecordingDraft(
            sessionID: wrongOwnerDraft.draft.sessionID,
            ownerUserID: "user-b",
            userSessionGeneration: identity.generation,
            startedAt: wrongOwnerDraft.draft.startedAt
        )
        try JSONEncoder().encode(wrongOwner).write(to: wrongOwnerDraft.manifest, options: .atomic)

        try await store.removeOrphanRecordingTemporaryFiles(
            ownerUserID: identity.userID,
            includingUncommittedOutputs: true
        )

        XCTAssertEqual(try Data(contentsOf: target), Data([9, 8, 7]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: symlinkDraft.directory.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: wrongOwnerDraft.directory.path))
        let drafts = try await store.listRecordingDrafts(ownerUserID: identity.userID)
        XCTAssertTrue(drafts.isEmpty)
    }

    func testFailedSourceInstallRemovesPartialFile() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = PartialPolicyFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        let incoming = root.appendingPathComponent("incoming.mov")
        try Data([1, 2, 3]).write(to: incoming)

        do {
            try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")
            XCTFail("Installing a source with a partial policy failure should fail")
        } catch {
            XCTAssertTrue(try partialFiles(in: paths.directory, fileManager: fileManager).isEmpty)
            XCTAssertFalse(fileManager.fileExists(atPath: paths.source.path))
        }
    }

    func testSourceInstallReplacesExistingSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        try Data([0]).write(to: paths.source)
        let incoming = root.appendingPathComponent("incoming.mov")
        try Data([1, 2, 3]).write(to: incoming)

        try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")

        XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3]))
        XCTAssertTrue(try partialFiles(in: paths.directory).isEmpty)
    }

    func testFailedOwnerDirectoryReplacementPreservesExistingFinalSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = PartialPolicyFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        try Data([9, 9, 9]).write(to: paths.source)
        let incoming = paths.directory.appendingPathComponent("source-preparation-attempt.mov")
        try Data([1, 2, 3]).write(to: incoming)

        do {
            try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")
            XCTFail("Installing with a partial policy failure should fail")
        } catch {
            XCTAssertEqual(try Data(contentsOf: paths.source), Data([9, 9, 9]))
            XCTAssertTrue(try partialFiles(in: paths.directory, fileManager: fileManager).isEmpty)
        }
    }

    func testErrorAfterReplacementRestoresExistingFinalSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = FileManager()
        let store = AnalysisSessionStore(
            rootURL: root,
            fileManager: fileManager,
            sourceReplacement: { fileManager, final, partial, backupName in
                _ = try fileManager.replaceItemAt(
                    final,
                    withItemAt: partial,
                    backupItemName: backupName,
                    options: .withoutDeletingBackupItem
                )
                throw PostReplacementFailure.expected
            }
        )
        let session = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(session)
        try Data([9, 9, 9]).write(to: paths.source)
        let incoming = paths.directory.appendingPathComponent("source-preparation-attempt.mov")
        try Data([1, 2, 3]).write(to: incoming)

        do {
            try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")
            XCTFail("An error after replacement should fail installation")
        } catch {
            XCTAssertEqual(try Data(contentsOf: paths.source), Data([9, 9, 9]))
            XCTAssertTrue(try partialFiles(in: paths.directory, fileManager: fileManager).isEmpty)
        }
    }

    func testCompareAndSwapSaveReplacesExpectedManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let original = makeSession(owner: "user-a")
        _ = try await store.createProvisional(original)
        var candidate = original
        candidate.state = .active

        try await store.save(
            candidate,
            replacing: original,
            expectedOwnerUserID: "user-a"
        )

        let loaded = try await store.load(id: original.id, ownerUserID: "user-a")
        XCTAssertEqual(loaded, candidate)
    }

    func testCompareAndSwapSaveRejectsStaleExpectedManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let original = makeSession(owner: "user-a")
        _ = try await store.createProvisional(original)
        var newer = original
        newer.state = .active
        try await store.save(newer, expectedOwnerUserID: "user-a")
        var staleCandidate = original
        staleCandidate.state = .failed

        do {
            try await store.save(
                staleCandidate,
                replacing: original,
                expectedOwnerUserID: "user-a"
            )
            XCTFail("A stale expected manifest must reject the candidate")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .staleWrite)
        }
        let loaded = try await store.load(id: original.id, ownerUserID: "user-a")
        XCTAssertEqual(loaded, newer)
    }

    func testManifestStagingPolicyFailurePreservesExistingManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = ManifestStagingPolicyFailingFileManager()
        let store = AnalysisSessionStore(rootURL: root, fileManager: fileManager)
        let original = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(original)
        var candidate = original
        candidate.state = .active
        fileManager.beginFailingManifestStagingPolicy()

        do {
            try await store.save(
                candidate,
                replacing: original,
                expectedOwnerUserID: "user-a"
            )
            XCTFail("A staging policy failure must reject the candidate")
        } catch {
            XCTAssertEqual(error as? ManifestTransactionFailure, .expected)
        }

        let loaded = try await store.load(id: original.id, ownerUserID: "user-a")
        XCTAssertEqual(loaded, original)
        XCTAssertTrue(try manifestTransactionArtifacts(in: paths.directory).isEmpty)
    }

    func testManifestReplacementFailureRestoresExistingManifest() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = FileManager()
        let store = AnalysisSessionStore(
            rootURL: root,
            fileManager: fileManager,
            manifestReplacement: { fileManager, final, staging, backupName in
                _ = try fileManager.replaceItemAt(
                    final,
                    withItemAt: staging,
                    backupItemName: backupName,
                    options: .withoutDeletingBackupItem
                )
                throw ManifestTransactionFailure.expected
            }
        )
        let original = makeSession(owner: "user-a")
        let paths = try await store.createProvisional(original)
        var candidate = original
        candidate.state = .active

        do {
            try await store.save(
                candidate,
                replacing: original,
                expectedOwnerUserID: "user-a"
            )
            XCTFail("A replacement failure must restore the old manifest")
        } catch {
            XCTAssertEqual(error as? ManifestTransactionFailure, .expected)
        }

        let loaded = try await store.load(id: original.id, ownerUserID: "user-a")
        XCTAssertEqual(loaded, original)
        XCTAssertTrue(try manifestTransactionArtifacts(in: paths.directory).isEmpty)
    }

    func testCompareAndSwapRollbackCannotOverwriteConcurrentNewerSave() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let original = makeSession(owner: "user-a")
        _ = try await store.createProvisional(original)
        var candidate = original
        candidate.state = .active
        try await store.save(candidate, replacing: original, expectedOwnerUserID: "user-a")
        var newer = candidate
        newer.state = .failed
        try await store.save(newer, expectedOwnerUserID: "user-a")

        do {
            try await store.save(
                original,
                replacing: candidate,
                expectedOwnerUserID: "user-a"
            )
            XCTFail("Rollback must not overwrite a newer durable manifest")
        } catch {
            XCTAssertEqual(error as? AnalysisSessionStoreError, .staleWrite)
        }
        let loaded = try await store.load(id: original.id, ownerUserID: "user-a")
        XCTAssertEqual(loaded, newer)
    }

    func testUserIdentitySurvivesTokenRefreshButChangesAcrossLogout() async throws {
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        let initialIdentity = await userCore.currentIdentity()
        let initial = try XCTUnwrap(initialIdentity)

        await userCore.update(token: Token(token: "refreshed"))
        let refreshed = await userCore.currentIdentity()
        XCTAssertEqual(refreshed, initial)

        await userCore.clearSession()
        await userCore.update(user: User(id: "user-a"))
        let relogged = await userCore.currentIdentity()
        XCTAssertNotEqual(relogged, initial)
    }

    func testFailedCreateRemovesPartialSessionDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let session = makeSession(owner: "user-a")

        do {
            _ = try await store.create(
                session,
                sourceURL: root.appendingPathComponent("missing-source.mov")
            )
            XCTFail("Creating from a missing source should fail")
        } catch {
            let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
            let names = enumerator?.compactMap { ($0 as? URL)?.lastPathComponent } ?? []
            XCTAssertFalse(names.contains(session.id.uuidString.lowercased()))
        }
    }

    func testLegacySessionWithoutPlaybackFieldsStillDecodes() throws {
        var session = makeSession(owner: "legacy-user")
        session.clips = [
            AnalysisSessionClip(
                id: UUID(),
                displayOrder: 7,
                sourceRange: PersistedMediaTimeRange(
                    CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
                ),
                memberHitIDs: [],
                thumbnailFileName: "clip.png",
                cachedExportFileName: nil
            )
        ]
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any]
        )
        object.removeValue(forKey: "selectedClipID")
        object.removeValue(forKey: "selectedPlaybackPosition")
        object.removeValue(forKey: "originalMaximumClipOrdinal")

        let decoded = try JSONDecoder().decode(
            AnalysisSession.self,
            from: JSONSerialization.data(withJSONObject: object)
        )

        XCTAssertNil(decoded.selectedClipID)
        XCTAssertNil(decoded.selectedPlaybackPosition)
        XCTAssertNil(decoded.originalMaximumClipOrdinal)
        XCTAssertEqual(decoded.maximumClipOrdinal, 7)
    }

    func testLegacyActiveStatesDecodePausedWithoutLosingPhase() throws {
        for rawState in ["preparing", "analyzing"] {
            var object = try XCTUnwrap(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(makeSession(owner: "legacy")))
                    as? [String: Any]
            )
            object["state"] = rawState
            object["stageName"] = "Creating clips"
            ["phase", "failureKind", "sourceAvailability", "sourceAssetIdentifier"]
                .forEach { object.removeValue(forKey: $0) }
            let decoded = try JSONDecoder().decode(
                AnalysisSession.self,
                from: JSONSerialization.data(withJSONObject: object)
            )
            XCTAssertEqual(decoded.state, .paused)
            XCTAssertEqual(decoded.resolvedPhase, .creatingClips)
            XCTAssertEqual(decoded.resolvedSourceAvailability, .localFile)
        }
    }

    func testLegacyCompletedSessionRetainsOutputs() throws {
        var session = makeSession(owner: "legacy")
        let hit = AnalysisSessionHit(
            id: UUID(),
            timeRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600))
            ),
            confidence: 0.9,
            label: "Forehand"
        )
        let clip = AnalysisSessionClip(
            id: UUID(),
            displayOrder: 1,
            sourceRange: PersistedMediaTimeRange(
                CMTimeRange(start: .zero, duration: CMTime(seconds: 2, preferredTimescale: 600))
            ),
            memberHitIDs: [hit.id],
            thumbnailFileName: "clip.png",
            cachedExportFileName: "clip.mov"
        )
        session.state = .completed
        session.detectedHitCount = 7
        session.detectedClipCount = 3
        session.hits = [hit]
        session.clips = [clip]
        session.keepRanges = [clip.sourceRange]
        session.selectedClipID = clip.id
        session.selectedPlaybackPosition = PersistedMediaTime(clip.sourceRange.cmTimeRange.start)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any]
        )
        ["phase", "failureKind", "sourceAvailability", "sourceAssetIdentifier"]
            .forEach { object.removeValue(forKey: $0) }
        let decoded = try JSONDecoder().decode(
            AnalysisSession.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertEqual(decoded.state, .completed)
        XCTAssertEqual(decoded.detectedHitCount, 7)
        XCTAssertEqual(decoded.detectedClipCount, 3)
        XCTAssertEqual(decoded.hits, [hit])
        XCTAssertEqual(decoded.clips, [clip])
        XCTAssertEqual(decoded.keepRanges, [clip.sourceRange])
        XCTAssertEqual(decoded.selectedClipID, clip.id)
        XCTAssertEqual(decoded.selectedPlaybackPosition, session.selectedPlaybackPosition)
    }

    private func makeSession(
        owner: String,
        id: UUID = UUID(),
        createdAt: Date = Date(timeIntervalSince1970: 1_000)
    ) -> AnalysisSession {
        AnalysisSession(
            id: id,
            ownerUserID: owner,
            title: "Morning Session",
            createdAt: createdAt,
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 3,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(CMTime(seconds: 10, preferredTimescale: 600)),
            analysisOptionsVersion: 1,
            state: .paused,
            phase: .preparingVideo,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Preparing video",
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
    }

    private func makeStoredSession(
        in root: URL,
        store: AnalysisSessionStore,
        owner: String,
        id: UUID = UUID()
    ) async throws -> (
        session: AnalysisSession,
        paths: AnalysisSessionPaths,
        localArtifacts: [URL]
    ) {
        let session = makeSession(owner: owner, id: id)
        let input = root.appendingPathComponent("input-\(id.uuidString).mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([0, 1, 2]).write(to: input)
        let paths = try await store.create(session, sourceURL: input)
        let thumbnail = paths.thumbnails.appendingPathComponent("card.png")
        let cachedExport = paths.exports.appendingPathComponent("clip.mov")
        try Data([3]).write(to: thumbnail)
        try Data([4]).write(to: paths.checkpoint)
        try Data([5]).write(to: cachedExport)
        return (
            session,
            paths,
            [paths.manifest, paths.source, thumbnail, paths.checkpoint, cachedExport]
        )
    }

    private func pendingSessionDeletions(beside sessionDirectory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: sessionDirectory.deletingLastPathComponent(),
            includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.hasPrefix(".session-delete")
                && $0.lastPathComponent.hasSuffix(".pending")
        }
    }

    private func partialFiles(
        in directory: URL,
        fileManager: FileManager = .default
    ) throws -> [URL] {
        try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasSuffix(".partial") }
    }

    private func manifestTransactionArtifacts(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.hasPrefix(".analysis-manifest-")
        }
    }

    private func manifestWithoutSourceMetadata(_ session: AnalysisSession) throws -> NSDictionary {
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any]
        )
        ["sourceByteCount", "sourceModificationDate", "originalDuration"]
            .forEach { object.removeValue(forKey: $0) }
        return object as NSDictionary
    }
}

private enum SessionDeletionFailure: Error, Equatable {
    case expected
}

private enum RecordingMoveFailure: Error, Equatable {
    case expected
}

private enum RecordingManifestRemovalFailure: Error, Equatable {
    case expected
}

private enum RecordedManifestReplacementFailure: Error, Equatable {
    case expected
}

private final class OneShotRecordedManifestReplacement: @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFail = true

    func replace(
        fileManager: FileManager,
        final: URL,
        staging: URL,
        backupName: String
    ) throws {
        let fail = lock.withLock {
            defer { shouldFail = false }
            return shouldFail
        }
        if fail { throw RecordedManifestReplacementFailure.expected }
        _ = try fileManager.replaceItemAt(
            final,
            withItemAt: staging,
            backupItemName: backupName,
            options: .withoutDeletingBackupItem
        )
    }
}

private final class RecordingManifestRemovalFailingFileManager: FileManager, @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFailManifestRemoval = true

    override func removeItem(at URL: URL) throws {
        let shouldFail = lock.withLock {
            guard URL.lastPathComponent == ".recording-draft.json",
                  shouldFailManifestRemoval else {
                return false
            }
            shouldFailManifestRemoval = false
            return true
        }
        if shouldFail {
            throw RecordingManifestRemovalFailure.expected
        }
        try super.removeItem(at: URL)
    }
}

private final class RecordedOutputPolicyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var policyObservation: (URL, FileProtectionType)?
    private var moveObservation: (URL, Bool)?

    var policyURL: URL? { lock.withLock { policyObservation?.0 } }
    var protection: FileProtectionType? { lock.withLock { policyObservation?.1 } }
    var input: URL? { lock.withLock { moveObservation?.0 } }
    var isExcludedFromBackup: Bool { lock.withLock { moveObservation?.1 == true } }

    func applyPolicy(
        fileManager: FileManager,
        url: URL,
        protection: FileProtectionType
    ) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        try fileManager.setAttributes(
            [.protectionKey: protection],
            ofItemAtPath: url.path
        )
        lock.withLock {
            policyObservation = (url.standardizedFileURL, protection)
        }
    }

    func inspect(fileManager: FileManager, input: URL) throws {
        let isExcluded = try input.resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup == true
        lock.withLock {
            moveObservation = (input.standardizedFileURL, isExcluded)
        }
    }
}

private final class PartialPolicyFailingFileManager: FileManager {
    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        if path.hasSuffix(".partial") {
            throw PartialPolicyFailure.expected
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private enum PartialPolicyFailure: Error {
    case expected
}

private enum PostReplacementFailure: Error {
    case expected
}

private final class ManifestStagingPolicyFailingFileManager: FileManager {
    private var shouldFail = false

    func beginFailingManifestStagingPolicy() {
        shouldFail = true
    }

    override func setAttributes(
        _ attributes: [FileAttributeKey: Any],
        ofItemAtPath path: String
    ) throws {
        if shouldFail && path.contains(".analysis-manifest-") && path.hasSuffix(".staging") {
            throw ManifestTransactionFailure.expected
        }
        try super.setAttributes(attributes, ofItemAtPath: path)
    }
}

private enum ManifestTransactionFailure: Error {
    case expected
}

private final class RecordingDraftStoreWriteFailureProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var isFailing = false

    func startFailingWrites() {
        lock.withLock { isFailing = true }
    }

    func write(_ data: Data, to url: URL) throws {
        if lock.withLock({ isFailing }) {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
    }
}
