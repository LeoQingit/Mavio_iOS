import Foundation
import MavioNetwork

protocol NetworkEnvironmentProviding: Sendable {
    var environment: MavioNetwork.NetworkEnvironment { get }
}

struct AppNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    private struct ConfigurationError: Error, CustomStringConvertible {
        let description: String
    }

    static let shared = AppNetworkEnvironmentProvider()

    let environment: MavioNetwork.NetworkEnvironment

    init() {
        do {
            self.environment = try Self.makeEnvironment(
                baseURLString: Self.baseURLString,
                isDebug: Self.isDebugBuild
            )
        } catch {
            preconditionFailure(String(describing: error))
        }
    }

    private static var baseURLString: String {
        isDebugBuild ? "https://testing.api.mavio.ai:9000" : "https://api.mavio.ai"
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    static func makeEnvironment(
        baseURLString: String,
        isDebug: Bool
    ) throws -> MavioNetwork.NetworkEnvironment {
        guard let baseURL = URL(string: baseURLString) else {
            throw ConfigurationError(
                description: "Invalid Mavio API base URL: \(baseURLString)"
            )
        }

        do {
            return try MavioNetwork.NetworkEnvironment(
                baseURL: baseURL,
                isDebug: isDebug
            )
        } catch {
            throw ConfigurationError(
                description: "Invalid Mavio network environment for \(baseURL): \(error)"
            )
        }
    }
}
