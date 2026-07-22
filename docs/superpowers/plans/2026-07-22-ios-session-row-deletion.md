# iOS Session Row Deletion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Every production change is test-driven: observe the focused test fail for the intended reason before writing the minimum implementation, then rerun it to green.

**Goal:** Make the entire Home session row open its session and add a native green full-swipe delete action that always asks for in-app confirmation before safely deleting the selected local session and its clips.

**Architecture:** Treat deletion as one coordinator-owned retirement transaction rather than a row-level filesystem call. The store atomically renames the owned session directory to a hidden same-volume tombstone before best-effort purge; the coordinator serializes deletion with scheduler work, drains the analyzer, recording finalizer, and thumbnail writer, revalidates the captured user identity, commits storage, and only then removes published state. MainTabView owns the captured UI request so the existing app-modal treatment can block the complete tab experience, while Home uses a fixed-height non-scrolling List to obtain reliable native swipeActions inside its existing outer ScrollView.

**Tech Stack:** Swift 5 language mode, SwiftUI, Observation, Foundation, XCTest, Xcode/iOS 17, xcodebuild

## Approved behavior

- “Session” means the app-owned local AnalysisSession, not a backend authentication session.
- Every state is deletable: queued, downloading, preparing, analyzing, paused, failed, and completed.
- Delete only the account-scoped local session directory and its source copy, manifest, checkpoints, thumbnails, clip artifacts, and cached exports. Never delete an original Photos asset or a video already exported to Photos.
- Use native trailing swipeActions, a trash icon, MavioUI.Colors.primary, and allowsFullSwipe: true. Exact circular Outlook-style actions are not required.
- A swipe-button tap and full swipe both request confirmation; neither directly deletes.
- Confirmation copy is exactly:
  - Delete this session?
  - This permanently deletes this session and all its clips.
  - Delete
  - Cancel
- Success removes the row without a toast. If it was the final row, hide the complete Your Sessions section.
- Failure retains the row and shows a warning toast with exactly Couldn't delete session. Try again.

## Global constraints

- Work only in /Users/leoqin/Developer/Mavio/mavio_ios_session_row_delete on branch codex/session-row-delete.
- Preserve the dirty files in the original worktree; never edit, stage, or reset them.
- Execute Tickets 01, 02, and 03 strictly in blocker order. Use a fresh implementer Subagent for each ticket, then a fresh spec-compliance reviewer, then a fresh code-quality reviewer. Fix findings with the same implementer and repeat the relevant review.
- Do not add a custom swipe recognizer or third-party dependency.
- Do not call PhotoKit deletion APIs or operate on URLs outside the store's hashed-owner analysis-session root.
- Once a confirmed deletion is admitted to the serialized coordinator queue, cancellation of the initiating SwiftUI task must not abandon retirement halfway through.
- Before the storage rename, any error must retain a recoverable published row. After the rename, purge failure is deferred and must not be surfaced as a failed deletion.
- Keep existing account-deletion and clip-deletion confirmation behavior unchanged.

---

### Task 1: Commit recoverable local session deletion

**Ticket:** docs/superpowers/issues/2026-07-22-01-ios-recoverable-session-deletion.md

**Files:**
- Modify: Mavio/Features/Analysis/AnalysisSessionStore.swift
- Modify: MavioTests/AnalysisSessionStoreTests.swift

#### 1.1 Write failing store tests

- [ ] Add focused tests named:
  - testDeleteMoveFailureLeavesCompleteSessionLoadable
  - testDeleteCommitHidesSessionWhenPhysicalCleanupFails
  - testListRecoversPendingSessionDeletion
  - testDeleteRemovesOnlyExactOwnerAndSessionDirectory
  - testDeleteRemovesLocalArtifactsButPreservesExternalMedia
  - testDeleteRejectsWrongOwnerAndPreservesSessions
- [ ] Build real store fixtures containing a manifest, local source, thumbnail, checkpoint, clip/export artifact, a second session, and an external sentinel file. Inject failures at the directory-move and post-commit removal boundaries instead of mocking AnalysisSessionStore.
- [ ] Assert that move failure throws while load/list still return the complete target. Assert that removal failure after a successful move returns success, makes load report missingSession, excludes the row from list, and leaves a recognized hidden tombstone for later cleanup.

