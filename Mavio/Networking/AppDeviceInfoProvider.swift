import Foundation
import MavioNetwork
import Darwin

struct AppDeviceInfoProvider: MavioNetwork.DeviceInfoProviding {
    let appCode: String
    let appVersion: String
    let appPlatform: String
    let appPlatformVersion: String

    init() {
        self.init(bundle: .main)
    }

    init(bundle: Bundle) {
        let machine = Self.machineIdentifier()
        let operatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion

        self.init(
            appCode: bundle.bundleIdentifier ?? "com.mavio.tennis",
            appVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
            appPlatform: Self.platform(from: machine),
            appPlatformVersion: [
                operatingSystemVersion.majorVersion,
                operatingSystemVersion.minorVersion,
                operatingSystemVersion.patchVersion
            ].map(String.init).joined(separator: ".")
        )
    }

    init(
        appCode: String,
        appVersion: String,
        appPlatform: String,
        appPlatformVersion: String
    ) {
        self.appCode = appCode
        self.appVersion = appVersion
        self.appPlatform = appPlatform
        self.appPlatformVersion = appPlatformVersion
    }

    private static func platform(from machine: String) -> String {
        if machine.hasPrefix("iPad") {
            return "iPad"
        }
        if machine.hasPrefix("iPhone") {
            return "iPhone"
        }
        if machine.hasPrefix("iPod") {
            return "iPod"
        }
        return "iOS"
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
