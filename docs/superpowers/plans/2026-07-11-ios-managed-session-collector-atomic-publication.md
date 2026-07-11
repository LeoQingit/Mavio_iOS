# iOS Managed Session Collector Atomic Publication Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prevent delegate-backed iOS data and upload requests from losing their only terminal callback when managed-session invalidation races task setup.

**Architecture:** Turn `ResponseBodyLimitCollector` terminal delivery into a first-result-wins state machine that can retain an early result until continuation publication. Add internal `ManagedURLSession` task-admission overloads that create the suspended task and register its collector while holding the existing invalidation lock, then route both data and upload collection through those overloads.

**Tech Stack:** Swift 6, Foundation `URLSession`, XCTest, Swift Package Manager, Thread Sanitizer

---

## File Map

- Create `Packages/MavioNetwork/Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift`: deterministic collector publication and managed-session invalidation race tests.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`: first-terminal-result arbitration and early-result delivery.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: atomic managed task admission and data/upload registration call sites.
- Modify `docs/superpowers/issues/2026-07-11-ios-managed-session-collector-atomic-publication.md`: mark acceptance criteria complete after verification.

### Task 1: Retain An Early Collector Terminal Result

**Files:**
- Create: `Packages/MavioNetwork/Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift:45-120`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift:351-384`

- [ ] **Step 1: Write the failing early-completion test**

Create a focused XCTest case. The registration closure must deliver two different failures before returning its suspended task; the test asserts that the first failure is returned promptly, the duplicate is ignored, and unregister runs once.

```swift
import Foundation
import XCTest
@testable import MavioNetwork

final class ManagedSessionCollectorPublicationTests: XCTestCase {
    private enum ProbeError: Error, Equatable {
        case first
        case duplicate
    }

    func testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication() async {
        let finished = expectation(description: "collector finished")
        let unregisterCount = LockedCounter()
        let collector = ResponseBodyLimitCollector(responseBodyLimit: .bytes(16))

        let operation = Task { () -> Error? in
            do {
                _ = try await collector.collect(register: { collector in
                    let task = URLSessionDataTask()
                    collector.complete(.failure(ProbeError.first))
                    collector.complete(.failure(ProbeError.duplicate))
                    return task
                }, unregister: { _ in
                    unregisterCount.increment()
                })
                finished.fulfill()
                return nil
            } catch {
                finished.fulfill()
                return error
            }
        }

        await fulfillment(of: [finished], timeout: 0.25)
        operation.cancel()
        let error = await operation.value

        XCTAssertEqual(error as? ProbeError, .first)
        XCTAssertEqual(unregisterCount.value, 1)
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }

    func increment() {
        lock.withLock { count += 1 }
    }
}
```

- [ ] **Step 2: Run the focused test and prove RED**

Run:

```bash
cd Packages/MavioNetwork
swift test --filter ManagedSessionCollectorPublicationTests.testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication
```

Expected: FAIL because the early `.first` result is discarded; the expectation times out and cancellation becomes the observed terminal result.

- [ ] **Step 3: Implement first-terminal-result arbitration**

Keep `completed` as the exactly-once gate, add a stored early result, and centralize capture/delivery. The concrete implementation must preserve this shape and must never invoke external code while holding `lock`:

```swift
private typealias Output = (CollectedHTTPBody, HTTPURLResponse)
private typealias Unregister = @Sendable (URLSessionTask) -> Void

private struct TerminalDelivery {
    let continuation: CheckedContinuation<Output, Error>
    let result: Result<Output, Error>
    let task: URLSessionTask?
    let unregister: Unregister?
}

private var pendingTerminalResult: Result<Output, Error>?

private func takeDeliveryLocked(
    result: Result<Output, Error>
) -> TerminalDelivery? {
    guard let continuation else { return nil }
    let delivery = TerminalDelivery(
        continuation: continuation,
        result: result,
        task: task,
        unregister: unregister
    )
    self.continuation = nil
    task = nil
    unregister = nil
    pendingTerminalResult = nil
    return delivery
}

private func deliver(_ delivery: TerminalDelivery, cancelTask: Bool) {
    if let task = delivery.task {
        delivery.unregister?(task)
        if cancelTask { task.cancel() }
    }
    delivery.continuation.resume(with: delivery.result)
}
```

