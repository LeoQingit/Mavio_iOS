Status: ready-for-human

## What to build

Close the confirmed latest review findings for auth failure reporting, CI gate trust, and Android app auth runtime proof. Keep URL/host/path/baseURL/upload-port defense items deferred.

## Acceptance criteria

- [x] iOS terminal non-cancellation auth refresh failures report session invalidation even if the caller task is already cancelled.
- [x] iOS real refresh cancellation still does not report auth failure.
- [x] Android Gradle dependency-verification validator rejects job-level `continue-on-error`.
- [x] Android network workflow uses a source-fixed canonical iOS repository and sparse-checks out `NetworkContractFixtures.sha256`.
- [x] Android CI validator enforces the fixed canonical iOS repository and manifest sparse checkout.
- [x] Android production app auth wiring is covered by a behavior test, not only source substring checks.
- [x] Android required app-networking tests include production auth wiring and UserCore login reset durability by exact display name.
- [x] Android overlapping `handleRefreshFailure(null)` clears every relevant session generation.
- [x] Android refresh client storage is synchronized or atomic.
- [x] Targeted iOS/Android tests and validators have been run; dirty-tree guard exits are reported separately if they remain.

## Blocked by

None for source edits. Android GitHub branch protection remains a separate human-owned repository settings action.
