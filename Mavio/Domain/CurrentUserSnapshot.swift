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

    init(snapshot: CurrentUserSnapshot) {
        let trimmedUsername = snapshot.username.drop(while: { $0 == "@" })
        self.init(
            avatarAssetName: Self.defaultAvatarAssetName,
            avatarURL: snapshot.avatar.flatMap(URL.init(string:)),
            username: "@\(trimmedUsername)",
            inviteCode: snapshot.inviteCode,
            creditBalance: snapshot.creditBalance,
            sessions: 0,
            clips: 0,
            reviewSavedSeconds: 0
        )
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
