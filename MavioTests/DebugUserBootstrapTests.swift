import Foundation
import XCTest
@testable import Mavio

#if DEBUG
final class DebugUserBootstrapTests: XCTestCase {
    func testUserUsesExactFallbackWhenEnvironmentIsMissing() {
        XCTAssertEqual(
            DebugUserBootstrap.user(environment: [:]),
            User(id: "mavio-debug-user")
        )
    }

    func testUserUsesFallbackWhenEnvironmentValueIsBlank() {
        XCTAssertEqual(
            DebugUserBootstrap.user(
                environment: [DebugUserBootstrap.environmentKey: " \n\t "]
            ),
            User(id: "mavio-debug-user")
        )
    }

    func testUserTrimsExplicitEnvironmentValue() {
        XCTAssertEqual(
            DebugUserBootstrap.user(
                environment: [DebugUserBootstrap.environmentKey: " explicit-user \n"]
            ),
            User(id: "explicit-user")
        )
    }

    func testInstallIfNeededPreservesExistingIdentityAndGeneration() async throws {
        let userCore = UserCore()
        await userCore.update(user: User(id: "real-user"))
        let identityBeforeValue = await userCore.currentIdentity()
        let identityBefore = try XCTUnwrap(identityBeforeValue)

        await DebugUserBootstrap.installIfNeeded(
            in: userCore,
            environment: [DebugUserBootstrap.environmentKey: "debug-other"]
        )

        let userAfter = await userCore.currentUser()
        let identityAfter = await userCore.currentIdentity()
        XCTAssertEqual(userAfter, User(id: "real-user"))
        XCTAssertEqual(identityAfter, identityBefore)
    }

    func testRepeatedInstallIsGenerationIdempotent() async throws {
        let userCore = UserCore()

        await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])
        let firstValue = await userCore.currentIdentity()
        let first = try XCTUnwrap(firstValue)

        await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])
        let second = await userCore.currentIdentity()

        XCTAssertEqual(second, first)
    }

    func testInstallIfNeededDoesNotCreateToken() async {
        let userCore = UserCore()

        await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])

        let token = await userCore.currentToken()
        XCTAssertNil(token)
    }

    @MainActor
    func testMainTabDebugStartupInstallsIdentityBeforeReloadAndSessionCreation() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisSessionStore(rootURL: root)
        let userCore = UserCore()
        let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
        var identityObservedByReload: UserSessionIdentity?

        await MainTabDebugStartup.run(userCore: userCore, environment: [:]) {
            identityObservedByReload = await userCore.currentIdentity()
            await coordinator.reload()
        }

        XCTAssertEqual(
            identityObservedByReload?.userID,
            DebugUserBootstrap.fallbackUserID
        )

        let sessionID = try await coordinator.createProvisionalSession(
            asset: PhotoLibraryVideo(
                id: "debug-bootstrap-photo",
                creationDate: Date(timeIntervalSince1970: 2_000),
                duration: 42
            ),
            thumbnailData: nil
        )
        await coordinator.waitForThumbnailPersistence(sessionID: sessionID)
        let session = try await store.load(
            id: sessionID,
            ownerUserID: DebugUserBootstrap.fallbackUserID
        )

        XCTAssertEqual(session.ownerUserID, DebugUserBootstrap.fallbackUserID)
    }
}
#endif