#### 1.2 Run focused tests and verify RED

- [ ] Run:

    xcodebuild test \
      -project Mavio.xcodeproj \
      -scheme Mavio \
      -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
      -derivedDataPath /tmp/mavio-session-row-delete-store \
      -only-testing:MavioTests/AnalysisSessionStoreTests \
      CODE_SIGNING_ALLOWED=NO

- [ ] Record the expected failure: the store has no injected atomic deletion boundary and currently removes the live directory directly.

#### 1.3 Implement the atomic logical-delete boundary

- [ ] Add only two injected filesystem operations to AnalysisSessionStore: same-parent directory move and directory removal, with FileManager defaults.
- [ ] Keep delete(id:ownerUserID:) owner-validated by calling load before mutation.
- [ ] Generate a hidden sibling under the same owner sessions directory using the .session-delete prefix and .pending suffix, and require both embedded name components to parse as UUID values during recovery.
- [ ] Move the complete live directory to that sibling and treat the successful move as the irreversible logical commit.
- [ ] Best-effort remove the tombstone after the move. Never throw a post-commit purge error.
- [ ] Before normal list enumeration, best-effort remove only recognized non-symlink pending-delete directories. A failed recovery purge must not fail valid-session loading.
- [ ] Retain skipsHiddenFiles during normal discovery so a crash after the move cannot resurrect a row.

#### 1.4 Verify GREEN and commit

- [ ] Rerun the 1.2 command and require all AnalysisSessionStoreTests to pass.
- [ ] Review path containment, symlink handling, pre/post-commit error semantics, other-session isolation, external sentinel preservation, and absence of PhotoKit calls.
- [ ] Commit only the two Task 1 files with message feat: make session deletion recoverable.

---

### Task 2: Retire all runtime work before committing deletion

**Ticket:** docs/superpowers/issues/2026-07-22-02-ios-session-runtime-retirement.md

**Files:**
- Modify: Mavio/Features/Analysis/AnalysisExecutionScheduler.swift
- Modify: Mavio/Features/Analysis/AnalysisSessionCoordinator.swift
- Modify: Mavio/Features/Analysis/AnalysisSessionCard.swift
- Modify: Mavio/Features/Recording/RecordingWriter.swift
- Modify: MavioTests/AnalysisExecutionSchedulerTests.swift
- Modify: MavioTests/AnalysisSessionCoordinatorTests.swift

#### 2.1 Specify scheduler retirement and verify RED

- [ ] Add scheduler tests proving:
  - a queued ID is removed without disturbing active work;
  - an active ID emits exactly one cancellation;
  - duplicate retirement while cancellation is pending is idempotent;
  - worker acknowledgement starts the next eligible session and never restarts the retired ID;
  - a failed-priority holder releases the queue;
  - an absent/completed ID is a no-op.
- [ ] Run AnalysisExecutionSchedulerTests with derived data /tmp/mavio-session-row-delete-runtime and verify RED because retire(_:) does not exist.

#### 2.2 Implement scheduler retirement

- [ ] Add AnalysisExecutionScheduler.retire(_ sessionID: UUID) -> [AnalysisSchedulerDirective].
- [ ] Remove the ID from stack and clear matching failedHoldingPriority/failedRetryRequested state.
- [ ] If the ID owns the active lease and is not already cancelling, retain active, mark it cancelling, and return exactly one cancel directive. Do not clear the lease before workerStopped because checkpoint persistence still uses it.
- [ ] If the ID only held failed priority, start the next eligible queued lease. Ensure the existing pending-start directive path cannot start the retired ID.
- [ ] Rerun scheduler tests to GREEN.

#### 2.3 Write coordinator retirement tests and verify RED

- [ ] Introduce an internal captured request containing a session ID and UserSessionIdentity. Admission must require a still-published row whose owner matches identity.userID.
- [ ] Add tests for queued, downloading/preparing, analyzing, paused, failed-priority, and completed targets.
- [ ] Use blocking probes to prove this exact order:
  1. active worker cancellation and callback/checkpoint drain;
  2. matching recording-finalizer terminal result;
  3. target thumbnail cancellation and drain;
  4. current-identity revalidation;
  5. store directory move;
  6. published-state removal and cache eviction.
