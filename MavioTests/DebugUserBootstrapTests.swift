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
}
#endif
