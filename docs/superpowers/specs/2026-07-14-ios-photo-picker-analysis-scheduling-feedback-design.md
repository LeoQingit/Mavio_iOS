# iOS Photo Picker, Analysis Scheduling, and Clips Feedback Design

**Status:** Approved in conversation on 2026-07-14

## Purpose

Replace the obsolete system Photos-picker import handoff with the approved
custom video picker, move every import/download/preparation state onto the
Upload a video page, make unfinished Session execution deterministic and
user-scoped, and replace the old Clips blocking-HUD/system-Alert operation
flow with the approved task-card, toast, and serial-queue model.

This design preserves the already implemented Upload, Clips, Summary, player,
and clip-list geometry unless a rule below explicitly replaces it.

## Design Sources

The primary Lanhu project is identified by:

- Project ID: `08b10451-dcea-49e4-8a02-60fec2c17ffc`
- Stage ID: `695062fd-1bdd-421f-a8bb-2815691ed410`

Relevant designs are:

| Index | Design | ID | Purpose |
| --- | --- | --- | --- |
| 1 | `选择视频` | `8f6dd644-bd6c-4ab8-a1f5-2774300027be` | Custom album selection |
| 59 | `相册与云端` | `58710982-3b88-46cc-bf65-09fee3a25aa0` | Album and iCloud states |
| 79 | `上传失败` | `74b7766f-ee01-442f-8a53-639b954e0e81` | Upload failure state |
| 80 | `上传视频中` | `0f50c04c-3fb0-4f33-a811-0238c37fcf1e` | Upload preparation state |
| 34 | `上传视频分析完成` | `e0e9152c-8efa-4290-b871-5ce311ed25fe` | Upload completion state |
| 31 | `关闭下载提示` | `c14a5bd7-87eb-4429-b072-7c643f5337de` | Stop-task confirmation |
| 33 | `下载视频失败提示` | `0d285f6a-e530-48b4-aa96-55b6d49ff853` | Failed task card and toast |
| 37 | `下载视频` | `e8dd7ea1-62b0-4a24-82d8-351ecd7f5ab6` | Active task card |
| 75 | `下载成功` | `5ebbf2e1-9356-4b77-89b3-1caffdfec943` | Success toast |

Lanhu HTML/CSS annotations are the visual authority. The annotations are at
half scale for the 187.5 x 406 canvases; the corresponding iOS dimensions are
the original 375 x 812 design dimensions. Values explicitly confirmed in this
document override an older design or implementation value.

## Superseded Rules

This specification intentionally replaces the following older rules:

- The system `.photosPicker` presentation in `VideoPickerView` is replaced by
  the custom PhotoKit album page.
- The full-screen `importProgress` scrim, progress bar, percentage, and Cancel
  control are obsolete and must be deleted or permanently disconnected.
- There is no HUD, toast, progress overlay, or cancellation UI between Album
  and Upload a video.
- The automatic analysis resume currently triggered by app activation is
  obsolete. Foregrounding, cold launch, and login must not restart work.
- The temporary `pause.fill` allowance in the existing Clips player
  specification is revoked. Every Clips video player must use the approved
  local pause asset described below.
- The blocking Clips export HUD, locked controls, partial-success system
  Alerts, and silent-success deletion rules in
  `2026-07-10-ios-clips-ui-confirmation.md` and
  `2026-07-10-ios-local-tennis-analysis-clips-design.md` are replaced by the
  task-card, toast, and task-queue rules in this document.
- Existing Clips, Summary, full-screen player, clip-row, and delete-confirmation
  visual rules not related to shared task feedback remain in force.

## Scope

This batch includes:

- a custom full-library video picker backed by PhotoKit;
- full and Limited Photos permission behavior;
- direct navigation from Album to Upload a video;
- iCloud acquisition and local source preparation on the Upload page;
- truthful five-stage analysis progress and custom failure/retry states;
- persisted paused/failure state and user-scoped media ownership;
- a single-execution Session scheduler with process-local LIFO priority;
- backward-compatible Session-manifest migration;
- Clips download, stitch, and delete serialization;
- task-card, toast, retry, stop, and leave-page behavior;
- tests for the new state machines, persistence, navigation, and concurrency.

