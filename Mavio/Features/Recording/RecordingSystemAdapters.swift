import AVFoundation
import Foundation
import UIKit

struct SystemRecordingCapacityReader: RecordingCapacityReading {
    private let volumeURL: URL

    init(volumeURL: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)) {
        self.volumeURL = volumeURL
    }

    func availableCapacityForImportantUsage() async throws -> Int64? {
        try volumeURL.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        ).volumeAvailableCapacityForImportantUsage
    }
}

struct SystemRecordingPermissionAuthorizer: RecordingPermissionAuthorizing {
    func authorizationStatus(
        for permission: RecordingPermission
    ) async -> RecordingPermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: mediaType(for: permission)) {
        case .authorized: .allowed
        case .notDetermined: .notDetermined
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    func requestAccess(for permission: RecordingPermission) async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: mediaType(for: permission)) {
                continuation.resume(returning: $0)
            }
        }
    }

    private func mediaType(for permission: RecordingPermission) -> AVMediaType {
        switch permission {
        case .camera: .video
        case .microphone: .audio
        }
    }
}

struct SystemRecordingSettingsOpener: RecordingSettingsOpening {
    func openSettings() async {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        await MainActor.run {
            UIApplication.shared.open(url)
        }
    }
}
