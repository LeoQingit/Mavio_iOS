import Foundation
import MavioNetwork

public protocol NetworkEnvironmentProviding: Sendable {
    var environment: MavioNetwork.NetworkEnvironment { get }
}

public struct AppNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    public static let shared = AppNetworkEnvironmentProvider()

    public let environment: MavioNetwork.NetworkEnvironment

    public init() {
        self.environment = Self.makeEnvironment()
    }

    private static var baseURLString: String {
        isDebugBuild ? "https://testing.api.mavio.ai" : "https://api.mavio.ai"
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
