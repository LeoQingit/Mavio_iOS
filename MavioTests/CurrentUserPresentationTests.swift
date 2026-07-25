import AVFoundation
import MavioNetwork
import XCTest
@testable import Mavio

final class CurrentUserPresentationTests: XCTestCase {
    func testPlaceholderUsesApprovedDisplayOnlyDefaults() {
        let presentation = CurrentUserPresentation.placeholder

        XCTAssertEqual(presentation.avatarAssetName, "avatar_default")
        XCTAssertNil(presentation.avatarInitial)
        XCTAssertEqual(presentation.username, "@Volosophy")
        XCTAssertEqual(ProfileView.Copy.betaMember, "Beta Member")
        XCTAssertEqual(presentation.inviteCode, "")
        XCTAssertNil(presentation.inviteCopyValue)
        XCTAssertEqual(presentation.creditBalance, 0)
        XCTAssertEqual(presentation.sessions, 0)
        XCTAssertEqual(presentation.clips, 0)
        XCTAssertEqual(presentation.reviewSavedSeconds, 0)
        XCTAssertEqual(presentation.reviewSavedText, "0h")
    }

    func testServerSnapshotReplacesAccountFieldsAndNormalizesUsername() {
        let alice = CurrentUserPresentation(snapshot: snapshot(username: "alice"))
        let alreadyPrefixed = CurrentUserPresentation(snapshot: snapshot(username: "@alice"))
        let repeatedPrefix = CurrentUserPresentation(snapshot: snapshot(username: "@@alice"))

        XCTAssertEqual(alice.username, "@alice")
        XCTAssertEqual(alreadyPrefixed.username, "@alice")
        XCTAssertEqual(repeatedPrefix.username, "@alice")
        XCTAssertEqual(alice.avatarInitial, "A")
        XCTAssertEqual(alreadyPrefixed.avatarInitial, "A")
        XCTAssertEqual(repeatedPrefix.avatarInitial, "A")
        XCTAssertEqual(alice.inviteCode, "REAL42")
        XCTAssertEqual(alice.inviteCopyValue, "REAL42")
        XCTAssertEqual(alice.creditBalance, 42)
    }

    func testServerSnapshotAlwaysUsesUsernameInitialRegardlessOfAvatarValue() {
        for avatar in [nil, "", "not a web URL", "https://example.com/avatar.png"] {
            let presentation = CurrentUserPresentation(
                snapshot: snapshot(username: "alice", avatar: avatar)
            )

            XCTAssertEqual(presentation.avatarInitial, "A")
            XCTAssertEqual(presentation.avatarAssetName, "avatar_default")
        }
    }

