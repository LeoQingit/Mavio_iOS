import Foundation
import MavioNetwork
import Darwin
import UIKit

public struct AppDeviceInfoProvider: MavioNetwork.DeviceInfoProviding {
    public let appId: String
    public let appVersion: String
    public let osName: String
    public let osVersion: String
    public let deviceModel: String

    public init() {
        self.init(
            appId: Bundle.main.bundleIdentifier ?? "com.mavio.tennis",
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
            osName: "iOS",
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            deviceModel: Self.machineIdentifier()
        )
    }

    public init(
        appId: String,
        appVersion: String,
        osName: String,
        osVersion: String,
        deviceModel: String
    ) {
        self.appId = appId
        self.appVersion = appVersion
        self.osName = osName
        self.osVersion = osVersion
        self.deviceModel = deviceModel
    }

    @MainActor
    public static func live(bundle: Bundle = .main) -> AppDeviceInfoProvider {
        let device = UIDevice.current

        return AppDeviceInfoProvider(
            appId: bundle.bundleIdentifier ?? "com.mavio.tennis",
            appVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
            osName: "iOS",
            osVersion: device.systemVersion,
            deviceModel: device.model
        )
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineByteCount = MemoryLayout.size(ofValue: systemInfo.machine)

        return withUnsafePointer(to: &systemInfo.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: machineByteCount) {
                String(cString: $0)
            }
        }
    }
}
