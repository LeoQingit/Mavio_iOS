import Foundation

#if DEBUG
enum DebugUserBootstrap {
    static let environmentKey = "MAVIO_DEBUG_USER_ID"
    static let fallbackUserID = "mavio-debug-user"

    static func user(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> User {
        let explicitUserID = environment[environmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let explicitUserID, !explicitUserID.isEmpty {
            return User(id: explicitUserID)
        }
        return User(id: fallbackUserID)
    }

    static func installIfNeeded(
        in userCore: UserCore = .shared,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async {
        await userCore.installDebugUserIfMissing(user(environment: environment))
    }
}

private extension UserCore {
    func installDebugUserIfMissing(_ candidate: User) {
        guard currentIdentity() == nil else { return }
        update(user: candidate)
    }
}
#endif
