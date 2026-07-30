import Foundation
import MavioNetwork

protocol NetworkEnvironmentProviding: Sendable {
    var environment: MavioNetwork.NetworkEnvironment { get }
}

struct AppNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    static let shared = AppNetworkEnvironmentProvider()

    let environment: MavioNetwork.NetworkEnvironment

    init() {
        self.environment = Self.makeEnvironment()
    }

    private static var baseURLString: String {
        isDebugBuild ? "https://testing.api.volosophy.ai" : "https://api.volosophy.ai"
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    private static func makeEnvironment() -> MavioNetwork.NetworkEnvironment {
        guard let baseURL = URL(string: baseURLString) else {
            preconditionFailure("Invalid Mavio API base URL: \(baseURLString)")
        }

        do {
            return try MavioNetwork.NetworkEnvironment(
                baseURL: baseURL,
                isDebug: isDebugBuild
            )
        } catch {
            preconditionFailure("Invalid Mavio network environment for \(baseURL): \(error)")
        }
    }
}
