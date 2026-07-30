# iOS Local Tennis Analysis and Clips Design

**Status:** Approved on 2026-07-10

## Purpose

Integrate the real local tennis-video analysis implementation from
`/Users/leoqin/Developer/MavioTennisAnalysis` into the Mavio iOS app. The app
must analyze a user-selected video on device, present real five-stage progress,
persist user-owned sessions, and route successful non-empty results into the
Lanhu Clips experience.

The implementation must not use timer-driven mock progress or mock analysis
results. All counts, ranges, percentages, thumbnails, playback boundaries, and
exports must derive from the selected video and the local Core ML pipeline.

## Design Sources

- Upload analysis, in-progress state:
  `image_id=08837dc9-7a97-45a9-9f86-2541c430f425`
- Upload analysis, completed state:
  `image_id=737235b4-a60c-40c7-9811-5d649c08fe74`
- Clips result page:
  `image_id=d10dcd80-9f2c-46b4-aada-9f65039122ae`
- Clips multi-select states:
  - unselected: `image_id=7347437e-7cab-4411-8497-9691cb3f4fbb`
  - selected: `image_id=e88c864f-60aa-4ff9-9d23-4021bb2dde85`
  - all selected: `image_id=975ec2db-5238-4cfe-8fef-2061c0bea885`
- Saved-to-Photos state:
  `image_id=ee386088-25dc-4ec5-a1c7-55572fd414c8`

Lanhu HTML/CSS annotations are the visual authority. The existing Mavio design
tokens, fonts, and local image assets remain the implementation primitives.
No layout, color, font, icon, or animation value may be invented when the
design source or an existing token supplies it.

## Relationship to the Previous Package Design

This document extends and partially supersedes
`docs/superpowers/specs/2026-06-23-mavio-tennis-analysis-spm-design.md` for app
integration.

The earlier package design intentionally combined analysis and export in
`TennisHitVideoClipper.exportClippedVideo` and treated zero detected hits as
`noHitsDetected`. Those two decisions do not match the approved product flow:

- analysis and export are separate operations;
- zero hits is a successful analysis result;
- video files are exported only when the user downloads or stitches clips.

The old convenience export API may remain for compatibility, but the Mavio app
must use the new analyzer and exporter interfaces described here.

## Scope

This batch includes:

- vendoring the verified Swift package sources into the iOS repository;
- real local video analysis with five equal progress stages;
- overlapping-hit deduplication;
- user-scoped local Session persistence;
- stage-boundary checkpoint and resume;
- Upload page integration and routing;
- the Clips tab and its bounded original-video playback;
- single and multiple clip download;
- chronological stitching of selected clips;
- clip deletion and aggregate recomputation;
- true cancellation and temporary-file cleanup;
- simulator, package, app, and real-device verification.

This batch excludes:

- the Summary page content and its dedicated view model;
- cloud upload or cloud synchronization;
- Android integration;
- true resume from the middle of an audio-detection pass;
- pre-generating a physical video file for every detected clip;
- automatically playing the next clip;
- a batch share feature;
- expanding the current UI-only authentication screens into full backend login
  and registration flows.

The `Summary` segment remains visible for design fidelity but is disabled and
does not navigate.

## Source Ownership

`/Users/leoqin/Developer/MavioTennisAnalysis` has no Git remote and currently
contains uncommitted, verified work. An absolute local-package reference would
not be reproducible for CI or another developer.

Copy only the production package inputs into the iOS repository:

```text
Packages/MavioTennisAnalysis/
├── Package.swift
├── Sources/
└── Tests/
```

Do not copy the Demo app, `.build`, DerivedData, or other generated files. The
vendored package becomes the app's canonical production copy. The original
local project remains unchanged after extraction.

## Architecture

### Package-facing modules

#### TennisVideoAnalyzer

