import Foundation
import XCTest
@testable import Mavio

final class RecordingEntryGateTests: XCTestCase {
    private let enoughCapacity = Int64(2 * 1_024 * 1_024 * 1_024)

    func testExactStorageBoundaryStopsBeforePermissions() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(Int64(512 * 1_024 * 1_024))
        )
        let gate = makeGate(probe: probe)

        let decision = await gate.begin()
        let calls = await probe.recordedCalls()

        XCTAssertEqual(decision, .notEnoughStorage)
        XCTAssertEqual(calls, ["storage"])
    }

    func testCapacityReadFailureContinuesInStrictOrder() async {
        let probe = RecordingEntryGateProbe(
            capacity: .failure,
            statuses: [.camera: .notDetermined, .microphone: .notDetermined],
            requestResults: [.camera: true, .microphone: true],
            capability: .supported,
            hasSeenGuide: false
        )
        let gate = makeGate(probe: probe)

        let decision = await gate.begin()
        let calls = await probe.recordedCalls()

        XCTAssertEqual(decision, .showGuide)
        XCTAssertEqual(
            calls,
            [
                "storage",
                "camera.status",
                "camera.request",
                "microphone.status",
                "microphone.request",
                "capability",
                "guide"
            ]
        )
    }

    func testCancellationDuringCapacityReadEndsAttemptBeforePermissions() async {
        let probe = RecordingEntryGateProbe(capacity: .cancellation)
        let gate = makeGate(probe: probe)

        let decision = await gate.begin()
        let calls = await probe.recordedCalls()

        XCTAssertNil(decision)
        XCTAssertEqual(calls, ["storage"])
    }

    func testMicrophoneIsRequestedAfterCameraDenialAndCombinedAlertCopyIsExact() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .notDetermined, .microphone: .notDetermined],
            requestResults: [.camera: false, .microphone: false]
        )
        let gate = makeGate(probe: probe)

        let decision = await gate.begin()
        let calls = await probe.recordedCalls()

        XCTAssertEqual(
            decision,
            .permissionAlert(
                RecordingPermissionAlert(
                    title: "Camera & Microphone Access Required",
                    message: "Allow camera and microphone access in Settings to record your session."
                )
            )
        )
        XCTAssertEqual(
            calls,
            [
                "storage",
                "camera.status",
                "camera.request",
                "microphone.status",
                "microphone.request"
            ]
        )
    }

    func testSinglePermissionAlertCopyIsExact() async {
        let cameraProbe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .denied, .microphone: .allowed]
        )
        let microphoneProbe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .denied]
        )

        let cameraDecision = await makeGate(probe: cameraProbe).begin()
        let microphoneDecision = await makeGate(probe: microphoneProbe).begin()

        XCTAssertEqual(
            cameraDecision,
            .permissionAlert(
                RecordingPermissionAlert(
                    title: "Camera Access Required",
                    message: "Allow camera access in Settings to record your session."
                )
            )
        )
        XCTAssertEqual(
            microphoneDecision,
            .permissionAlert(
                RecordingPermissionAlert(
                    title: "Microphone Access Required",
                    message: "Allow microphone access in Settings to record your session."
                )
            )
        )
    }

    func testCapabilityAndGuideRunOnlyAfterPermissionsResolve() async {
        let cameraUnavailable = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .allowed],
            capability: .cameraUnavailable
        )
        let microphoneUnavailable = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .allowed],
            capability: .microphoneUnavailable
        )
        let seenGuide = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .allowed],
            capability: .supported,
            hasSeenGuide: true
        )

        let cameraDecision = await makeGate(probe: cameraUnavailable).begin()
        let cameraCalls = await cameraUnavailable.recordedCalls()
        let microphoneDecision = await makeGate(probe: microphoneUnavailable).begin()
        let microphoneCalls = await microphoneUnavailable.recordedCalls()
        let seenGuideDecision = await makeGate(probe: seenGuide).begin()
        let seenGuideCalls = await seenGuide.recordedCalls()

        XCTAssertEqual(cameraDecision, .cameraUnavailable)
        XCTAssertEqual(cameraCalls, ["storage", "camera.status", "microphone.status", "capability"])
        XCTAssertEqual(microphoneDecision, .microphoneUnavailable)
        XCTAssertEqual(microphoneCalls, ["storage", "camera.status", "microphone.status", "capability"])
        XCTAssertEqual(seenGuideDecision, .enterCamera)
        XCTAssertEqual(seenGuideCalls, ["storage", "camera.status", "microphone.status", "capability", "guide"])
    }

    func testRepeatedTapDuringActiveAttemptStartsNoSecondWork() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .allowed],
            capability: .supported,
            hasSeenGuide: true,
            suspendCapacity: true
        )
        let gate = makeGate(probe: probe)
        let firstAttempt = Task { await gate.begin() }
        await probe.waitUntilCapacityReadStarts()

        let repeatedTap = await gate.begin()
        await probe.releaseCapacityRead()
        let firstDecision = await firstAttempt.value
        let calls = await probe.recordedCalls()

        XCTAssertNil(repeatedTap)
        XCTAssertEqual(firstDecision, .enterCamera)
        XCTAssertEqual(
            calls,
            ["storage", "camera.status", "microphone.status", "capability", "guide"]
        )
    }

    func testCancelEndsAttemptAndNextTapCanPresentPermissionAlertAgain() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .denied, .microphone: .allowed]
        )
        let gate = makeGate(probe: probe)
        let firstDecision = await gate.begin()
        XCTAssertNotNil(firstDecision)

        await gate.respondToPermissionAlert(.cancel)
        let nextDecision = await gate.begin()
        let storageCallCount = await probe.recordedCalls().filter { $0 == "storage" }.count

        XCTAssertNotNil(nextDecision)
        XCTAssertEqual(storageCallCount, 2)
    }

    func testSettingsReturnStillDeniedEndsAttemptWithoutRepeatingAlert() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .denied, .microphone: .allowed]
        )
        let gate = makeGate(probe: probe)
        let firstDecision = await gate.begin()
        XCTAssertNotNil(firstDecision)

        await gate.respondToPermissionAlert(.openSettings)
        let returnDecision = await gate.resumeAfterSettings()
        let calls = await probe.recordedCalls()

        XCTAssertNil(returnDecision)
        XCTAssertEqual(
            calls,
            [
                "storage",
                "camera.status",
                "microphone.status",
                "settings.open",
                "camera.status",
                "microphone.status"
            ]
        )
    }

    func testSettingsReturnAllowedRechecksCapabilityAndGuideWithoutStorageOrRequests() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .denied, .microphone: .allowed],
            capability: .supported,
            hasSeenGuide: false
        )
        let gate = makeGate(probe: probe)
        let firstDecision = await gate.begin()
        XCTAssertNotNil(firstDecision)
        await gate.respondToPermissionAlert(.openSettings)
        await probe.setStatuses([.camera: .allowed, .microphone: .allowed])
        let callCountBeforeReturn = await probe.recordedCalls().count

        let returnDecision = await gate.resumeAfterSettings()
        let returnCalls = Array(await probe.recordedCalls().dropFirst(callCountBeforeReturn))

        XCTAssertEqual(returnDecision, .showGuide)
        XCTAssertEqual(returnCalls, ["camera.status", "microphone.status", "capability", "guide"])
    }

    private func makeGate(probe: RecordingEntryGateProbe) -> RecordingEntryGate {
        RecordingEntryGate(
            userID: "user-a",
            capacityReader: probe,
            permissionAuthorizer: probe,
            capabilityChecker: probe,
            guideStateReader: probe,
            settingsOpener: probe
        )
    }
}

