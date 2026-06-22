> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# Network Architecture Redesign Phase Issues

Source spec: `docs/superpowers/specs/2026-06-17-network-architecture-redesign.md`

## Phase 1: Endpoint Model And Safe Mavio Paths

**Type:** AFK

**Blocked by:** None

**What to build:** Introduce the green request descriptor model and path safety surface so callers can express Mavio and external destinations without raw scattered path strings or illegal destination/auth combinations.

**Acceptance criteria:**
- [ ] `Endpoint<Response>` is the public request descriptor.
- [ ] `NetworkDestination` combines `.mavio(path:auth:)` and `.external(URL)`.
- [ ] `MavioPath.dynamic` normalizes path-only values and rejects full URLs, schemes, hosts, and empty paths.
- [ ] fixed path enums can conform to `MavioPathConvertible`.
- [ ] `NetworkTask`, upload options, and `ResponseDecoder` compile as Sendable-friendly value types.

## Phase 2: Unified Session And Request Preparation

**Type:** AFK

**Blocked by:** Phase 1

**What to build:** Replace ad hoc URLSession use with one `NetworkSession` adapter and a request preparation path that can build URLRequest values from `Endpoint`.

**Acceptance criteria:**
- [ ] `NetworkSession` supports data and upload execution.
- [ ] `URLSessionNetworkSession` adapts URLSession and preserves progress callback support for uploads.
- [ ] request preparation builds Mavio and external URLs correctly.
- [ ] external requests receive only endpoint headers.
- [ ] Mavio requests receive Mavio client headers according to auth policy.

## Phase 3: Unified Pipeline For Data, Upload, Decode, And Destination-Aware Errors

**Type:** AFK

**Blocked by:** Phase 2

**What to build:** Route both ordinary requests and uploads through the same pipeline, including upload response policy, response decoding, and destination-aware failure mapping.

**Acceptance criteria:**
- [ ] `NetworkClient.send(_:progress:)` is the only package execution entry.
- [ ] `NetworkTask.plain/body/uploadFile/uploadData` all execute through the same pipeline.
- [ ] `.gcsResumableChunk` treats empty `308` as success only for upload tasks using that option.
- [ ] `.custom` decoders return or throw; no nil fallback exists.
- [ ] `.external` failures map to `.httpStatus` even when the body is backend-shaped.
- [ ] `.mavio` non-401 backend envelopes map to `.backend`.

## Phase 4: Mavio Auth Refresh Semantics

**Type:** AFK

**Blocked by:** Phase 3

**What to build:** Move all Mavio 401 and refresh side-effect policy into the pipeline while keeping `TokenRefreshCoordinator` as a single-flight attempt coordinator.

**Acceptance criteria:**
- [ ] `.mavio(auth: .refreshable)` does best-effort proactive refresh.
- [ ] proactive refresh failure is swallowed and does not notify logout.
- [ ] terminal 401 after refresh exhaustion maps to `.unauthorized`.
- [ ] `onRefreshFailed()` is reported once per failed refresh flight.
- [ ] `.mavio(auth: .noRefresh)` includes token but does not refresh or notify.
- [ ] `.mavio(auth: .none)` omits token and does not refresh or notify.
- [ ] `.external` 401 never maps to `.unauthorized`.

## Phase 5: Green Host Wiring

**Type:** AFK

**Blocked by:** Phase 4

**What to build:** Rewire the green Mavio host app to the new package API and remove old public aliases/facades from host code.

**Acceptance criteria:**
- [ ] host re-exports the new endpoint/destination/task/decoder/session types.
- [ ] host `NetworkClient` facade exposes `send(_ endpoint:progress:)`.
- [ ] token refresh endpoint uses `Endpoint<Token>` and `MavioCorePath.refreshToken`.
- [ ] GCS/Gemini requests are expressed with `.external` and typed `ResponseDecoder`.
- [ ] old `NetworkRequest`, `UploadRequest`, `UploadClient`, `uploadFile`, `uploadData`, `usesDefaultHeaders`, and `customResponse` references are absent from package and host source.

## Phase 6: Final Verification And Review

**Type:** AFK

**Blocked by:** Phase 5

**What to build:** Verify the full redesign with package tests, host Xcode tests, surface scans, and final architecture review against the spec.

**Acceptance criteria:**
- [ ] `swift test` passes in `Packages/MavioNetwork`.
- [ ] `xcodebuild test -project Mavio.xcodeproj -scheme Mavio ...` succeeds.
- [ ] source scan confirms removed public surface is gone.
- [ ] final spec-compliance review finds no missing required behavior.
- [ ] final code-quality review finds no blocking architecture issues.