`TennisVideoAnalyzer` owns one complete analysis run behind one app-facing
interface. It accepts the source URL, analysis options, a package-owned
checkpoint location, an App-selected artifact directory, and a progress
callback or async update stream.

It performs:

1. asset preparation and validation;
2. audio classification;
3. overlapping-hit deduplication;
4. keep-range and removed-range planning;
5. clip metadata and midpoint thumbnail generation;
6. Clips-page aggregate calculation;
7. final result validation.

It returns a `TennisVideoAnalysisResult` containing:

- original duration;
- deduplicated hits;
- low-confidence diagnostic candidates;
- audio observations retained for diagnostics;
- ordered keep ranges;
- ordered removed ranges;
- per-clip hit membership;
- per-clip generated thumbnail URL within the supplied artifact directory;
- active duration, dead duration, and review-reduction values required by the
  Clips page.

An empty hit list and empty clip list are valid successful results.

#### TennisClipExporter

`TennisClipExporter` is independent from analysis. It accepts the source URL,
one or more source time ranges, a destination URL, and a real progress callback.

- One range exports one independent clip.
- Multiple ranges are sorted by source start time and stitched into one video.
- Cancellation must stop `AVAssetExportSession`, remove partial output, and
  surface `CancellationError`.
- The exporter must preserve source orientation, video, and audio.

The existing low-level `VideoCompositionExporter` may remain internal and back
this public facade.

### App-facing modules

#### AnalysisSessionCoordinator

This actor is the single owner of the app workflow:

- Photos selection and iCloud-backed import;
- current-user validation;
- Session directory creation;
- source file persistence;
- analyzer start, progress, checkpoint, pause, and resume;
- atomic result persistence;
- Home Session state;
- navigation to Clips for non-empty results;
- remaining on Upload for an empty successful result.

Views do not call the detector, planner, or exporter directly.

#### AnalysisSessionStore

This actor owns user-scoped filesystem access and atomic JSON persistence. It
must reject cross-user reads and writes even if a caller passes a valid path.

#### ClipPlaybackController

This main-actor module owns `AVPlayer` and implements:

- selected clip range;
- exact seek to source start;
- a boundary observer at source end;
- pause and rewind to source start at the boundary;
- range-clamped scrubbing;
- full original-video playback;
- restoration of selected clip and position after original-video playback.

#### Clips feature state

The Clips feature state owns current clip selection, multi-select mode,
temporary selected IDs, download/stitch progress, and deletion commands. It
does not duplicate Session persistence or AVPlayer behavior.

## Video Import Contract

- The Home `Upload a video` action pushes the app-styled video picker flow.
- Use the iOS 17 inline system Photos picker inside the Mavio navigation wrapper.
- Filter to videos and allow one selection.
- iCloud-backed assets are supported. While the selected original downloads,
  show the previously approved blocking progress HUD with percent and cancel.
- Preserve the selected original file. Do not transcode during import.
- Apply no artificial duration or file-size limit. Before moving the imported
  source, require `volumeAvailableCapacityForImportantUsage` to be at least the
  downloaded source file size. Before an export, require at least the source
  file size as a conservative temporary-output budget. Filesystem out-of-space
  failures remain authoritative if capacity changes after either check.
- Copy the source into the owner-scoped Session directory before analysis.
- Exclude the persisted copy from backup and apply the Session file-protection
  policy.
- Generate the Session-card thumbnail at 1.0 second, falling back to 0 for a
  shorter video, with preferred transform applied.
- Generate the fixed-English Session title from capture time, falling back to
  selection time: `<Weekday> <Morning|Afternoon|Evening|Night> Session`.
- Dayparts are Morning 05:00-11:59, Afternoon 12:00-16:59, Evening
  17:00-21:59, and Night 22:00-04:59.
- The Session-card spinner covers import and thumbnail preparation. It changes
  to the approved gray file-ready check once the local source is ready; that
  indicator does not represent analysis completion.

## User Ownership and Local Storage