This batch does not include:

- Android parity;
- cloud upload or cloud Session synchronization;
- automatic background execution after iOS suspends or terminates the app;
- automatic recovery after app relaunch or login;
- changes to existing Summary content or normal Clips geometry;
- a new generic notification center outside Clips.

## Architecture

### Main-actor facade

`AnalysisSessionCoordinator` remains `@MainActor` and observable by SwiftUI.
It owns the user-facing Session collection, navigation signals, and commands.
It does not directly own concurrent task scheduling or PhotoKit callbacks.

### Execution scheduler

Add an internal `AnalysisExecutionScheduler` actor. It owns:

- the single global download/analysis execution slot;
- the process-local LIFO priority stack;
- the active Session ID and active task token;
- cooperative cancellation and stage-boundary checkpoints;
- restoration of the immediately preceding unfinished Session;
- rejection of stale completions after cancellation, logout, or account change.

The priority stack is not persisted. Only Session state, source state, reliable
progress, and safe checkpoints are persisted.

### PhotoKit boundary

A PhotoKit service owns authorization, video enumeration, thumbnails, supported
network-disabled availability probes, change observation, and source requests.
SwiftUI consumes typed values and does not call PhotoKit directly.

### Media preparation boundary

A source-preparation service owns iCloud acquisition, local byte copying,
capacity checks, media-track/duration validation, temporary-file cleanup, and
the atomic move into the owner-scoped Session directory.

### Analysis boundary

The existing `TennisVideoAnalyzer` remains the source of true analysis progress
and output. The app maps its five equal stages to UI state but does not
time-interpolate or invent progress.

### Task identity and ownership

Every asynchronous state commit validates all of:

- immutable `ownerUserID`;
- Session ID;
- active task token;
- current signed-in identity where a user-visible commit is made.

Any stale callback is discarded without changing a Session or another user's
state.

## Persisted Session Model

The manifest must distinguish these concepts even if the exact Swift enum
layout changes during implementation:

- source availability: PhotoKit asset reference or owner-scoped local file;
- execution condition: active, paused, failed, or completed;
- active phase: downloading, preparing, or one of the five analysis stages;
- failure kind: download, preparing, or analysis;
- reliable stage fraction and overall fraction;
- source asset identifier while a local copy does not yet exist;
- owner-scoped source filename after the copy succeeds;
- stage checkpoint and committed stage outputs;
- ball-hit and clip counts from completed stages only.

There is no persisted or visible `queued` Session state.

### Backward compatibility

Old manifests must continue to decode:

- old `preparing` and `analyzing` Sessions load as paused at their persisted
  phase and do not auto-resume;
- old completed Sessions retain their result and open normally;
- old failed Sessions retain their result and open as the closest matching
  stage failure;
- migration never deletes user media or analysis output merely because a new
  optional field is absent.

## Photos Authorization

Request full `.readWrite` Photos-library authorization.

### Authorized

Show all videos visible to the app.

### Limited

Show only the videos currently authorized by the user. Selection and upload
work normally. Do not add a manage-access banner or repeated prompt. Permission
recovery uses only the shared in-app dialog defined below.

### Denied or restricted on Album entry

Show the shared in-app dialog with:

- title: `Photos Access Required`
- message: `Allow photo library access in Settings to choose videos.`
- `Cancel`: return directly to Home;
- `Open Settings`: open the app's Settings page.

When the app returns from Settings:

- authorized or Limited: remain on Album and load videos;
- denied or restricted: return directly to Home without showing the dialog
  again during that return.

### Permission revoked before Session retry

The same dialog is used from an Upload failure page:

- `Cancel` leaves the user on the failure page;
- `Open Settings` opens Settings;
- returning with restored permission still leaves the Session failed and
  requires another explicit Retry tap;
- returning without permission does not immediately repeat the dialog.

When the permission dialog appears, Retry UI immediately returns to its complete
failure state; no spinner remains active behind the dialog.