- [ ] Prove a queued target never invokes the runner, late progress/commit callbacks cannot rewrite or republish a committed deletion, and an unrelated next session keeps correct priority.
- [ ] Prove store move failure returns an error while the session and path entry remain published and persisted. An active row may have become safely paused before that failure.
- [ ] Prove same-user/new-generation replacement before commit does not delete the captured session.
- [ ] Run AnalysisSessionCoordinatorTests and verify RED because request/deletion, registry drain, and cache eviction APIs do not exist.

#### 2.4 Add finalizer and thumbnail drain primitives

- [ ] Add RecordingFinalizationRegistry.waitUntilSettled scoped by ownerUserID + sessionID across all registered generations. Capture matching handles and await terminal results; a writer failure is terminal, not an indication that it is still writing.
- [ ] Do not key the wait only by current generation: an adopted same-user recording can remain registered under an earlier generation.
- [ ] Add exact-key AnalysisSessionThumbnailCache.remove using the existing standardized URL/revision key.
- [ ] Do not introduce protocols, factories, or a second cache.

#### 2.5 Implement the serialized coordinator transaction

- [ ] Add deletionRequest(for:identity:) and deleteSession(_:) async throws as the only public individual-session deletion entry points.
- [ ] Admit deletion through enqueueSchedulerOperation. Return its result through a checked continuation or equivalent unstructured result task so view-task cancellation cannot cancel an admitted transaction.
- [ ] Revalidate the captured identity, target ID, and owner at operation start.
- [ ] Capture the exact target worker task, call scheduler.retire, apply its directives, and await that captured task.
- [ ] After worker drain, await registry settlement; then remove, cancel, and await the target thumbnail task because the worker may create it during finalization.
- [ ] Immediately before storage mutation, revalidate current identity and published ownership.
- [ ] Capture the exact thumbnail cache key and call Task 1's atomic store deletion.
- [ ] Only after store success remove target entries from sessions, pathsBySessionID, thumbnailRevisions, recordedPreparations, visibility/completion/recording-presentation state, and the cache. Preserve unrelated state.

#### 2.6 Verify GREEN and commit

- [ ] Run:

    xcodebuild test \
      -project Mavio.xcodeproj \
      -scheme Mavio \
      -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
      -derivedDataPath /tmp/mavio-session-row-delete-runtime \
      -only-testing:MavioTests/AnalysisExecutionSchedulerTests \
      -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
      -only-testing:MavioTests/AnalysisSessionStoreTests \
      CODE_SIGNING_ALLOWED=NO

- [ ] Require all selected tests to pass. Review stale starts, continuation single-resume, caller cancellation, late writer/thumbnail writes, and cross-identity deletion.
- [ ] Commit only Task 2 files with message feat: retire sessions before deletion.

---

### Task 3: Add full-row opening and native confirmed swipe deletion

**Ticket:** docs/superpowers/issues/2026-07-22-03-ios-home-session-row-deletion-ui.md

**Files:**
- Modify: Mavio/App/HomeView.swift
- Modify: Mavio/App/MainTabView.swift
- Modify: Mavio/App/ContentView.swift
- Modify: Mavio/Features/Credits/CreditsNoticeCoordinator.swift
- Reuse, modifying only if a generic wrapper is needed: Mavio/Features/Clips/ClipDeleteConfirmationView.swift
- Modify: MavioTests/MavioUITests.swift
- Modify: MavioTests/CreditsNoticeCoordinatorTests.swift

#### 3.1 Write failing interaction and presentation tests

- [ ] Add exact-copy tests for the session confirmation title, message, Delete, Cancel, and failure toast.
- [ ] Add MainTabSessionDeletionConfirmation tests beside account-confirmation tests: request capture, cancel, identity replacement, confirm-after-dismissal single-shot behavior, and mismatched-identity rejection.
- [ ] Host the session confirmation layer and verify background hit testing and accessibility are blocked while presented.
- [ ] Add Home tests proving a row's trailing/empty bounds activate its open callback, every runtime state exposes deletion, and an empty collection omits Your Sessions.
- [ ] Specify native swipe configuration: trailing edge, allowsFullSwipe true, trash label, and app-primary tint. Prefer a small immutable configuration value or hosted behavior over broad source-string matching.
- [ ] Add a completion-navigation test proving the session is rechecked after the 600 ms hold and deleted sessions do not navigate.
- [ ] Extend credits-notice tests so session confirmation defers a banner until dismissal.
- [ ] Run the focused tests and verify RED before implementation.