### Identity source

Every Session has an immutable `ownerUserID`. The only production identity
source is `UserView.id` returned by `/users/me` and stored in `UserCore`.
Username, email, access token, refresh token, and session generation are not
valid owner identifiers.

`UserCore` must expose its current user safely. Session creation is unavailable
until the current user has loaded. There is no anonymous production fallback.

### Debug identity

The current auth UI does not yet call backend authentication. Simulator and UI
test execution may inject a user only when all of these are true:

- the app is compiled with `DEBUG`;
- an explicit `MAVIO_DEBUG_USER_ID` launch environment value is present;
- the value is non-empty.

Production builds must not compile or execute the injection path. Debug builds
without the explicit value must behave like production and refuse to create an
unowned Session. UI tests use a deterministic value such as
`mavio-ui-test-user`.

### Directory layout

```text
Application Support/
└── Users/
    └── <user-scope>/
        └── Sessions/
            └── <session-id>/
                ├── source.<extension>
                ├── analysis.json
                ├── checkpoint.json
                ├── thumbnails/
                └── exports/
```

`user-scope` is the lowercase hexadecimal SHA-256 digest of the UTF-8 encoded
stable user ID. This prevents an arbitrary backend identifier from becoming a
filesystem path component. Every create, list, load, update, resume, and delete
operation validates both the current user and the manifest's `ownerUserID`.

The Session coordinator captures both `ownerUserID` and auth-session generation
when work starts. If either changes, the old task may save only its last safe
checkpoint and must not commit a result or publish UI updates.

### Session manifest

The persisted Session contains:

- Session ID;
- immutable owner user ID;
- title and creation time;
- source relative path and source file identity;
- original duration;
- analysis-options version;
- current state and last completed stage;
- deduplicated hit events;
- ordered active and removed ranges;
- current effective clips;
- thumbnail paths;
- optional per-clip export cache paths.

Persist media times as rational `CMTime` components (`value` and `timescale`),
not only floating-point seconds.

Each clip contains a stable ID, display order, source time range, member hit
IDs, thumbnail path, and optional export cache path. `shotCount` is derived from
member hit IDs instead of becoming a second source of truth.

Thumbnail time is the midpoint of the clip's source range.

### Filesystem policy

- Exclude each user Session directory from iCloud backup.
- Apply `FileProtectionType.completeUntilFirstUserAuthentication` to Session
  files so they remain protected across reboot while allowing resume after the
  first device unlock.
- Keep the source video until the Session or account is deleted.
- Cache successful single-clip exports for reuse.
- Delete stitched temporary output after it is saved to Photos.
- Delete all local Sessions when the associated account is deleted.
- On ordinary logout, checkpoint active analysis and retain that user's files.
- A different account can neither list nor open retained Sessions.
- The original user can resume after logging in again.

## Analysis Result Semantics

### Hit deduplication

SoundAnalysis uses overlapping windows. Raw positive windows must not be shown
as physical tennis shots.

Sort detected hits by start time. Merge a connected group whenever hit time
ranges overlap. Represent the group with the highest-confidence hit. Do not add
an arbitrary temporal tolerance beyond actual range overlap.

Per-clip hit membership is calculated from deduplicated events whose time range
intersects the clip range.

### Empty success

Zero detected hits is not an error.

- Analysis completes all five stages.
- Progress reaches 100%.
- Ball hits displays 0.
- Clips displays 0.
- The user remains on Upload a video.
- No Clips page is pushed.
- No error state, retry control, or error-specific back control is added.
- The existing navigation-bar back button remains available.

The app-facing analyzer must not call the existing validated export path that
throws `noHitsDetected`.

## Five-Stage Progress

The stages are:

1. `Preparing video`
2. `Detecting ball hits`
3. `Creating clips`
4. `Generating summary`
5. `Finalizing results`

Each stage contributes exactly 20% of total progress:

