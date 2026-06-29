# Network Runtime Parity Follow-Up Design

> Historical parity batch. Timeout policy text in this document was superseded by later Android call-timeout and upload-profile work; use `docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md` plus current source/tests as runtime truth.

## Goal

Align the iOS and Android network frameworks on the runtime behavior decisions approved after the latest multi-agent review, while keeping URL, host, path, base URL, and port input-defense findings out of this round.

## Scope

This change set covers only approved runtime and project-governance changes:

- Remove Android's extra refresh discard callback and cancellation discard behavior so auth refresh staging semantics match iOS.
- Change Android diagnostic body cap accounting so early-capped diagnostic responses report only bytes actually read, matching iOS.
- Change Android backend failure log categories from `backend:<code>` to `backend_status:<code>`, matching iOS.
- Change iOS missing upload file behavior so it fails without first reporting upload progress `0`, matching Android.
- Update local issue tracker state for already-completed runtime-hardening tasks.
- Add the historical raw-URLSession-removal plan file to version control.

## Non-Goals

The following reviewed items remain intentionally unchanged:

- URL, host, path, base URL, upload URL, explicit port, unsafe-host, and literal-host input-defense changes.
- Default timeout parity. iOS keeps `30s/60s` request/resource defaults; Android keeps `10s/60s/60s/0` connect/read/write/call defaults.
- Redirect chain length parity. Android keeps its explicit five-hop redirect cap; iOS keeps URLSession's platform redirect mechanism with the existing same-origin and replay-safe guard.
- Product environment policy parity, including debug/testing environment selection differences already documented for Android.

## Decisions

### Android Refresh Discard Removal

Android currently has a `discardRefreshedSession` callback that removes a staged refresh token if cancellation happens after loading but before commit. The iOS framework has no equivalent discard channel. The approved decision is that this Android behavior is over-defensive for this app's usage and should be removed rather than copied to iOS.

After the change, both platforms use the same simpler model: loading a refreshed session may stage token state, commit removes and persists the staged token, and cancellation before commit does not trigger an extra discard callback. Existing bounded staging and object lifetime remain the cleanup mechanisms.

### Android Diagnostic Byte Count

Android currently uses `Content-Length` to raise the reported observed byte count when a diagnostic-capped response is returned early. iOS reports only bytes actually read before the diagnostic cap path completes. The approved decision is to align Android to iOS.

After the change, Android diagnostic cap early returns should set `observedByteCount` to the number of bytes read from the response stream. This preserves the retained body cap behavior while removing a cross-platform classification difference for oversized diagnostic responses.

### Android Log Category

Backend failure log categories should match iOS. Android should emit `backend_status:<code>` for `NetworkError.Backend` instead of `backend:<code>`.

This is a logging taxonomy change only. It must not change error classification, response decoding, or retry behavior.

### iOS Missing Upload File Progress

iOS currently reports upload progress `0` before failing with `fileNotFound` when an upload file is missing and a progress handler is present. Android fails before upload body construction and emits no progress event. The approved decision is to align iOS to Android.

After the change, missing upload files fail before progress reporting. Successful upload progress and cancellation behavior remain unchanged.

### Project Governance Cleanup

The local issue tracker should reflect tasks that have already been implemented and verified. Runtime-hardening issue files that still say `ready-for-agent` should be marked complete with their relevant acceptance criteria checked.

The historical raw-URLSession-removal plan file should be tracked as a project governance artifact instead of remaining untracked.

## Architecture

The implementation should be narrowly scoped:

- Android auth refresh changes stay inside `mavio-network` auth interfaces, `TokenRefreshCoordinator`, and the app glue coordinator that currently implements discard.
- Android diagnostic accounting changes stay inside `ResponseBodyCollector` and its tests.
- Android logging taxonomy changes stay inside `NetworkEventRecorder` and logging tests.
- iOS upload progress changes stay inside the session/upload path and existing upload tests.
- Issue and plan cleanup stays in `docs/superpowers`.

No new dependency or public feature should be introduced.

## Testing Strategy

Use test-first changes for each behavior:

- Android auth refresh: update or remove discard-specific tests so cancellation after load before commit no longer expects discard, while preserving existing cancellation and commit invariants.
- Android diagnostic body cap: add or update a test proving early diagnostic cap reports actual read bytes even when `Content-Length` is larger.
- Android logging: update logging tests to expect `backend_status:<code>`.
- iOS upload missing file: update upload tests to expect no progress callback before `fileNotFound`.

Run targeted tests after each slice, then run the full relevant suites:

- `swift test` in `Packages/MavioNetwork`.
- `./gradlew :mavio-network:test` from the Android root with JDK 17.
- `./gradlew :mavio-app-networking:test` if app glue changes are covered there.

## Acceptance Criteria

- Android no longer exposes or calls `discardRefreshedSession`.
- Android refresh cancellation behavior remains deterministic and existing refresh tests pass after expectation updates.
- Android diagnostic cap reports actual bytes read rather than `Content-Length` when it returns early.
- Android backend failure log category matches iOS: `backend_status:<code>`.
- iOS missing upload file failure emits no upload progress event before `fileNotFound`.
- Completed runtime-hardening issue files no longer advertise themselves as ready work.
- The historical raw-URLSession-removal plan file is tracked.
- iOS and Android tests listed in the testing strategy pass.

## Risks

Removing Android discard simplifies parity with iOS but intentionally drops a narrow sensitive-data cleanup hook. The accepted mitigation is that staged refresh state remains bounded and in-memory.

Changing Android diagnostic byte accounting may reduce body-limit classification precision for diagnostic-capped responses with large `Content-Length`. This is intentional because the approved cross-platform semantic is "bytes actually read."

Removing the iOS missing-file progress `0` event may affect callers that observed failure-path progress callbacks. That path is pre-upload failure, and Android already treats it as no-progress.