Change `complete` so the first caller sets `completed = true`; if no continuation exists, store `pendingTerminalResult`, otherwise capture and deliver outside the lock. Change collector setup so it publishes continuation/task/unregister under the lock and consumes a pending result before deciding whether to resume the task. A pending result must unregister and cancel the newly returned suspended task before resuming the continuation.

Registration failure must also pass through this arbitration: publish the continuation without a task, deliver an already pending cancellation if present, otherwise call `complete(.failure(error))`. Remove the direct continuation-resume branches that bypass the gate.

- [ ] **Step 4: Run the focused test and prove GREEN**

Run the command from Step 2.

Expected: PASS promptly; `.first` wins and unregister count is `1`.

- [ ] **Step 5: Run collector-adjacent regressions**

Run:

```bash
swift test --filter NetworkErrorBackendTests
swift test --filter NetworkPipelineTests.testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress
```

Expected: PASS.

- [ ] **Step 6: Commit Task 1 in the package repository**

```bash
cd Packages/MavioNetwork
git add Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift
git commit -m "fix: retain early collector completion"
```

### Task 2: Linearize Data-Task Registration With Invalidation

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:41-69`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:397-416`

- [ ] **Step 1: Write the failing atomic data-admission test**

Add a `BlockingInvalidationProbeURLSession` test double whose `invalidateAndCancel` signals a semaphore. Start `makeDataTask(with:register:)` on one queue and block inside its registration closure; start invalidation on another queue. Assert that the underlying invalidation cannot enter before registration is released, then assert both operations finish.

```swift
func testManagedDataTaskRegistrationCompletesBeforeInvalidationCanEnterURLSession() {
    let rawSession = BlockingInvalidationProbeURLSession()
    let owner = ManagedURLSession(urlSession: rawSession)
    let registrationEntered = DispatchSemaphore(value: 0)
    let releaseRegistration = DispatchSemaphore(value: 0)
    let invalidationAttempted = DispatchSemaphore(value: 0)
    let group = DispatchGroup()
    let request = URLRequest(url: URL(string: "https://atomic-registration.example.test/data")!)

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        defer { group.leave() }
        _ = try? owner.makeDataTask(with: request, register: { _ in
            registrationEntered.signal()
            releaseRegistration.wait()
        })
    }
    XCTAssertEqual(registrationEntered.wait(timeout: .now() + 2), .success)

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        defer { group.leave() }
        invalidationAttempted.signal()
        owner.invalidateAndCancel()
    }
    XCTAssertEqual(invalidationAttempted.wait(timeout: .now() + 2), .success)
    XCTAssertFalse(rawSession.waitUntilInvalidationEntered(timeout: 0.1))

    releaseRegistration.signal()
    XCTAssertEqual(group.wait(timeout: .now() + 2), .success)
    XCTAssertTrue(rawSession.waitUntilInvalidationEntered(timeout: 0))
}
```

Add this file-private test double below the test case:

```swift
@available(macOS, deprecated: 10.15)
private final class BlockingInvalidationProbeURLSession: URLSession, @unchecked Sendable {
    private let invalidationEntered = DispatchSemaphore(value: 0)

    override func dataTask(with request: URLRequest) -> URLSessionDataTask {
        URLSessionDataTask()
    }

    override func uploadTask(
        with request: URLRequest,
        from bodyData: Data?
    ) -> URLSessionUploadTask {
        URLSessionUploadTask()
    }

    override func invalidateAndCancel() {
        invalidationEntered.signal()
    }

    func waitUntilInvalidationEntered(timeout: TimeInterval) -> Bool {
        invalidationEntered.wait(timeout: .now() + timeout) == .success
    }
}
```

- [ ] **Step 2: Run the focused test and prove RED**

Run:

```bash
swift test --filter ManagedSessionCollectorPublicationTests.testManagedDataTaskRegistrationCompletesBeforeInvalidationCanEnterURLSession
```

Expected: compile failure because the atomic `register` overload does not exist.

- [ ] **Step 3: Add the atomic data-task admission overload**

Add an internal synchronous registration closure that runs inside `invalidationLock`:

