# Deleted Upload-File Progress Parity Plan

**Goal:** Make pre-transport missing upload files produce file-not-found with an
empty progress sequence on both iOS and Android.

**Architecture:** Preserve iOS's existing validation-before-reporter ordering.
Add the same existence preflight at Android's logical transport boundary before
`emitInitialIfUpload`, leaving OkHttp's full regular-file/size validation as the
transport defense. Required gates retain both platform behaviors.

**Tech Stack:** Kotlin/JVM, OkHttp, SwiftPM/XCTest, shell/Ruby gate validators.

## Constraints

- Cancellation checks remain before filesystem work and progress publication.
- Do not move all transport validation into the pipeline.
- Do not change normal upload progress, retry, or terminal `1.0` ownership.
- Use API 26-compatible `Paths.get`, not `Path.of`.

### Task 1: Android TDD

- [x] Add a RED pipeline test for a file deleted after endpoint construction.
- [x] Assert file-not-found path, empty progress, and zero transport calls.
- [x] Preflight file existence before logical initial progress.
- [x] Keep the direct OkHttp missing-file test as a transport-level control and
  assert it also emits no progress.

### Task 2: Required parity governance

- [x] Add the Android pipeline regression to `requiredNetworkTests` and its exact
  mirror/count.
- [x] Add the existing iOS missing-file/no-progress XCTest to the SwiftPM
  required filter list and Ruby mirror.
- [x] Verify missing-test and zero-test validator probes still fail closed.

### Task 3: Verify and close

- [x] Run Android focused pipeline/transport tests, required tests, unfiltered
  tests, coverage, and `check` serially.
- [x] Run the focused iOS XCTest, package required-test proof, and CI validator.
- [x] Run independent parity/test-quality review when subagent service is
  available; otherwise record the limitation for the final project audit.
- [x] Commit Android module, Android parent gitlink, iOS gate/docs changes, and
  record exact evidence.

The full CI validator reached only the explicitly excluded stale GitHub Android
pin check; its syntax checks and local exact required-test proof passed.

### Task 4: Final-audit iOS pipeline closure

- [ ] Add a RED `NetworkClient.send` regression with default `UploadOptions`.
- [ ] Assert file-not-found, empty progress, and zero session requests.
- [ ] Make file existence validation unconditional before logical `0.0` while
  preserving expected-size validation behavior.
- [ ] Add the endpoint-level regression to the SwiftPM required filter and Ruby
  exact mirror, then rerun focused, required, full, and TSan tests.