    func testProfileRendersLoadedAccountInitialWithHistoricalAvatarStyle() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Mavio/App/MainTabView.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertTrue(source.contains("if let initial = account.avatarInitial"))
        XCTAssertTrue(source.contains("red: 216 / 255"))
        XCTAssertTrue(source.contains("green: 255 / 255"))
        XCTAssertTrue(source.contains("blue: 61 / 255"))
        XCTAssertTrue(source.contains("MavioUI.Typography.inter(24, weight: .semibold)"))
    }

    func testBlankInviteRetainsPresentationButCannotCopy() {
        let presentation = CurrentUserPresentation(
            snapshot: snapshot(username: "alice", inviteCode: "")
        )

        XCTAssertEqual(presentation.inviteCode, "")
        XCTAssertNil(presentation.inviteCopyValue)
    }

    @MainActor
    func testInviteCopyWritesCodeAndShowsApprovedSuccess() {
        var writtenValues: [String] = []
        var successes: [String] = []

        let copied = ProfileInviteCopyAction.perform(
            inviteCode: "REAL42",
            write: { writtenValues.append($0) },
            presentSuccess: { successes.append($0) }
        )

        XCTAssertTrue(copied)
        XCTAssertEqual(writtenValues, ["REAL42"])
        XCTAssertEqual(successes, ["Copied successfully"])
    }

    @MainActor
    func testExternalLinkOnlyShowsApprovedWarningWhenOpeningFails() async {
        var warnings: [String] = []

        let opened = await ExternalLinkAction.perform(
            url: URL(string: "https://volosophy.ai/contact")!,
            open: { _ in true },
            presentWarning: { warnings.append($0) }
        )
        let failed = await ExternalLinkAction.perform(
            url: URL(string: "https://volosophy.ai/contact")!,
            open: { _ in false },
            presentWarning: { warnings.append($0) }
        )

        XCTAssertTrue(opened)
        XCTAssertFalse(failed)
        XCTAssertEqual(warnings, ["Unable to open link"])
    }

    func testHomeProfileAndCreditsUseOneBalanceProjection() {
        let presentation = CurrentUserPresentation(snapshot: snapshot(username: "alice"))

        XCTAssertEqual(presentation.balanceText, "42")
        XCTAssertEqual(presentation.creditBalance, 42)
    }

    func testLocalStatsRequireMatchingRealIdentityAndUseLoadedSessionData() {
        let sessions = [
            makeSession(owner: "user-a", duration: 3_600, reduction: 1, clips: 2),
            makeSession(owner: "user-a", duration: 1_800, reduction: 1, clips: 1),
            makeSession(owner: "other", duration: 9_000, reduction: 1, clips: 8)
        ]
        let snapshot = snapshot(username: "alice")

        let noIdentity = CurrentUserPresentation(snapshot: snapshot, sessions: sessions, identity: nil)
        let matching = CurrentUserPresentation(
            snapshot: snapshot,
            sessions: sessions,
            identity: UserSessionIdentity(userID: "user-a", generation: 7)
        )

        XCTAssertEqual(noIdentity.sessions, 0)
        XCTAssertEqual(noIdentity.clips, 0)
        XCTAssertEqual(noIdentity.reviewSavedText, "0h")
        XCTAssertEqual(matching.sessions, 2)
        XCTAssertEqual(matching.clips, 3)
        XCTAssertEqual(matching.reviewSavedSeconds, 5_400, accuracy: 0.001)
        XCTAssertEqual(matching.reviewSavedText, "1.5h")
    }

    func testReviewSavedHoursDropsDecimalOnlyForWholeHours() {
        XCTAssertEqual(CurrentUserPresentation.reviewSavedText(seconds: 3_600), "1h")
        XCTAssertEqual(CurrentUserPresentation.reviewSavedText(seconds: 5_400), "1.5h")
        XCTAssertEqual(CurrentUserPresentation.reviewSavedText(seconds: 0), "0h")
    }

    private func snapshot(
        username: String,
        avatar: String? = "https://example.com/avatar.png",
        inviteCode: String = "REAL42"
    ) -> CurrentUserSnapshot {
        CurrentUserSnapshot(UserView(
            id: "user-a",
            username: username,
            email: "alice@example.com",
            appleLinked: false,
            hasPassword: true,
            creditBalance: 42,
            inviteCode: inviteCode,
            createdAt: "2026-07-19T00:00:00Z",
            updatedAt: "2026-07-19T00:00:00Z",
            avatar: avatar
        ))
    }

    private func makeSession(
        owner: String,
        duration: TimeInterval,
        reduction: Double,
        clips clipCount: Int
    ) -> AnalysisSession {
        AnalysisSession(
            id: UUID(),
            ownerUserID: owner,
            title: "Session",
            createdAt: .distantPast,
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 0,
            sourceModificationDate: .distantPast,
            originalDuration: PersistedMediaTime(
                CMTime(seconds: duration, preferredTimescale: 600)
            ),
            analysisOptionsVersion: 1,
            state: .completed,
            phase: .finalizingResults,
            failureKind: nil,
            sourceAvailability: .localFile,
            sourceAssetIdentifier: nil,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: 0,
            detectedClipCount: 99,
            hits: [],
            clips: (0..<clipCount).map { index in
                AnalysisSessionClip(
                    id: UUID(),
                    displayOrder: index + 1,
                    sourceRange: PersistedMediaTimeRange(.zero),
                    memberHitIDs: [],
                    thumbnailFileName: "\(index).png",
                    cachedExportFileName: nil
                )
            },
            keepRanges: [],
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: reduction,
            errorMessage: nil,
            selectedClipID: nil,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: nil
        )
    }
}