```swift
func makeDataTask(
    with request: URLRequest,
    register: (URLSessionDataTask) -> Void
) throws -> URLSessionDataTask {
    try invalidationLock.withLock {
        guard invalidationState == .active else {
            throw NetworkError.invalidRequest(reason: "URL session is invalidated.")
        }
        let task = urlSession.dataTask(with: request)
        register(task)
        return task
    }
}

func makeDataTask(with request: URLRequest) throws -> URLSessionDataTask {
    try makeDataTask(with: request, register: { _ in })
}
```

Update `collectDataResponse` to perform router publication through the overload:

```swift
let task = try requireManagedSessionOwner().makeDataTask(
    with: request,
    register: { task in delegateRouter.register(collector, for: task) }
)
return task
```

- [ ] **Step 4: Run the focused test and prove GREEN**

Run the command from Step 2.

Expected: PASS; invalidation enters only after registration is released.

- [ ] **Step 5: Run data-path regressions**

Run:

```bash
swift test --filter NetworkPipelineTests.testManagedURLSessionTaskCreationAfterInvalidateFailsWithoutTouchingURLSession
swift test --filter NetworkPipelineTests.testManagedURLSessionSerializesUnderlyingFinishBeforeCancel
swift test --filter NetworkPipelineTests.testManagedSessionUploadDataBodyReachesURLSessionBackedProtocol
```

Expected: PASS.

- [ ] **Step 6: Commit Task 2 in the package repository**

```bash
git add Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift
git commit -m "fix: atomically register managed data tasks"
```

### Task 3: Apply The Same Admission Boundary To Uploads And Verify Cleanup

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:71-89`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:419-448`

- [ ] **Step 1: Write the failing upload-admission test**

Add the upload form of the synchronization test:

```swift
func testManagedUploadTaskRegistrationCompletesBeforeInvalidationCanEnterURLSession() {
    let rawSession = BlockingInvalidationProbeURLSession()
    let owner = ManagedURLSession(urlSession: rawSession)
    let registrationEntered = DispatchSemaphore(value: 0)
    let releaseRegistration = DispatchSemaphore(value: 0)
    let invalidationAttempted = DispatchSemaphore(value: 0)
    let group = DispatchGroup()
    let request = URLRequest(url: URL(string: "https://atomic-registration.example.test/upload")!)

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        defer { group.leave() }
        _ = try? owner.makeUploadTask(
            with: request,
            body: .data(Data("payload".utf8)),
            register: { _ in
                registrationEntered.signal()
                releaseRegistration.wait()
            }
        )
    }
    XCTAssertEqual(registrationEntered.wait(timeout: .now() + 2), .success)

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
        defer { group.leave() }
        invalidationAttempted.signal()
        owner.invalidateAndCancel()
    }
    XCTAssertEqual(invalidationAttempted.wait(timeout: .now() + 2), .success)
    XCTAssertFalse(rawSession.waitUntilInvalidationEntered(timeout: 0.1))

    releaseRegistration.signal()
    XCTAssertEqual(group.wait(timeout: .now() + 2), .success)
    XCTAssertTrue(rawSession.waitUntilInvalidationEntered(timeout: 0))
}
```

Assert the same ordering: registration enters, invalidation is attempted, underlying invalidation remains blocked, registration is released, then invalidation enters and both operations finish.

- [ ] **Step 2: Run the focused test and prove RED**

Run:

```bash
swift test --filter ManagedSessionCollectorPublicationTests.testManagedUploadTaskRegistrationCompletesBeforeInvalidationCanEnterURLSession
```

Expected: compile failure because the upload `register` overload does not exist.

- [ ] **Step 3: Add the upload overload and route production upload collection through it**

Preserve the existing file-existence check before task admission. Inside `invalidationLock`, validate active state, create the correct file- or data-backed upload task, invoke `register(task)`, and return it. Keep the existing two-argument overload as a wrapper with a no-op registration closure.

Update `collectUploadResponse` so `delegateRouter.register(collector, for: task)` runs through this overload under `invalidationLock`, matching the data path.

- [ ] **Step 4: Run the focused upload test and prove GREEN**

Run the command from Step 2.

Expected: PASS.

