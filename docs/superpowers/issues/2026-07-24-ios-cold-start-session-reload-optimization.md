# Reduce authenticated cold-start session publication latency

Status: complete
Labels: ios, performance, local-storage
Priority: P0/P1
Phase: P0/P1

## Goal

Reduce the time from real account identity publication to locally persisted
analysis sessions becoming visible, without weakening account ownership,
generation fencing, recovery, or logout behavior.

## Agreed behavior

- The account identity boundary remains unchanged: account-owned local data is
  not selected before a real `UserSessionIdentity` exists.
- Persisted sessions may publish before their card thumbnails are decoded.
  Visible rows may briefly show the existing placeholder while their existing
  row-owned tasks load thumbnails.
- P1 uses a one-off local benchmark for before/after evidence. XCTest does not
  enforce a wall-clock threshold, and production gains no permanent timing log.

## Test seams

- P0 crosses `AnalysisSessionCoordinator.reload()`: thumbnail preparation must
  not delay observable session publication.
- P1 crosses `AnalysisSessionStore`: one account-scoped restore entry contains
  both its validated session and paths so callers do not perform a second
  manifest lookup for every session.

## TDD phases

### P0 — publish sessions before thumbnails

1. RED: block thumbnail loading and prove the current reload cannot publish
   sessions independently.
2. GREEN: remove cold-start thumbnail prewarming from reload and rely on the
   existing visible-row thumbnail task.
3. Preserve identity and publication-generation fencing.
4. Run focused coordinator and thumbnail tests, then independent review.

#### P0 implementation checkpoint — 2026-07-24

- RED: the focused
  `testColdStartReloadPublishesSessionsWithoutPreparingThumbnails` run failed
  because reload entered the blocked thumbnail loader before publishing
  sessions.
- GREEN: reload no longer prewarms persisted card thumbnails. It publishes
  paths and thumbnail revisions before sessions; visible rows retain their
  existing asynchronous thumbnail task.
- Focused GREEN and related coordinator/thumbnail tests passed. The deletion
  cache test now prepares its visible thumbnail explicitly instead of relying
  on cold-start prewarming.
- The identity and publication-generation guard remains immediately before
  observable publication.

#### P0 review-remediation checkpoint — 2026-07-24

- Restored deterministic coverage for a deletion that commits after reload has
  prepared its publication snapshot. A narrowly injected, default no-op
  publication-preparation seam pauses immediately before the existing identity
  and generation guard; releasing the stale reload cannot republish either the
  deleted session or its paths.
- Replaced the unbounded thumbnail signal wait with a bounded XCTest
  expectation. An inverted loader expectation proves reload does not request a
  thumbnail, while the session observation still verifies paths and thumbnail
  revision are ready before session publication.
- Removed the obsolete blocking thumbnail-prewarm test helper.
- The publication-snapshot regression now uses a bounded XCTest arrival
  expectation instead of waiting directly on the gate. Its timeout path
  cancels reload, releases both current and not-yet-entered gate waits, and
  drains the reload task before the test returns.
- Both remediation tests, the related identity/deletion publication regressions,
  the persisted-thumbnail row tests, and `AnalysisSessionThumbnailGeneratorTests`
  pass on the iOS Simulator.

### P1 — remove duplicate manifest reads

1. Capture a one-off local baseline with a representative persisted-session
   fixture; record results without adding a timing assertion.
2. RED: specify an account-scoped store restore entry that returns a validated
   session together with its paths.
3. GREEN: have coordinator reload consume those entries instead of calling
   `paths(id:ownerUserID:)` once per listed session.
4. Preserve owner validation, ordering, recovery, draft handling, and existing
   standalone `paths` behavior for other callers.
5. Re-run the same one-off benchmark, focused store/coordinator tests, and
   independent review.

#### P1 baseline — 2026-07-24

- Conditions: Debug XCTest on the iOS 26.5 iPhone 17 Pro simulator, parallel
  testing disabled.
- Fixture: 120 persisted sessions for one account; each session had its normal
  manifest, source, thumbnail, checkpoint, and cached export artifacts.
  Fixture creation was outside the timed region.
