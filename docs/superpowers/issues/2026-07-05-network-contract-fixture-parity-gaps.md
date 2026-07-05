Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Add shared contract fixture coverage for known redirect and upload-progress parity drift points.

## Acceptance criteria

- [x] `redirect-policy.json` includes a multi-hop same-origin case.
- [x] iOS and Android redirect fixture tests consume the new multi-hop case through their platform redirect drivers.
- [x] `upload-progress.json` includes a case where transport emits `1.0` before decode success.
- [x] iOS and Android fixture tests prove terminal upload progress is not externally emitted before decode success.
- [x] Android bundled fixture mirror hashes are regenerated and match iOS canonical fixtures.

## Completion notes

- Added a same-origin multi-hop redirect fixture consumed by both platforms.
- Added an upload-progress decode-failure fixture where raw transport progress reaches `1.0` and observed progress is clamped to `nextDown(1.0)` without terminal success progress.
- Added production-path clamp tests for iOS `UploadProgressReporter` and Android `UploadProgressRequestBody`.
- Android bundled fixture JSON and checksum manifest now mirror the iOS canonical fixtures, with an Android checksum-manifest test preventing drift.

## Blocked by

None - can start after or alongside runtime slices.