#### 3.2 Convert only the sessions container to a native List

- [ ] Keep Home's existing outer ScrollView and metrics.
- [ ] Replace only the sessions LazyVStack with a plain, non-scrolling List of height sessionRowHeight * sessionCount.
- [ ] Hide the List scroll background, separators, indicators, and row insets/margins; retain the current rounded dark container and 70-point rows.
- [ ] Keep each direct List row as one plain Button, explicitly fill the width, and apply a rectangular content shape so the complete visible row opens the exact session.
- [ ] Add native trailing swipeActions with allowsFullSwipe true. Its only action calls onRequestDeleteSession(session), displays Label(Delete, systemImage: trash), and uses MavioUI.Colors.primary.
- [ ] Do not state-filter deletion. If a destructive role overrides green on the target OS, omit the role; the confirmation card supplies the destructive boundary.

#### 3.3 Own confirmation at the MainTab boundary

- [ ] Add a small MainTabSessionDeletionConfirmation observable owner storing one captured AnalysisSessionDeletionRequest. It dismisses on identity change and consumes a valid request exactly once before invoking confirm.
- [ ] Share it between ContentView and MainTabView using the existing account-confirmation ownership pattern. Keep account and session confirmations mutually exclusive.
- [ ] Reuse the existing blur, backdrop, transition, accessibility behavior, and DestructiveConfirmationView with the approved copy.
- [ ] Hide the tab bar and ContentView's external toast/banner while either destructive confirmation is presented. Add and reliably release a credits-notice session-deletion blocker.
- [ ] On request, ask the coordinator for an identity-fenced deletion request and cancel any delayed completion-navigation task for that session.
- [ ] On confirm, dismiss first and start one async deletion. Suppress duplicate requests while that session is deleting.
- [ ] Success emits no toast. Failure shows the exact warning only if the captured identity remains current and the row remains present.
- [ ] Before delayed completion navigation, recheck that the session still exists, is completed, and has clips.

#### 3.4 Verify GREEN, build, and inspect native behavior

- [ ] Run:

    xcodebuild test \
      -project Mavio.xcodeproj \
      -scheme Mavio \
      -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
      -derivedDataPath /tmp/mavio-session-row-delete-ui \
      -only-testing:MavioTests/MavioUITests \
      -only-testing:MavioTests/CreditsNoticeCoordinatorTests \
      -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
      CODE_SIGNING_ALLOWED=NO

- [ ] Run:

    xcodebuild build \
      -project Mavio.xcodeproj \
      -scheme Mavio \
      -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath /tmp/mavio-session-row-delete-ui \
      CODE_SIGNING_ALLOWED=NO

- [ ] Inspect on the target simulator: the native action is green, trash icon readable, partial swipe cancels, action tap and full swipe open the same modal, and existing row height/corner clipping remain correct.
- [ ] Commit only Task 3 files with message feat: add confirmed session swipe deletion.

---

## Final integration gate

- [ ] Run the complete app unit-test target:

    xcodebuild test \
      -project Mavio.xcodeproj \
      -scheme Mavio \
      -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
      -derivedDataPath /tmp/mavio-session-row-delete-final \
      -only-testing:MavioTests \
      CODE_SIGNING_ALLOWED=NO

- [ ] Run the generic simulator build again from clean derived data.
- [ ] Ask one fresh final reviewer to inspect the complete diff from a13198c5d07b299faae23c457c75b583df091487 for spec compliance, data-loss risk, scheduler/writer races, identity fencing, UI modal layering, accessibility, and unintended behavior changes.
- [ ] Resolve each in-scope finding through the responsible Task implementer, rerun focused tests, repeat the relevant review, and rerun this final gate.
- [ ] Update all three issue files to Status: complete with verification evidence only after every gate passes.