```text
overallFraction = (stageIndex + stageFraction) / 5
```

`stageIndex` is zero-based and `stageFraction` is clamped to `0...1`. Published
overall progress is monotonic.

No stage is timer-driven:

- Preparing advances from completed asset-validation operations.
- Detecting advances from processed audio presentation time divided by source
  duration.
- Creating advances from planned clips and completed thumbnail inputs; an
  empty plan completes successfully.
- Generating summary computes only Clips-page aggregates in this batch:
  active duration, dead duration, timeline data, and review reduction.
- Finalizing advances through atomic manifest write, validation, checkpoint
  removal, and terminal state publication.

The Summary page is still excluded even though the lightweight Clips aggregates
are real work performed during the fourth stage.

## Cancellation, Backgrounding, and Resume

- Returning from Upload to Home does not cancel analysis. Home shows the
  Session as analyzing.
- Audio reading checks task cancellation and cancels `AVAssetReader`.
- Export cancellation cancels `AVAssetExportSession` and removes partial files.
- Before background expiration or logout, the coordinator stores the last
  completed stage checkpoint.
- Resume begins after the last completed stage.
- If interruption occurs during hit detection, detection restarts from its
  beginning. In-stage audio checkpoints are not claimed.
- Account changes prevent stale work from committing results.
- A completed empty result remains completed and is not retried automatically.

## Upload-to-Clips Routing

- Non-empty successful analysis atomically commits the Session and pushes the
  Clips page.
- Empty successful analysis commits the Session and remains on Upload.
- On first entry to Clips, Clip 01 is selected.
- Its player is paused at the clip's source start frame.
- Entry does not autoplay.

## Clip Playback Contract

The player always uses the persisted original source video for review. It does
not require a pre-exported clip file.

### Selecting and playing a clip

When a normal clip row is tapped:

1. set it as the selected clip;
2. update selected-row styling and metadata;
3. seek precisely to its source start;
4. start playback;
5. stop at its source end;
6. immediately seek back to source start and remain paused.

It never runs into the next source interval and never autoplays the next clip.

### Scrubbing

- The slider domain is the selected clip's source range.
- The displayed endpoints are absolute source timestamps.
- Begin dragging by pausing playback.
- Clamp every seek to the selected source range.
- If playback was active before dragging, resume after release.
- If playback was paused before dragging, remain paused after release.

### Replaying

Because end handling rewinds to source start, the next play action starts the
same clip from its beginning.

### Watch original

`Watch original` starts full source playback at `00:00` without a clip boundary.
Closing original-video playback restores the previously selected clip and its
previous paused position.

## Multi-Select, Download, Stitch, and Delete

### Multi-select mode

- `Select` enters multi-select mode.
- Clip row taps toggle selection and do not trigger playback.
- `Select all` selects all effective clips.
- `Deselect all` clears all selected clips.
- `Cancel` clears temporary selection and restores the clip and playback
  position that existed before entering multi-select.

The middle node-shaped action is stitch, not share.

### Download

- A normal selected clip can be exported independently.
- In multi-select, each selected range is exported as a separate video.
- Save each successful output to Photos.
- After all selected outputs save successfully, show one `Saved to Photos`
  confirmation.
- Download and stitch use the same blocking progress HUD and support cancel.

### Stitch

- Enable stitch only when at least two clips are selected.
- With zero or one selected clip, keep the stitch action visible but disabled.
- Sort selected clips by source start time regardless of selection order.
- Export all selected ranges into one continuous video.
- Save the stitched video to Photos.
- Show `Saved to Photos` once.
- Delete the App's stitched temporary output after the Photos save succeeds.

### Delete

Deleting one or more clips:

- removes those clips from the effective Session result;
- deletes their thumbnails and cached per-clip exports;
- preserves the original source video and all other clips;
- recomputes Your clips duration, active duration, dead duration, review
  reduction, and the active/dead timeline;