private actor RecordingEntryGateProbe: RecordingCapacityReading,
    RecordingPermissionAuthorizing,
    RecordingCapabilityChecking,
    RecordingGuideStateReading,
    RecordingSettingsOpening {
    enum Capacity {
        case value(Int64?)
        case failure
        case cancellation
    }

    private var capacity: Capacity
    private var statuses: [RecordingPermission: RecordingPermissionStatus]
    private var requestResults: [RecordingPermission: Bool]
    private var capability: RecordingCapabilityResult
    private var hasSeenGuideValue: Bool
    private var calls: [String] = []
    private var suspendCapacity: Bool
    private var capacityStarted = false
    private var capacityContinuation: CheckedContinuation<Void, Never>?

    init(
        capacity: Capacity,
        statuses: [RecordingPermission: RecordingPermissionStatus] = [:],
        requestResults: [RecordingPermission: Bool] = [:],
        capability: RecordingCapabilityResult = .supported,
        hasSeenGuide: Bool = false,
        suspendCapacity: Bool = false
    ) {
        self.capacity = capacity
        self.statuses = statuses
        self.requestResults = requestResults
        self.capability = capability
        hasSeenGuideValue = hasSeenGuide
        self.suspendCapacity = suspendCapacity
    }

    func availableCapacityForImportantUsage() async throws -> Int64? {
        calls.append("storage")
        capacityStarted = true
        if suspendCapacity {
            await withCheckedContinuation { capacityContinuation = $0 }
        }
        switch capacity {
        case let .value(value): return value
        case .failure: throw CapacityFailure.expected
        case .cancellation: throw CancellationError()
        }
    }

    func authorizationStatus(for permission: RecordingPermission) async -> RecordingPermissionStatus {
        calls.append("\(permission.callName).status")
        return statuses[permission] ?? .denied
    }

    func requestAccess(for permission: RecordingPermission) async -> Bool {
        calls.append("\(permission.callName).request")
        return requestResults[permission] ?? false
    }

    func checkCapability() async -> RecordingCapabilityResult {
        calls.append("capability")
        return capability
    }

    func hasSeenGuide(userID: String) async -> Bool {
        calls.append("guide")
        return hasSeenGuideValue
    }

    func openSettings() async {
        calls.append("settings.open")
    }

    func recordedCalls() -> [String] {
        calls
    }

    func setStatuses(_ statuses: [RecordingPermission: RecordingPermissionStatus]) {
        self.statuses = statuses
    }

    func waitUntilCapacityReadStarts() async {
        while !capacityStarted { await Task.yield() }
    }

    func releaseCapacityRead() {
        suspendCapacity = false
        capacityContinuation?.resume()
        capacityContinuation = nil
    }

    private enum CapacityFailure: Error {
        case expected
    }
}

private extension RecordingPermission {
    var callName: String {
        switch self {
        case .camera: "camera"
        case .microphone: "microphone"
        }
    }
}