The dialog uses the approved shared `283 x 226pt` card, `24pt` corner radius,
`235 x 52pt` primary button, `0.6` maximum backdrop opacity, `0.96` initial
scale, and `0.20s` ease-in/out presentation. It consumes backdrop interaction,
uses `Open Settings` as the emphasized primary action, and uses `Cancel` as the
secondary text action.

## Custom Album Page

### Navigation

The Album navigation bar exactly reuses Upload a video's navigation geometry:

- transparent bar beginning at the top safe-area bottom;
- fixed 54pt height;
- centered title `Album` using the current Upload title typography;
- 44 x 44pt back target, vertically centered;
- 20 x 20pt `icon_nav_back` with visible leading edge 24pt from the screen;
- grid begins flush with the navigation-bar bottom.

Back returns directly to Home and discards temporary picker selection. Reentry
creates a fresh picker state.

### Data set and ordering

- Query all authorized video assets across the entire library.
- Do not expose album switching, images, Live Photos, or video preview.
- Sort by `creationDate` descending.
- Assets with no creation date sort last.
- Use `localIdentifier` as the stable tie-breaker.
- Photo-library insertion and deletion update the visible list under the same
  ordering.

If the selected asset is deleted or loses Limited authorization while Album is
visible, clear selection and hide the action button without a toast or Alert.

An empty library displays only the approved page background and navigation bar.
It has no empty-state text, icon, toast, Alert, or action button.

### Grid geometry

- The grid is the page's only vertical scroll container.
- It has three equal columns.
- Each cell is a square with side `screenWidth / 3`.
- Row spacing, column spacing, leading margin, and trailing margin are all 0.
- Thumbnails use Aspect Fill and clip to the square.
- A pending or failed thumbnail is a solid black square with no spinner or
  error indicator. Its duration, cloud marker, and selection state remain
  visible, and the asset remains selectable.

### Selection

- Selection is single-choice.
- The complete square thumbnail is the hit target, including overlay areas.
- Tapping another asset transfers selection.
- Tapping the selected asset again clears selection.
- There is no preview, long-press action, context menu, drag, or press highlight.
- Switching selection crossfades old and new indicators simultaneously with
  `.easeInOut(duration: 0.20)` and no scale, translation, or spring.

Selection indicators:

- visual frame: 24 x 24pt;
- top inset: 6pt;
- trailing inset: 6pt;
- unselected: transparent circle with 1pt white stroke;
- selected: approved untinted green-check asset;
- no shadow or thumbnail scrim.

### iCloud marker

Use only supported PhotoKit APIs. Perform a network-disabled availability
probe. Show the marker only when PhotoKit positively reports that network
access is required. Hide it for local resources and unknown status.

The marker:

- has a 24 x 24pt visual frame;
- has top and leading insets of 4pt;
- updates without animation;
- does not begin a download when selected.

### Duration capsule

- Floor the source duration to whole seconds.
- Below one hour, format as `m:ss`.
- At or above one hour, format as `h:mm:ss`.
- Do not add a meaningless leading zero.
- Trailing inset: 6pt.
- Bottom inset: 6pt.
- Height: 18pt.
- Horizontal text padding: 6pt per side.
- Corner radius: 9pt.
- Background: `rgba(18, 18, 24, 0.90)`.
- Text: Inter Regular 11pt, fixed 14pt line height, white, one line.
- Width is intrinsic and trailing-anchored; do not scale or truncate.

### Upload action

The action button exists only while a video is selected.

- horizontal margins: 32pt;
- fixed height: 56pt;
- bottom edge: 12pt above the bottom safe-area top;
- corner radius: 30pt;
- fill: `#CBFF3D`;
- title: Inter Semi Bold 15pt, `#1D1D1D`;
- shadow: `rgba(203, 255, 61, 0.14)`, offset `(0, 10)`, radius 32pt;
- show/hide: opacity only, `.easeInOut(duration: 0.20)`;
- no translation, scale, or grid reflow.

The grid scrolls behind the fixed action area. At maximum scroll, the last row
can sit fully visible with 12pt between its bottom and the button's top.

