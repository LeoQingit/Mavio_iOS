import Foundation

#if DEBUG
enum DebugUserBootstrap {
    static func user(environment: [String: String] = ProcessInfo.processInfo.environment) -> User? {
        guard let value = environment["MAVIO_DEBUG_USER_ID"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return User(id: value)
    }
}
#endif