- does not rerun Core ML analysis.

If the currently previewed clip is deleted, select the next remaining clip. If
there is no next clip, select the previous remaining clip. The replacement is
paused at its source start and does not autoplay.

Deleting the final effective clip does not navigate away from Clips. Keep the
page visible with zero effective clips and switch the video area to the empty
resource state:

- use the black preview area and clapperboard icon from the approved unselected
  design state;
- show `No clips available`;
- hide playback, progress, and time controls;
- leave the original source and detected-hit records intact.

## Error Handling

Zero hits is handled only as the successful empty case above.

Actual failures include an unreadable or corrupt video, missing audio track,
invalid duration, Core ML load or execution failure, insufficient disk space,
export failure, and Photos save failure.

- Analysis failures remain on Upload and use a system Alert with `Retry` and
  `Cancel`.
- Download or stitch failures remain on Clips, preserve the current selection,
  dismiss the progress HUD, and use a system Alert.
- User-initiated export cancellation removes temporary output and displays no
  failure Alert.
- Retry starts from the most recent valid stage checkpoint when compatible;
  otherwise it restarts analysis safely.

## Visual Scope

- The Upload page continues using the already confirmed 375 x 812 baseline,
  safe-area, navigation, session card, progress ring, stats cards, and five-stage
  card requirements.
- The Clips page follows the Lanhu `视频分析Clips` design and its multi-select
  state designs.
- The Summary segment remains visible but disabled.
- The page uses existing Mavio colors, typography, and imported design assets.
- Exact Lanhu annotations map to iOS points without visual reinterpretation.
- The app hides its tab bar while Upload, Clips, or playback overlays are shown.

## Verification Strategy

### Package tests

- overlapping hit ranges collapse to one highest-confidence event;
- non-overlapping events remain separate;
- zero hits returns a successful empty analysis result;
- all five equal stages publish in order and total progress is monotonic;
- audio cancellation stops reading;
- stage checkpoint resume does not repeat completed stages;
- one range exports only that range;
- multiple unsorted ranges export in source order;
- cancellation and failures leave no partial output.

### App tests

- rational media times round-trip without precision loss;
- different users cannot read or mutate each other's Sessions;
- a stale auth generation cannot commit a result;
- logout checkpoints work and the same user can resume;
- account deletion removes that user's local data;
- debug identity is unavailable outside `DEBUG` or without an explicit value;
- player row tap seeks to start and autoplays;
- end boundary pauses and rewinds to start;
- scrubbing is clamped and preserves pre-drag playback state;
- original-video playback restores prior clip state;
- multi-select cancel restores prior state;
- delete recomputes Clips aggregates;
- download exports independent files;
- stitch exports one chronological file.

### Integration verification

- A synthetic video with no detectable hits proves the 100% / 0 / 0 path.
- A representative real tennis video proves Core ML detection, deduplication,
  clip planning, thumbnails, bounded playback, download, and stitching.
- Simulator screenshots verify Upload and Clips layout and state transitions.
- A real iPhone verifies Photos permissions, iCloud-backed import, background
  checkpoint behavior, and saving output to Photos.

## Acceptance Criteria

The feature is complete when:

1. the app builds against the vendored package without an absolute local path;
2. every visible analysis value derives from real pipeline work;
3. progress uses five equal real-work stages and is monotonic;
4. zero hits completes successfully at 100% and does not navigate;
5. non-empty analysis enters Clips with Clip 01 selected and paused;
6. clip row taps play exactly the source range and rewind at its end;
7. downloads create independent videos and stitch creates one ordered video;
8. deleting clips preserves the source and recomputes aggregates;
9. Session data is isolated by stable backend user ID;
10. logout, backgrounding, cancellation, and account changes cannot commit
    stale or cross-user results;
11. package tests, app tests, simulator build, and real-device verification pass;
12. the Summary segment is visible but cannot be activated.