Only the first rapid tap is accepted. It creates exactly one Session and one
navigation event. The picker does not replace the button with a spinner or
show a disabled visual state.

Returning to Album from Settings preserves the current scroll offset. Leaving
Album normally and opening it again resets scroll and selection.

## Direct Session Creation and Source Import

Tapping `Upload a video` immediately:

1. creates an owner-scoped Session manifest;
2. captures `PHAsset.localIdentifier`, source duration, capture date, and the
   existing English Session-title derivation;
3. reuses the currently visible picker thumbnail for the Session card;
4. navigates directly to Upload a video;
5. begins iCloud acquisition or local preparation on that page.

There is no intermediate UI of any kind.

Persist the card thumbnail asynchronously in the Session directory. If it is
not available, use a solid black placeholder and continue navigation.

Keep `PHAsset.localIdentifier` only until the source is atomically copied to
the user Session directory. Clear the identifier immediately after success.
All later analysis, Full Video playback, and clip playback use the local source
only. Keep the local source until the Session is deleted.

If the local source does not yet exist and the PhotoKit asset becomes
unavailable, retain the Session and enter `preparing failed`. Do not delete the
Session, navigate away, or show an extra Alert.

## Upload Page State Machine

The existing navigation, Session card, progress ring, statistic cards, and
five-row stage card retain their geometry.

### Top Session-card states

The metadata status copy is:

- iCloud acquisition: `downloading`;
- local preparation or analysis: `analyzing`;
- iCloud failure: `download failed`;
- local preparation failure: `preparing failed`;
- later analyzer failure: `analysis failed`;
- completion: retain the current `complete` UI.

The top-right status visual is:

- 16 x 16pt approved spinner during download, preparation, and analysis;
- user-provided 16 x 16pt Retry asset on failure;
- current gray 18 x 18pt completion check on completion.

The approved top spinner uses its current 16pt asset and rotates clockwise with
a linear one-second revolution while work is active.

The Retry icon has an exact 22 x 22pt transparent hit target, with the 16pt
asset centered. Render the white Retry asset at 0.50 opacity to match Lanhu.
No other part of the Session card triggers Retry.

### iCloud acquisition

While the source is downloading:

- Session-card status is `downloading`;
- top-right status is the spinner;
- `Preparing video` is the current loading row;
- all later rows are muted;
- the large ring remains exactly 0%;
- the ring shows only its empty track plus a white dot at six o'clock;
- center copy is `0%` and `ANALYZING`;
- ball hits and clips both display 0.

PhotoKit may continue while the app process remains alive and iOS permits it.
The app does not actively cancel merely because it entered the background.

### Preparing video

After iCloud acquisition, or immediately for a local asset, Preparing owns the
source copy and validation.

- True byte-copy progress maps to total progress 0% through 19%.
- Hold at 19% during video-track and duration validation.
- Validation success emits 20% and advances to Detecting ball hits.
- Do not fake interpolation while PhotoKit or validation reports no fraction.

The top status crossfades from `downloading` to `analyzing`; the spinner remains
visible. Other geometry does not move.

### Five analysis stages

The five stages remain equal shares of total progress:

| Stage | Total range | Retry/resume base |
| --- | --- | --- |
| Preparing video | 0%-20% | 0% |
| Detecting ball hits | 20%-40% | 20% |
| Creating clips | 40%-60% | 40% |
| Generating session summary | 60%-80% | 60% |
| Finalizing results | 80%-100% | 80% |

The current row shows the existing 18pt mini loading ring. Completed rows use
the current green 18pt check and active styling. Later rows are muted.

The mini ring preserves its approved behavior:

- 18 x 18pt;
- 2pt line width;
- six-o'clock origin;
- clockwise fill to closure, then clockwise erase from six o'clock;
- 1.4-second repeating cycle;
- approved lime/green angular gradient and round caps.

### Large progress ring

- Diameter: 210pt.
- Track and progress stroke: 12pt.
- Origin: six o'clock.
- Direction: clockwise.
- Progress caps: round.
- Gradient: lime at six o'clock, green at twelve o'clock, lime again at
  closure, using the current approved colors.
