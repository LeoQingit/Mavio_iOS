import Foundation
import MavioNetwork

public protocol NetworkEnvironmentProviding: Sendable {
    var environment: MavioNetwork.NetworkEnvironment { get }
}

public struct AppNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    public static let shared = AppNetworkEnvironmentProvider()

    public var environment: MavioNetwork.NetworkEnvironment {
        try! MavioNetwork.NetworkEnvironment(
            baseURL: URL(string: baseURLString)!,
            isDebug: isDebugBuild
        )
    }

    private var baseURLString: String {
        isDebugBuild ? "https://testing.api.mavio.ai" : "https://api.mavio.ai"
    }

    private var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