- Path: one `store.list(ownerUserID:)` followed by one
  `store.paths(id:ownerUserID:)` for every listed session.
- Measurement: one warm-up followed by seven runs against the same fixture.
  Results were 32.091, 32.877, 31.849, 34.647, 29.459, 27.599, and 26.908 ms;
  median 31.849 ms.
- This was a temporary XCTest harness with no timing assertion. The same
  fixture and loop will be reused for the optimized measurement, then removed.

#### P1 optimized measurement — 2026-07-24

- The same 120-session fixture, simulator, build configuration, warm-up, and
  seven-run loop measured the account-scoped `restoreEntries(ownerUserID:)`
  path.
- Results were 22.643, 19.178, 18.878, 19.188, 18.963, 19.794, and 20.259 ms;
  median 19.188 ms, down from 31.849 ms (39.8%).
- The temporary benchmark test was removed after recording these results. No
  XCTest timing threshold or production timing log remains.

#### P1 implementation checkpoint — 2026-07-24

- RED: the focused restore-entry behavior test failed to compile because
  `AnalysisSessionStore` did not expose `restoreEntries(ownerUserID:)`.
- GREEN: `AnalysisSessionRestoreEntry` now returns the already-decoded,
  owner-validated session with its paths. Reload consumes these entries and no
  longer calls `paths(id:ownerUserID:)` for every listed session.
- Restore entries retain newest-first ordering and account scoping, and reject
  a manifest whose session ID does not match its containing directory.
  Standalone `paths` remains unchanged for its other callers.
- All 50 `AnalysisSessionStoreTests` and 14 focused coordinator cold-start,
  reload, identity, and deletion regressions passed on the iOS Simulator.

#### P1 review-remediation checkpoint — 2026-07-24

- RED: focused tests proved the first restore scan accepted both an uppercase,
  noncanonical UUID directory name and a canonical-name symlink whose manifest
  lived outside the account store.
- GREEN: `restoreEntries(ownerUserID:)` now prefetches and validates directory
  and symbolic-link resource values, requires the exact lowercase UUID spelling
  produced by `sessionDirectory`, then validates manifest owner and session ID.
  Neither invalid artifact can produce a restore entry or external paths.
- `list(ownerUserID:)` now projects `restoreEntries(ownerUserID:).map(\.session)`,
  making the validated scan the single source of truth instead of maintaining a
  second directory enumeration and manifest decoder.
- The stricter `list` filtering only changes invalid store artifacts:
  non-directories, symbolic links, noncanonical UUID directory names, or
  manifests with a mismatched owner/session ID are now ignored. Directories
  created by the store already use the required lowercase canonical name, so
  valid persisted sessions retain their ordering and results.
- The benchmark was not rerun: the remediation retains one directory scan and
  one manifest decode per valid session. All 52 `AnalysisSessionStoreTests` and
  the same 14 focused coordinator regressions passed.

## Acceptance criteria

- [x] Sessions publish without waiting for thumbnail decoding.
- [x] Visible rows still load and display persisted thumbnails asynchronously.
- [x] Reload does not perform a second manifest decode merely to derive paths
      for every already-listed session.
- [x] Account ownership and generation fences remain covered.
- [x] Focused and related regression tests pass.
- [x] Independent standards and spec reviews report no unresolved findings.

## Final verification

- P0 Standards review: PASS after bounded-wait and task-drain remediation.
- P0 Spec review: PASS after restoring the deletion/publication-generation
  regression.
- P1 Standards review: PASS after consolidating directory scanning into one
  validated restore path.
- P1 Spec review: PASS after rejecting noncanonical directories and symbolic
  links before manifest publication.
- Final combined current-worktree run passed `AnalysisSessionStoreTests`, the
  selected cold-start/reload/identity/deletion coordinator regressions, and
  `AnalysisSessionThumbnailGeneratorTests` with `xcodebuild` exit 0.
- `git diff --check` passes; no temporary benchmark, timing threshold, or
  production timing log remains.

## Review focus

Review publication ordering, identity changes during reload, deletion/reload
fences, account-directory validation, and accidental new I/O or task lifetime
complexity.