- White dot: 10pt.
- The dot center always lies on the progress-stroke centerline, independent of
  responsive ring diameter.
- Show the dot at 0%, throughout progress, and at 100%.
- At 100%, the closed endpoint and dot are at six o'clock.
- Display percentage by flooring true overall progress.
- Never display 100 before the final successful event.
- Do not smooth, ease, or time-interpolate numeric or arc progress.

Only status, icon, and stage transitions crossfade with
`.easeInOut(duration: 0.20)`.

## Upload Failure and Retry

All download, preparation, and analysis failures stay on Upload a video.
There is no old system analysis-error Alert, toast, automatic retry, or extra
error page.

Failure UI:

- top status uses the matching failure copy;
- top-right visual is Retry;
- the failed stage remains active in the left-side stage presentation;
- the failed stage's right-side visual is the user-provided warning asset;
- warning visual size: 18 x 18pt;
- warning color from Lanhu: `rgba(255, 187, 0, 1)`;
- warning is display-only;
- large ring and statistics retain the latest reliable state.

Retry behavior:

- only the Retry hit target starts a retry;
- first tap wins;
- Retry crossfades to spinner with `.easeInOut(duration: 0.20)`;
- ignore further taps until this attempt reaches a terminal state;
- another network or processing failure returns to failure UI;
- no automatic retry, toast, or non-permission Alert.

Retry and manual resume discard current-stage partial output, preserve prior
committed stages, and reset overall progress immediately to the stage base in
the table above. The reset itself is not animated.

Reliable statistic retention is:

- Preparing or Detecting failure: 0 ball hits and 0 clips;
- Creating failure: retain committed ball hits, clear partial clips;
- Summary or Finalizing failure: retain committed ball hits and clips.

## Completion

Retain the current completion UI, current gray top check, and current green
stage checks. The only ring correction is that the white dot remains visible at
100% at the closed six-o'clock endpoint.

After the final successful event, preserve the existing 600ms visual hold.

- If one or more clips exist, enter Clips after the hold.
- If no clips exist, remain on Upload's successful completion state with
  `0 ball hits` and `0 clips` until the user presses Back.
- Zero clips is a successful analysis, not an error, and has no Retry or extra
  action button.
- The Home card for this result displays
  `<duration> | 0 shots | 0 clips`.
- Reopening a zero-clip Session shows its Upload completion page.
- Reopening a completed nonempty Session enters Clips directly.

## Session Execution and Priority

### Single execution slot

At most one unfinished Session may download, prepare, or analyze at a time.
Completed Sessions do not consume or preempt the slot.

### Process-local LIFO priority

Entering an unfinished Session makes it the priority Session.

- Entering the already active Session is idempotent.
- Entering another unfinished Session cooperatively stops the current stage,
  saves its last safe checkpoint, marks it paused, and starts the newly entered
  Session.
- Entry order behaves as a stack: entering A, then B, then C means C completion
  restores B, and B completion restores A.
- A new upload enters its new Session page and therefore receives priority.
- There is no screen or Home copy that labels a Session as queued.

### Leaving and failure

- Returning Home from an active Session does not stop work or release priority.
- A failed Session holds priority while its failure page remains visible.
- Returning Home from that failed page releases priority and restores the
  preceding Session.
- If a Session restored in the background fails while its page is not visible,
  it releases priority immediately and restores the next earlier Session.
- Entering a failed Session takes priority but does not execute until Retry.
- Returning from a failed Session without Retry releases priority again.

### Completion

Completion immediately releases the execution slot, even while the user still
views that Session's Clips page or zero-clip completion page. The preceding
Session may resume in the background.

A background Session completion or failure updates persistence and Home only.
It never steals navigation from the currently visible page.

## Lifecycle and Manual Recovery

The lifecycle contract is:

| Scenario | Behavior |
| --- | --- |
| iCloud download while current page is visible | Keep showing `downloading` |
| App enters background but process remains alive | Do not actively cancel; continue if iOS permits |
| App is suspended or terminated | Use the last already persisted state/checkpoint; do not auto-resume |
| User force-quits and reopens | Do not auto-resume |
| Same user logs in again | Do not auto-resume |
| User enters Home | Retain the Session card |
| User taps a paused Session | Enter Upload and resume from its stage checkpoint |
| User taps a failed Session | Enter failure UI; wait for explicit Retry |

