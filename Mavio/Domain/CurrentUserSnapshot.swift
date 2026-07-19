import Foundation
import MavioNetwork

struct CurrentUserSnapshot: Equatable, Sendable {
    let id: String
    let username: String
    let email: String?
    let avatar: String?
    let appleLinked: Bool
    let hasPassword: Bool
    let creditBalance: Int64
    let inviteCode: String

    init(_ view: UserView) {
        id = view.id
        username = view.username
        email = view.email
        avatar = view.avatar
        appleLinked = view.appleLinked
        hasPassword = view.hasPassword
        creditBalance = view.creditBalance
        inviteCode = view.inviteCode
    }
}

struct CurrentUserPresentation: Equatable, Sendable {
    static let defaultAvatarAssetName = "avatar_default"
    static let placeholder = CurrentUserPresentation(
        avatarAssetName: defaultAvatarAssetName,
        avatarURL: nil,
        username: "@Volosophy",
        inviteCode: "",
        creditBalance: 0,
        sessions: 0,
        clips: 0,
        reviewSavedSeconds: 0
    )

    let avatarAssetName: String
    let avatarURL: URL?
    let username: String
    let inviteCode: String
    let creditBalance: Int64
    let sessions: Int
    let clips: Int
    let reviewSavedSeconds: TimeInterval

    var inviteCopyValue: String? { inviteCode.isEmpty ? nil : inviteCode }
    var balanceText: String { String(creditBalance) }
    var reviewSavedText: String { Self.reviewSavedText(seconds: reviewSavedSeconds) }

    init(
        snapshot: CurrentUserSnapshot,
        sessions: [AnalysisSession] = [],
        identity: UserSessionIdentity? = nil
    ) {
        let trimmedUsername = snapshot.username.drop(while: { $0 == "@" })
        let ownedSessions: [AnalysisSession]
        if let identity, identity.userID == snapshot.id {
            ownedSessions = sessions.filter { $0.ownerUserID == identity.userID }
        } else {
            ownedSessions = []
        }
        self.init(
            avatarAssetName: Self.defaultAvatarAssetName,
            avatarURL: Self.webAvatarURL(snapshot.avatar),
            username: "@\(trimmedUsername)",
            inviteCode: snapshot.inviteCode,
            creditBalance: snapshot.creditBalance,
            sessions: ownedSessions.count,
            clips: ownedSessions.reduce(0) { $0 + $1.clips.count },
            reviewSavedSeconds: ownedSessions.reduce(0) {
                $0 + $1.originalDuration.cmTime.seconds * $1.reviewReductionFraction
            }
        )
    }

    static func reviewSavedText(seconds: TimeInterval) -> String {
        let hours = max(seconds, 0) / 3_600
        let rounded = (hours * 10).rounded() / 10
        if rounded.rounded() == rounded {
            return "\(Int(rounded))h"
        }
        return String(format: "%.1fh", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }

    private static func webAvatarURL(_ value: String?) -> URL? {
        guard let value,
              let url = URL(string: value),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else {
            return nil
        }
        return url
    }

    private init(
        avatarAssetName: String,
        avatarURL: URL?,
        username: String,
        inviteCode: String,
        creditBalance: Int64,
        sessions: Int,
        clips: Int,
        reviewSavedSeconds: TimeInterval
    ) {
        self.avatarAssetName = avatarAssetName
        self.avatarURL = avatarURL
        self.username = username
        self.inviteCode = inviteCode
        self.creditBalance = creditBalance
        self.sessions = sessions
        self.clips = clips
        self.reviewSavedSeconds = reviewSavedSeconds
    }
}