- [ ] **Step 5: Add terminal cleanup assertions**

Add a router-backed release test. Keep the router alive after the operation finishes; a stale mapping will then keep the collector alive and fail the weak assertion. Do not expose a production-only `collectorCountForTesting` property.

```swift
func testEarlyTerminalDeliveryUnregistersAndReleasesCollector() async {
    let (weakCollector, router) = await completeEarlyCollectorThroughRouter()

    await Task.yield()
    withExtendedLifetime(router) {
        XCTAssertNil(weakCollector.value)
    }
}

private func completeEarlyCollectorThroughRouter() async
    -> (WeakCollectorBox, URLSessionDelegateRouter) {
    let router = URLSessionDelegateRouter(baseDelegate: NoopSessionDelegate())
    var collector: ResponseBodyLimitCollector? = ResponseBodyLimitCollector(
        responseBodyLimit: .bytes(16)
    )
    let weakCollector = WeakCollectorBox(collector)
    let operation = Task { [collector] in
        guard let collector else { return }
        do {
            _ = try await collector.collect(register: { collector in
                let task = URLSessionDataTask()
                router.register(collector, for: task)
                collector.complete(.failure(ProbeError.first))
                return task
            }, unregister: { task in
                router.unregisterCollector(for: task)
            })
        } catch ProbeError.first {
        } catch {
            XCTFail("Expected first probe error, got \(error)")
        }
    }
    collector = nil
    await operation.value
    return (weakCollector, router)
}

private final class WeakCollectorBox: @unchecked Sendable {
    weak var value: ResponseBodyLimitCollector?
    init(_ value: ResponseBodyLimitCollector?) { self.value = value }
}

private final class NoopSessionDelegate: NSObject, URLSessionDelegate {}
```

- [ ] **Step 6: Run focused and upload regressions**

Run:

```bash
swift test --filter ManagedSessionCollectorPublicationTests
swift test --filter NetworkPipelineTests.testManagedURLSessionUploadTaskCreationAfterInvalidateFailsWithoutTouchingURLSession
swift test --filter NetworkPipelineTests.testManagedSessionUploadDataBodyReachesURLSessionBackedProtocol
swift test --filter NetworkPipelineTests.testManagedSessionUploadFileBodyReachesURLSessionBackedProtocol
swift test --filter NetworkPipelineTests.testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress
```

Expected: PASS.

- [ ] **Step 7: Commit Task 3 in the package repository**

```bash
git add Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift
git commit -m "fix: atomically register managed upload tasks"
```

### Task 4: Full Verification And Issue Closure

**Files:**
- Modify: `docs/superpowers/issues/2026-07-11-ios-managed-session-collector-atomic-publication.md`

- [ ] **Step 1: Run the complete package suite**

```bash
cd Packages/MavioNetwork
swift test
```

Expected: all tests PASS with zero failures.

- [ ] **Step 2: Run Thread Sanitizer verification**

```bash
swift test --sanitize=thread --filter ManagedSessionCollectorPublicationTests
```

Expected: PASS with no race report. If the installed Foundation/Swift toolchain aborts after all assertions pass, record the exact toolchain failure separately; do not reinterpret a sanitizer abort as a green test.

- [ ] **Step 3: Run package diff and API checks**

```bash
git diff --check HEAD~3..HEAD
git status --short
```

Expected: no whitespace errors and a clean package worktree. Confirm no public declaration was added and no Android, URL/host/path/baseURL, TLS, timeout-policy, or retained-error-body file changed.

- [ ] **Step 4: Run Subagent-Driven reviews**

Dispatch a fresh specification reviewer against the approved design and issue. After spec compliance passes, dispatch a separate code-quality reviewer focused on lock order, exactly-once continuation delivery, cancellation ordering, stale router mappings, and retain cycles. Resolve findings and rerun focused tests after each fix.

- [ ] **Step 5: Close the local issue**

Change `Status: ready-for-agent` to `Status: complete` and mark every acceptance criterion checked only after Steps 1-4 pass.

- [ ] **Step 6: Commit issue closure in the root repository**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add docs/superpowers/issues/2026-07-11-ios-managed-session-collector-atomic-publication.md
git commit -m "docs: close collector publication race"
```