Remove the current `scenePhase == .active` auto-resume path.

State and safe checkpoints are persisted as work advances and at safe stage
boundaries. Correctness must not depend on receiving a termination callback,
because iOS may terminate a suspended process without one.

Stage-internal progress is not a durable checkpoint. After interruption:

- iCloud acquisition issues a new PhotoKit request;
- Preparing restarts at 0%;
- later analysis restarts at its 20%, 40%, 60%, or 80% stage base;
- already committed prior-stage artifacts remain;
- current-stage temporary files are removed before restart.

## Logout and Account Change

Logout cooperatively stops the current task and saves its safe checkpoint.
The Session and media remain owned by the original immutable `ownerUserID` and
are invisible to a different account.

Logging back into the original account reloads the Home card but does not
automatically resume. The user must enter the Session.

A PhotoKit or analysis callback racing with logout must fail the identity/token
validation and may not commit into either the old visible state or a new user's
scope.

## Home Session Status

Use the existing Session-card typography, divider, and disclosure treatment.
No new warning color or Home spinner is added.

Metadata status copy is:

- active iCloud acquisition: `<duration> | downloading`;
- active local work: `<duration> | analyzing`;
- iCloud failure: `<duration> | download failed`;
- local preparation failure: `<duration> | preparing failed`;
- later failure: `<duration> | analysis failed`;
- interrupted iCloud work: `<duration> | download paused`;
- interrupted local work: `<duration> | analysis paused`;
- completion: existing `<duration> | N shots | N clips`.

## Clips Shared Task Queue

Download, stitch, and delete share one process-local FIFO operation queue. Only
one batch executes at a time.

### Enqueueing

- All selection and operation controls remain enabled while a task runs.
- Each click snapshots an immutable operation kind and ordered clip-ID set.
- A later click appends a later batch.
- Deduplicate an exact duplicate with the same operation and same ID set.
- Before a batch begins, revalidate IDs and prune missing clips.
- Skip an empty batch silently.
- Skip a stitch batch with fewer than two remaining clips silently.
- Process clips serially in current All clips order.

### Batch task card

One task card represents one batch. For a multi-clip batch, it starts with the
first clip and updates thumbnail/title/metadata to the clip currently being
processed.

The active and failed card visuals use Lanhu indices 37 and 33 respectively.
At the 375pt reference width, their approved outer geometry is:

- horizontal inset: 16pt;
- responsive width: `screenWidth - 32pt`;
- fixed height: 78pt;
- background: `rgba(32, 32, 38, 1)`;
- inside 1pt border: `rgba(255, 255, 255, 0.05)`;
- thumbnail: 62 x 46pt, 16pt from card leading and top;
- title: Inter Medium 13pt, white;
- metadata: Inter Regular 11pt, `rgba(114, 114, 133, 1)`;
- close and retry assets use their approved untinted Lanhu appearance;
- task-card X hit target: 18 x 18pt.

Use the exact Lanhu task-card corner treatment, internal alignment, progress
track, and safe-area anchor. Do not substitute the old blocking HUD.

### Progress

- Batch progress is total progress across all requested clips, with equal share
  per clip.
- Download maps true export progress to 0%-95% of that clip's share.
- The Photos write holds at 95%; successful completion advances to 100%.
- Stitch uses the exporter's true progress.
- Delete advances only when each clip deletion reaches a terminal result.
- There is no timer-driven progress.

### Batch outcome

- Continue processing the complete original batch after an individual failure.
- Report only after the complete batch ends.
- Complete success: dismiss or transition the card, then show success toast.
- Partial failure: show one failure card and one failure toast for the failed
  sub-batch.
- The failure card does not duplicate failure copy; the toast carries
  `Download Failed`, `Create Video Failed`, or `Delete Failed` above the card.
