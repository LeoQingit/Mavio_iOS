import Foundation
import MavioNetwork
import Darwin

struct AppDeviceInfoProvider: MavioNetwork.DeviceInfoProviding {
    let appId: String
    let appVersion: String
    let osName: String
    let osVersion: String
    let deviceModel: String

    init() {
        self.init(bundle: .main)
    }

    init(bundle: Bundle) {
        self.init(
            appId: bundle.bundleIdentifier ?? "com.mavio.tennis",
            appVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
            osName: "iOS",
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            deviceModel: Self.machineIdentifier()
        )
    }

    init(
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
