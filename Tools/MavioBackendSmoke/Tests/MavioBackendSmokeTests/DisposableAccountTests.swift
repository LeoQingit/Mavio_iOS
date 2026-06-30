import XCTest
@testable import MavioBackendSmoke

final class DisposableAccountTests: XCTestCase {
    func testDisposableAccountUsernamesUseFixedSafeShortValuesInsteadOfRandomUUIDFragments() {
        let account = DisposableAccount.make(
            now: Date(timeIntervalSince1970: 1_782_778_573),
            uuid: UUID(uuidString: "636ff1dc-0000-4000-8000-000000000000")!
        )

        XCTAssertEqual(account.email, "mavio-e2e-1782778573636ff1dc@example.com")
        XCTAssertEqual(account.username, "mav1782778573")
        XCTAssertEqual(account.updatedUsername, "mvu1782778573")
        XCTAssertFalse(account.username.contains("636ff1dc"))
        XCTAssertFalse(account.updatedUsername.contains("636ff1dc"))
        XCTAssertLessThanOrEqual(account.username.count, 16)
        XCTAssertLessThanOrEqual(account.updatedUsername.count, 16)
    }
}
