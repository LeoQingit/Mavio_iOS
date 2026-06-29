# iOS Upload Progress Terminal Cap Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prevent iOS upload progress from emitting terminal `1.0` before a successful response has completed.

**Architecture:** Keep the final-completion boundary in `URLSessionNetworkSession.collectedUpload`, where `reporter.finish()` already runs only after response collection and cancellation checks. Change `UploadProgressReporter` so regular byte/fraction reports are capped at `1.0.nextDown`, while `finish()` remains the only path that emits exact `1.0`.

**Tech Stack:** Swift Package Manager, XCTest, Foundation `URLSession`.

---

### Task 1: Cap Intermediate iOS Upload Progress

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
- Modify: `docs/superpowers/issues/2026-06-28-network-upload-progress-final-timing-parity.md`

- [ ] **Step 1: Write the failing reporter test**

Change `testUploadProgressReporterClampsAndCompletesOnce` so an over-complete byte report emits `1.0.nextDown`, then `finish()` emits exact `1.0`.

```swift
func testUploadProgressReporterClampsIntermediateCompletionBeforeFinish() {
    let recorder = ProgressRecorder()
    let reporter = UploadProgressReporter(
        expectedBytes: 100,
        progressHandler: { recorder.append($0) }
    )

    reporter.report(totalBytesSent: 150, totalBytesExpectedToSend: 100)
    reporter.finish()

    XCTAssertEqual(recorder.values, [Double(1.0).nextDown, 1.0])
}
```

- [ ] **Step 2: Add exact-byte reporter coverage**

Add a second reporter test proving an exact byte-complete report is also non-terminal until `finish()`.

```swift
func testUploadProgressReporterDoesNotEmitTerminalProgressForExactByteCompletion() {
    let recorder = ProgressRecorder()
    let reporter = UploadProgressReporter(
        expectedBytes: 100,
        progressHandler: { recorder.append($0) }
    )

    reporter.report(totalBytesSent: 100, totalBytesExpectedToSend: 100)

    XCTAssertEqual(recorder.values, [Double(1.0).nextDown])
    XCTAssertFalse(recorder.values.contains(1.0))
}
```

- [ ] **Step 3: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadProgressReporterClampsIntermediateCompletionBeforeFinish
```

Expected: FAIL because current reporter emits `[1.0]` before `finish()`.

- [ ] **Step 4: Implement the cap**

Route `report(totalBytesSent:totalBytesExpectedToSend:)` and `report(fractionCompleted:)` through an intermediate emitter that clamps values to `Double(1.0).nextDown`. Leave `finish()` calling the terminal emitter with exact `1.0`.

```swift
private static let maximumIntermediateValue = Double(1.0).nextDown

func report(totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
    let denominator = expectedBytes ?? totalBytesExpectedToSend
    guard denominator > 0 else {
        emitIntermediate(0)
        return
    }

    emitIntermediate(Double(totalBytesSent) / Double(denominator))
}

func report(fractionCompleted: Double) {
    emitIntermediate(fractionCompleted)
}

private func emitIntermediate(_ value: Double) {
    emit(min(value, Self.maximumIntermediateValue))
}
```

- [ ] **Step 5: Verify GREEN and regressions**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter UploadProgressReporter
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadWithProgress
swift test --package-path Packages/MavioNetwork --filter Upload
git diff --check
```

Expected: PASS.

- [ ] **Step 6: Handle review guardrail for non-finite progress**

Add a reporter test that `NaN`, `infinity`, and `-infinity` are ignored. Keep the finite-value guard before the intermediate cap so invalid floating-point input cannot be converted into `1.0.nextDown`.

```swift
func testUploadProgressReporterIgnoresNonFiniteIntermediateProgress() {
    let recorder = ProgressRecorder()
    let reporter = UploadProgressReporter(
        expectedBytes: 100,
        progressHandler: { recorder.append($0) }
    )

    reporter.report(fractionCompleted: .nan)
    reporter.report(fractionCompleted: .infinity)
    reporter.report(fractionCompleted: -.infinity)

    XCTAssertEqual(recorder.values, [])
}
```

- [ ] **Step 7: Update issue notes**

Update `docs/superpowers/issues/2026-06-28-network-upload-progress-final-timing-parity.md` to record that fourth-round follow-up aligned iOS intermediate progress with Android by reserving exact `1.0` for `finish()`.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/UploadProgressReporter.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: reserve terminal upload progress for success"
git add Packages/MavioNetwork docs/superpowers/plans/2026-06-29-ios-upload-progress-terminal-cap.md docs/superpowers/issues/2026-06-28-network-upload-progress-final-timing-parity.md
git commit -m "docs: record iOS upload progress parity follow-up"
```