- Failure card and failure toast appear in the same feedback transition.
- Retry operates only on failed clips and preserves successful effects.
- A retry that eventually completes all failed items shows the success toast.
- Failure pauses later queued batches.
- Closing a failure card abandons that failed sub-batch and starts the next
  queued batch.

For stitch, the task card uses title `Creating video`, the first selected clip
thumbnail, and the batch's selected-count and aggregate-duration metadata.

### Card transitions

- Card appearance/disappearance: opacity only,
  `.easeInOut(duration: 0.20)`.
- No vertical movement, scale, or spring.
- Thumbnail/content replacement and progress rollback:
  `.easeInOut(duration: 0.10)` crossfade.
- Keep a newly displayed card visible for at least 0.6 seconds.
- If another batch is queued, keep the card in place and crossfade its content
  to the next batch; show the prior success toast above it.
- If no batch follows, fade the card out before showing success toast.

## Clips Toasts

> **Superseded Toast clauses:** For Toast renderer ownership, visual styles,
> physical-bottom placement, task-card-relative placement, and parent Recording
> Toast dismissal, use
> `docs/superpowers/specs/2026-07-17-ios-toast-clips-reconciliation-design.md`.
> The queue, presenter timing/drop behavior, keyboard suppression, page lifecycle,
> task-card behavior, and layer order below remain authoritative.

Use Lanhu index 75 for the shared success-toast appearance and index 33 for the
failure-toast appearance. Outcome copy is:

| Outcome | Copy |
| --- | --- |
| Download success | `Saved to Photos` |
| Stitch success | `Saved to Photos` |
| Delete success | `Deleted` |
| Download failure | `Download Failed` |
| Stitch failure | `Create Video Failed` |
| Delete failure | `Delete Failed` |

Behavior:

- without a visible task card, the Toast bottom is exactly 34pt above the
  physical screen bottom and ignores safe areas;
- when any task card is visible, success and warning Toasts are exactly 8pt
  above it;
- opacity only, `.easeInOut(duration: 0.20)`;
- no translation or scale;
- the 2-second display timer begins after fade-in completes;
- toast is noninteractive;
- while one toast is visible, consume and discard new toast events;
- after hide, enforce a 0.2-second cooldown that also discards arrivals;
- while the keyboard is visible, do not show a toast and discard arrivals;
- a toast obscured by a full-screen player or modal continues its timer.

Leaving Clips clears current and pending Clips feedback. Presenting the
full-screen player or delete confirmation is not leaving Clips.

Layering is:

`Clips content < task card/toast < full-screen player < confirmation modal`.

## Stop Confirmation and Navigation

The stop-confirmation visual reuses Lanhu index 31, including its black 0.60
scrim, background treatment, centered card, typography, primary Continue
button, and secondary Stop command.

Operation-specific copy is:

| Operation | Title | Message |
| --- | --- | --- |
| Download | `Stop downloading?` | `Your download is still in progress. Are you sure you want to stop?` |
| Delete | `Stop deleting?` | `Your deletion is still in progress. Are you sure you want to stop?` |
| Stitch | `Stop creating video?` | `Your video is still being created. Are you sure you want to stop?` |

### Task-card X

- X opens the confirmation for the current batch.
- `Continue` keeps the task, card, queue, and page unchanged.
- `Stop` cancels only the current batch.
- Later queued batches remain and continue.
- Stay on Clips.
- Do not show an outcome toast for the stopped batch.

### Attempting to leave Clips

- If no current or queued task exists, leave normally.
- If work exists, show the current-operation stop confirmation.
- `Continue` keeps all work running and prevents navigation.
- `Stop` cancels the current batch and all queued batches, then leaves Clips.

Cancellation removes only incomplete temporary output. Already saved Photos
items and already committed deletions are not rolled back. Cancellation from
either entry point is silent and does not produce a success or failure toast.

The task continues while confirmation is visible. If it reaches a terminal
state first, dismiss the stale confirmation automatically and let the real
result win.

The existing clip-delete confirmation may appear while another task runs and
does not pause that task. Delete confirmation and stop confirmation remain
distinct concepts.

## Assets

User-provided iOS source sets are:

