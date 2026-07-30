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

    func testTaskCancellationDuringCapacityReadEndsAttemptAndAllowsNextAttempt() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .allowed, .microphone: .allowed],
            hasSeenGuide: true,
            suspendCall: "storage"
        )
        let gate = makeGate(probe: probe)
        let attempt = Task { await gate.begin() }
        await probe.waitUntilCallStarts("storage")

        attempt.cancel()
        await probe.releaseCall("storage")
        let decision = await attempt.value
        let callsAfterCancellation = await probe.recordedCalls()
        let nextDecision = await gate.begin()

        XCTAssertNil(decision)
        XCTAssertEqual(callsAfterCancellation, ["storage"])
        XCTAssertEqual(nextDecision, .enterCamera)
    }

    func testTaskCancellationAtEachPermissionSuspensionEndsAttemptAndAllowsNextAttempt() async {
        let permissionCalls = [
            "camera.status",
            "camera.request",
            "microphone.status",
            "microphone.request"
        ]
        let fullCallOrder = [
            "storage",
            "camera.status",
            "camera.request",
            "microphone.status",
            "microphone.request",
            "capability",
            "guide"
        ]

        for suspendedCall in permissionCalls {
            let probe = RecordingEntryGateProbe(
                capacity: .value(enoughCapacity),
                statuses: [.camera: .notDetermined, .microphone: .notDetermined],
                requestResults: [.camera: true, .microphone: true],
                hasSeenGuide: true,
                suspendCall: suspendedCall
            )
            let gate = makeGate(probe: probe)
            let attempt = Task { await gate.begin() }
            await probe.waitUntilCallStarts(suspendedCall)

            attempt.cancel()
            await probe.releaseCall(suspendedCall)
            let decision = await attempt.value
            let callsAfterCancellation = await probe.recordedCalls()
            let nextDecision = await gate.begin()

            let suspendedIndex = fullCallOrder.firstIndex(of: suspendedCall)!
            XCTAssertNil(decision, suspendedCall)
            XCTAssertEqual(
                callsAfterCancellation,
                Array(fullCallOrder.prefix(through: suspendedIndex)),
                suspendedCall
            )
            XCTAssertEqual(nextDecision, .enterCamera, suspendedCall)
        }
    }

    func testTaskCancellationAtCapabilityAndGuideSuspensionsEndsAttemptAndAllowsNextAttempt() async {
        let fullCallOrder = [
            "storage",
            "camera.status",
            "microphone.status",
            "capability",
            "guide"
        ]

        for suspendedCall in ["capability", "guide"] {
            let probe = RecordingEntryGateProbe(
                capacity: .value(enoughCapacity),
                statuses: [.camera: .allowed, .microphone: .allowed],
                hasSeenGuide: true,
                suspendCall: suspendedCall
            )
            let gate = makeGate(probe: probe)
            let attempt = Task { await gate.begin() }
            await probe.waitUntilCallStarts(suspendedCall)

            attempt.cancel()
            await probe.releaseCall(suspendedCall)
            let decision = await attempt.value
            let callsAfterCancellation = await probe.recordedCalls()
            let nextDecision = await gate.begin()

            let suspendedIndex = fullCallOrder.firstIndex(of: suspendedCall)!
            XCTAssertNil(decision, suspendedCall)
            XCTAssertEqual(
                callsAfterCancellation,
                Array(fullCallOrder.prefix(through: suspendedIndex)),
                suspendedCall
            )
            XCTAssertEqual(nextDecision, .enterCamera, suspendedCall)
        }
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
            suspendCall: "storage"
        )
        let gate = makeGate(probe: probe)
        let firstAttempt = Task { await gate.begin() }
        await probe.waitUntilCallStarts("storage")

        let repeatedTap = await gate.begin()
        await probe.releaseCall("storage")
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

    func testCancelledSettingsOpenerDoesNotEndNewAttempt() async {
        let probe = RecordingEntryGateProbe(
            capacity: .value(enoughCapacity),
            statuses: [.camera: .denied, .microphone: .allowed],
            capability: .supported,
            hasSeenGuide: true
        )
        let gate = makeGate(probe: probe)
        let permissionDecision = await gate.begin()
        XCTAssertNotNil(permissionDecision)

        await probe.suspendNextCall("settings.open")
        let oldSettingsTask = Task { await gate.respondToPermissionAlert(.openSettings) }
        await probe.waitUntilCallStarts("settings.open")

        oldSettingsTask.cancel()
        await probe.setStatuses([.camera: .allowed, .microphone: .allowed])
        let resumedDecision = await gate.resumeAfterSettings()
        XCTAssertEqual(resumedDecision, .enterCamera)

        await probe.suspendNextCall("storage")
        let newAttempt = Task { await gate.begin() }
        await probe.waitUntilCallStarts("storage")

        await probe.releaseCall("settings.open")
        await oldSettingsTask.value
        let callsAfterOldTaskReturns = await probe.recordedCalls()

        await probe.releaseCall("storage")
        let newDecision = await newAttempt.value
        let calls = await probe.recordedCalls()

        XCTAssertEqual(
            callsAfterOldTaskReturns,
            [
                "storage",
                "camera.status",
                "microphone.status",
                "settings.open",
                "camera.status",
                "microphone.status",
                "capability",
                "guide",
                "storage"
            ]
        )
        XCTAssertEqual(newDecision, .enterCamera)
        XCTAssertEqual(
            calls,
            [
                "storage",
                "camera.status",
                "microphone.status",
                "settings.open",
                "camera.status",
                "microphone.status",
                "capability",
                "guide",
                "storage",
                "camera.status",
                "microphone.status",
                "capability",
                "guide"
            ]
        )
    }

    func testTaskCancellationAtEachSettingsReturnStatusEndsAttemptAndAllowsNextAttempt() async {
        for suspendedCall in ["camera.status", "microphone.status"] {
            let probe = RecordingEntryGateProbe(
                capacity: .value(enoughCapacity),
                statuses: [.camera: .denied, .microphone: .allowed],
                capability: .supported,
                hasSeenGuide: true
            )
            let gate = makeGate(probe: probe)
            let firstDecision = await gate.begin()
            XCTAssertNotNil(firstDecision, suspendedCall)
            await gate.respondToPermissionAlert(.openSettings)
            await probe.setStatuses([.camera: .allowed, .microphone: .allowed])
            await probe.suspendNextCall(suspendedCall)
            let callCountBeforeReturn = await probe.recordedCalls().count
            let attempt = Task { await gate.resumeAfterSettings() }
            await probe.waitUntilCallStarts(suspendedCall)

            attempt.cancel()
            await probe.releaseCall(suspendedCall)
            let decision = await attempt.value
            let callsAfterCancellation = Array(
                await probe.recordedCalls().dropFirst(callCountBeforeReturn)
            )
            let nextDecision = await gate.begin()

            let expectedCalls = suspendedCall == "camera.status"
                ? ["camera.status"]
                : ["camera.status", "microphone.status"]
            XCTAssertNil(decision, suspendedCall)
            XCTAssertEqual(callsAfterCancellation, expectedCalls, suspendedCall)
            XCTAssertEqual(nextDecision, .enterCamera, suspendedCall)
        }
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
    }

    private var capacity: Capacity
    private var statuses: [RecordingPermission: RecordingPermissionStatus]
    private var requestResults: [RecordingPermission: Bool]
    private var capability: RecordingCapabilityResult
    private var hasSeenGuideValue: Bool
    private var calls: [String] = []
    private var suspendedCalls: Set<String> = []
    private var startedSuspendedCalls: Set<String> = []
    private var suspendedCallContinuations: [String: CheckedContinuation<Void, Never>] = [:]

    init(
        capacity: Capacity,
        statuses: [RecordingPermission: RecordingPermissionStatus] = [:],
        requestResults: [RecordingPermission: Bool] = [:],
        capability: RecordingCapabilityResult = .supported,
        hasSeenGuide: Bool = false,
        suspendCall: String? = nil
    ) {
        self.capacity = capacity
        self.statuses = statuses
        self.requestResults = requestResults
        self.capability = capability
        hasSeenGuideValue = hasSeenGuide
        if let suspendCall {
            suspendedCalls.insert(suspendCall)
        }
    }

    func availableCapacityForImportantUsage() async throws -> Int64? {
        calls.append("storage")
        await suspendIfNeeded("storage")
        switch capacity {
        case let .value(value): return value
        case .failure: throw CapacityFailure.expected
        }
    }

    func authorizationStatus(for permission: RecordingPermission) async -> RecordingPermissionStatus {
        let call = "\(permission.callName).status"
        calls.append(call)
        await suspendIfNeeded(call)
        return statuses[permission] ?? .denied
    }

    func requestAccess(for permission: RecordingPermission) async -> Bool {
        let call = "\(permission.callName).request"
        calls.append(call)
        await suspendIfNeeded(call)
        return requestResults[permission] ?? false
    }

    func checkCapability() async -> RecordingCapabilityResult {
        calls.append("capability")
        await suspendIfNeeded("capability")
        return capability
    }

    func hasSeenGuide(userID: String) async -> Bool {
        calls.append("guide")
        await suspendIfNeeded("guide")
        return hasSeenGuideValue
    }

    func openSettings() async {
        calls.append("settings.open")
        await suspendIfNeeded("settings.open")
    }

    func recordedCalls() -> [String] {
        calls
    }

    func setStatuses(_ statuses: [RecordingPermission: RecordingPermissionStatus]) {
        self.statuses = statuses
    }

    func suspendNextCall(_ call: String) {
        suspendedCalls.insert(call)
    }

    func waitUntilCallStarts(_ call: String) async {
        while !startedSuspendedCalls.contains(call) { await Task.yield() }
    }

    func releaseCall(_ call: String) {
        guard startedSuspendedCalls.remove(call) != nil else { return }
        suspendedCalls.remove(call)
        suspendedCallContinuations.removeValue(forKey: call)?.resume()
    }

    private func suspendIfNeeded(_ call: String) async {
        guard suspendedCalls.contains(call) else { return }
        startedSuspendedCalls.insert(call)
        await withCheckedContinuation { suspendedCallContinuations[call] = $0 }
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
