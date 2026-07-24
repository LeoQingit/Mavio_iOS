# Reduce authenticated cold-start session publication latency

Status: ready-for-agent
Labels: ready-for-agent, ios, performance, local-storage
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

## Acceptance criteria

- [ ] Sessions publish without waiting for thumbnail decoding.
- [ ] Visible rows still load and display persisted thumbnails asynchronously.
- [ ] Reload does not perform a second manifest decode merely to derive paths
      for every already-listed session.
- [ ] Account ownership and generation fences remain covered.
- [ ] Focused and related regression tests pass.
- [ ] Independent standards and spec reviews report no unresolved findings.

## Review focus

Review publication ordering, identity changes during reload, deletion/reload
fences, account-directory validation, and accidental new I/O or task lifetime
complexity.
