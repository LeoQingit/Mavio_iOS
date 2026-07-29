import Foundation
import XCTest
@testable import Mavio

final class RecordingGuideStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suiteName = "RecordingGuideStoreTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
    }

    func testSeenStatePersistsPerUserWithinOneInstallation() async {
        let store = RecordingGuideStore(defaults: defaults)

        await store.markSeen(userID: "user-a")

        let relaunchedStore = RecordingGuideStore(defaults: defaults)
        let userAHasSeen = await relaunchedStore.hasSeenGuide(userID: "user-a")
        let userBHasSeen = await relaunchedStore.hasSeenGuide(userID: "user-b")
        XCTAssertTrue(userAHasSeen)
        XCTAssertFalse(userBHasSeen)
    }

    func testLogoutDoesNotClearSeenState() async {
        let store = RecordingGuideStore(defaults: defaults)
        let userCore = UserCore()
        await userCore.update(user: User(id: "user-a"))
        await store.markSeen(userID: "user-a")

        await userCore.clearSession()

        let hasSeen = await store.hasSeenGuide(userID: "user-a")
        XCTAssertTrue(hasSeen)
    }

    func testExplicitAccountDeletionClearsOnlyThatUsersSeenState() async {
        let store = RecordingGuideStore(defaults: defaults)
        await store.markSeen(userID: "user-a")
        await store.markSeen(userID: "user-b")

        await store.clear(userID: "user-a")

        let userAHasSeen = await store.hasSeenGuide(userID: "user-a")
        let userBHasSeen = await store.hasSeenGuide(userID: "user-b")
        XCTAssertFalse(userAHasSeen)
        XCTAssertTrue(userBHasSeen)
    }

    func testNewUserRemainsUnseenUntilExplicitlyMarked() async {
        let store = RecordingGuideStore(defaults: defaults)

        let hasSeen = await store.hasSeenGuide(userID: "user-a")
        XCTAssertFalse(hasSeen)
    }

    func testMarkSeenIsIdempotent() async {
        let store = RecordingGuideStore(defaults: defaults)

        await store.markSeen(userID: "user-a")
        await store.markSeen(userID: "user-a")

        let hasSeen = await store.hasSeenGuide(userID: "user-a")
        XCTAssertTrue(hasSeen)
    }

    func testSetSeenPersistsExactBooleanValue() async {
        let store = RecordingGuideStore(defaults: defaults)

        await store.setSeen(true, userID: "user-a")
        let afterTrue = await store.hasSeenGuide(userID: "user-a")
        await store.setSeen(false, userID: "user-a")
        let afterFalse = await store.hasSeenGuide(userID: "user-a")

        XCTAssertTrue(afterTrue)
        XCTAssertFalse(afterFalse)
        XCTAssertNil(defaults.object(forKey: "recording.guide.seen.user-a"))
    }

    func testPersistenceContainsOnlySeenBooleansAndNoCurrentPage() async throws {
        let store = RecordingGuideStore(defaults: defaults)

        await store.markSeen(userID: "user-a")

        let persisted = try XCTUnwrap(defaults.persistentDomain(forName: suiteName))
        XCTAssertEqual(persisted.count, 1)
        XCTAssertEqual(persisted.values.compactMap { $0 as? Bool }, [true])
    }
}