- Retry icon:
  `/Users/leoqin/Downloads/Frame_slices-5/Frame.png`, `Frame@2x.png`, and
  `Frame@3x.png`; verified at 16, 32, and 48px; semantic asset name
  `icon_retry`.
- Analysis warning icon:
  `/Users/leoqin/Downloads/Frame_slices-6/Frame.png`, `Frame@2x.png`, and
  `Frame@3x.png`; verified at 18, 36, and 54px; semantic asset name
  `icon_analysis_warning`.
- Player pause icon:
  `/Users/leoqin/Downloads/倍速_slices/Frame.png`, `Frame@2x.png`, and
  `Frame@3x.png`; verified at 14, 28, and 42px; semantic asset name
  `icon_clip_pause`.

`icon_clip_pause` replaces the SF Symbol `pause.fill` in the shared
`ClipVideoControls`. The replacement applies identically to the Clips main
player, Full Video full-screen player, and single-clip full-screen player. In
all three contexts, preserve the existing 14 x 14pt visual frame, 22 x 22pt
transparent hit target, alignment, playback behavior, and press behavior. Do
not tint, stretch, redraw, or substitute the supplied PNG asset.

Album selection and cloud assets must use the full iOS scale sets from the
referenced Lanhu designs and receive semantic English names consistent with
the current asset catalog. Do not retain remote Lanhu URLs in the app.

## Error Handling

- PhotoKit permission denial uses only the specified shared permission dialog.
- Network loss, iCloud failure, local-copy failure, validation failure, and
  analyzer failure use Upload's in-page failure state.
- A failed Retry never loops automatically.
- Missing picker thumbnails use black placeholders.
- Missing PhotoKit source before local persistence produces preparing failure.
- Insufficient storage is a preparing failure and preserves the Session.
- Current-stage temporary files are cleaned before retry or manual resume.
- Prior committed outputs and the local original are preserved.
- Clips batch partial failures use the task-card/toast flow, not system Alerts.

## Testing

### Unit tests

Add deterministic tests for:

- PhotoKit authorization mapping and denied/Settings return behavior;
- video-only sorting, missing dates, stable tie-breaking, and library changes;
- picker single-selection, deselection, asset removal, and button visibility;
- iCloud marker's local/remote/unknown mapping;
- duration formatting and Album geometry calculations;
- direct Album-to-Upload navigation and rapid-tap deduplication;
- manifest backward-compatible decoding;
- LIFO preemption, idempotent same-Session entry, completion restoration, and
  failure release/hold rules;
- account/token rejection of stale callbacks;
- stage progress mapping, floor semantics, 0%/100% white-dot visibility, and
  600ms completion routing;
- failure statistic retention and stage-base retry resets;
- task FIFO ordering, exact duplicate suppression, revalidation, partial
  success, failed-sub-batch retry, and stop behavior;
- toast visibility, 2-second timer, event-drop window, cooldown, keyboard
  suppression, and page-leave clearing.

### Integration and UI tests

Verify:

- the obsolete `importProgress` UI cannot appear;
- the Upload page is visible immediately after Album submission;
- scene activation and login do not auto-resume;
- active Home-return work continues without duplicate execution;
- failed Session reentry does not retry until the explicit Retry tap;
- zero clips stays on the successful Upload completion page;
- completed nonempty Session reentry opens Clips directly;
- task cards and toasts preserve the approved safe-area geometry;
- stop confirmations distinguish current-batch stop from leave-page stop-all;
- normal Clips and Summary geometry remains unchanged.

### Real-device verification

Simulator tests cannot prove all PhotoKit/iCloud behavior. On a signed-in
physical device, verify:

- full and Limited library authorization;
- an iCloud-only video's marker, download, network interruption, and retry;
- backgrounding while download/analysis is active;
- force-quit followed by manual Session recovery;
- Photos writes for single and batch downloads and stitched video;
- task-card/toast layering with the full-screen player and confirmation modal.

Run package tests, app unit tests, UI tests, a Debug simulator build, and a
Debug device build before completion. Perform a final property-by-property
visual comparison against the referenced Lanhu designs.
