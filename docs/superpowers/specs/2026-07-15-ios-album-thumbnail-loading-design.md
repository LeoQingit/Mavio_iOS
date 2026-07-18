# iOS Album Thumbnail Loading and Stable Cell Design

**Status:** Approved design; implementation pending

**Date:** 2026-07-15

## Context

The custom Album page currently fetches every authorized video, then immediately
starts one thumbnail request and one availability request for every asset. Each
thumbnail uses `highQualityFormat`, so the grid can remain black while PhotoKit
prepares final-quality images. The implementation creates `PHCachingImageManager`
but does not maintain a rolling preheat window.

The current Cell also lets an Aspect Fill thumbnail participate in `ZStack`
layout before applying the square frame. Selection, cloud, and duration overlays
can therefore be aligned against content influenced by the thumbnail instead of
an invariant square Cell.

Finally, provisional Session creation requires a current `UserCore` identity,
while the temporary login and registration screens do not establish one. Debug
builds need a deterministic temporary identity until real authentication owns
that responsibility.

This specification refines the Album behavior in
`2026-07-14-ios-photo-picker-analysis-scheduling-feedback-design.md`. Existing
Album copy, metrics, ordering, permission behavior, Session scheduling, and
Upload behavior remain in force unless explicitly replaced below.

## Goals

- Render Album metadata immediately without starting thumbnail work for the
  complete library.
- Let each mounted Cell load and cancel its own thumbnail independently.
- Replace black placeholders as soon as PhotoKit supplies a usable preview,
  then replace the preview with the final thumbnail in place.
- Preheat only a rolling window around the visible grid.
- Keep thumbnail memory bounded while making recently visited rows immediately
  reusable.
- Anchor selection, cloud, and duration overlays to a fixed square Cell rather
  than thumbnail content.
- Provide a deterministic, Debug-only user identity when no identity exists.
- Preserve the existing rule that source acquisition and full video download
  begin only after navigation to Upload.

## Non-Goals

- Do not change Album navigation, permission copy, video ordering, selection
  semantics, duration formatting, or button geometry.
- Do not add an Upload spinner, intermediate screen, toast, or new Alert.
- Do not change analysis scheduling, source preparation, retry behavior, or
  persistence formats.
- Do not add album switching, video preview, images, or Live Photos.
- Do not inject an authentication token or make Debug identity satisfy network
  authentication.
- Do not add a Release fallback identity.
- Do not solve unrelated submission or persistence failures that occur after a
  valid identity has been established.

## Architecture

### Composition and lifecycle ownership

`VideoPickerView` creates one production `PhotoLibraryVideoService` and one
production `AlbumThumbnailLoader` when it creates its `@State`
`AlbumPickerModel`. The model strongly owns both dependencies for the complete
Album-page lifetime and exposes those same instances to every
`AlbumVideoCell`. No Cell, refresh, or submission path creates a second loader.

`AlbumPickerModel` is the single coordinator for thumbnail lifecycle state:

- it owns the active Cell registration tokens;
- it owns the current grid metrics and normalized target pixel size;
- it derives the visible index range and sends viewport snapshots to the
  loader;
- it compares old and refreshed asset identifier sets and sends removed IDs to
  `invalidate`;
- it uses the current normalized target size with the same loader when
  submission asks for `bestAvailableData`;
- it clears viewport state and calls `reset()` when the Album page ends.

An `AlbumVideoCell` owns only its display state, direct thumbnail subscription,
availability task, and a stable per-mount registration token. Appear and
disappear events carry that token to the model. The model stores registrations
by token, making duplicate events idempotent and preventing a late disappear
from an old Cell instance from unregistering a replacement Cell.

The grid reports `cellPointSide`, viewport height, column count, and SwiftUI's
`displayScale` whenever geometry changes. The model normalizes these values to
the target size defined below before updating Cells or preheat. A submission
that occurs before any valid grid metric exists is allowed to pass `nil`
thumbnail data; after the grid is mounted, submission always queries the key
used by the current Cell layout.

### Album thumbnail loader module

Add an `AlbumThumbnailLoader` module at the PhotoKit seam. It owns an injected
PhotoKit adapter and all thumbnail loading policy behind one interface:

- the production adapter containing the thumbnail-specific
  `PHCachingImageManager`;
- one active PhotoKit request per `(localIdentifier, targetPixelSize)` key;
- progressive preview and final delivery;
- request cancellation and stale-result rejection;
- in-process cost-bounded caching;
- rolling PhotoKit preheat updates;
- invalidation after photo-library changes;
- the best currently available thumbnail data for Session-card persistence.

Callers must not know PhotoKit request IDs, degraded-result flags, cache keys,
or callback ordering rules.

Conceptually, the interface produces these values:

```swift
enum AlbumThumbnailQuality: Sendable, Equatable {
    case preview
    case final
}

struct AlbumThumbnailUpdate: Sendable, Equatable {
    let data: Data
    let quality: AlbumThumbnailQuality
}

struct AlbumThumbnailViewport: Sendable, Equatable {
    let orderedIdentifiers: [String]
    let visibleRange: Range<Int>
    let itemsPerViewport: Int
    let targetPixelSize: CGSize
}

protocol AlbumThumbnailLoading: Sendable {
    func updates(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> AsyncStream<AlbumThumbnailUpdate>

    func updatePreheat(_ viewport: AlbumThumbnailViewport?) async
    func bestAvailableData(
        for identifier: String,
        targetPixelSize: CGSize
    ) async -> Data?
    func invalidate(_ identifiers: Set<String>) async
    func handleMemoryWarning() async
    func reset() async
}
```

The loader itself is tested through a second, internal injection seam. A
production `PhotoKitAlbumThumbnailAdapter` and deterministic fake both conform
to the conceptual interface below:

```swift
struct AlbumThumbnailPhotoKitResult: Sendable, Equatable {
    let data: Data?
    let isDegraded: Bool
    let isCancelled: Bool
    let hasError: Bool
}

protocol AlbumThumbnailPhotoKitAdapting: Sendable {
    func requestImage(
        identifier: String,
        targetPixelSize: CGSize,
        result: @escaping @Sendable (AlbumThumbnailPhotoKitResult) -> Void
    ) async -> Int32?

    func cancelImageRequest(_ requestID: Int32) async
    func startCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async
    func stopCachingImages(
        identifiers: [String],
        targetPixelSize: CGSize
    ) async
    func stopCachingImagesForAllAssets() async
}
```

The production adapter performs identifier-to-`PHAsset` lookup, applies the
fixed request configuration in this specification, converts callback images to
JPEG data, and forwards PhotoKit flags without deciding preview/final state.
The loader owns that state machine, deduplication, subscriber fan-out,
cancellation, token validation, cache, and range-delta behavior. The fake
adapter can therefore drive degraded/final/error callbacks and record
request/cancel/start/stop calls without bypassing loader policy.

The `AsyncStream` interface has these guarantees:

- zero or more updates may arrive;
- preview may arrive before final;
- final is terminal;
- cancelling one subscriber terminates only that subscriber's delivery;
- the final subscriber's termination cancels its direct PhotoKit request;
- every update belongs to the exact requested key;
- cached final data may be delivered immediately;
- cached preview data may be delivered immediately while final work continues.

### Photo library video module

`PhotoLibraryVideoService` continues to own:

- Photos authorization;
- complete video metadata enumeration;
- stable sorting;
- photo-library change observation;
- network-disabled local/cloud availability probes;
- selected source transfer.

It no longer owns the Album grid's thumbnail lifecycle. Metadata fetch remains
an all-library operation because `PHAsset` metadata is required to build the
ordered grid, but metadata completion must not trigger all-library image work.

### Album picker model

`AlbumPickerModel` continues to own:

- ordered `PhotoLibraryVideo` values;
- selected identifier;
- permission and Settings-return state;
- photo-library change handling;
- one-shot submission gating.

It must stop creating and retaining a thumbnail task for every asset. Thumbnail
display state lives in mounted Cells and the bounded loader cache. The model may
not delegate viewport coordination to Cells or the loader: it is the sole owner
of the active registration map and current viewport snapshot. It must not grow
an unbounded thumbnail dictionary as the user scrolls.

Every successful metadata refresh computes `removedIDs = oldIDs - newIDs` and
awaits `thumbnailLoader.invalidate(removedIDs)` before publishing the refreshed
grid. Losing Photos authorization performs a full loader reset. A replaceable,
generation-checked viewport update task serializes geometry and Cell
registration changes so an older async update cannot overwrite the newest
viewport or resurrect a cleared preheat range.

Availability work is mounted-Cell-only and deliberately excluded from the
preheat window. It starts at low priority after that Cell's thumbnail work has
been requested and is cancelled when the Cell disappears or changes identity.
Availability is Cell-local rather than retained in
`AlbumPickerModel.availability`. This keeps AV-asset probes and stored results
bounded by mounted Cells without delaying covers.

### Album video Cell

Extract the grid item into a dedicated `AlbumVideoCell`. Each mounted Cell:

1. derives an exact request key from `video.id` and the target pixel size;
2. starts its independent thumbnail stream/task;
3. applies preview updates immediately;
4. replaces preview with final without animation;
5. cancels its interest when SwiftUI removes or reidentifies the Cell;
6. rejects any update whose key no longer matches the Cell;
7. reports its stable registration token to the model for rolling preheat;
8. starts its low-priority availability probe after thumbnail loading is
   scheduled and cancels it on disappearance or identity change.

Cell-local image state and the loader cache replace the existing all-library
`AlbumPickerModel.thumbnails` ownership. Submission obtains the selected asset's
best cached data from the loader. Final data wins over preview; preview is valid
when final data is unavailable; no data remains a valid black Session-card
fallback under the existing specification.

## Thumbnail State Machine

Each request key follows this state machine:

```text
idle -> preview -> final
  |         |
  |         +-> failed (retain preview)
  +------------> failed (retain black placeholder)

idle/preview -> cancelled (terminal for this subscriber)
```

Rules:

- PhotoKit `opportunistic` degraded output is a preview, not a failure.
- A non-degraded usable output is final.
- A degraded callback must never complete the underlying multi-result request.
- Preview is displayed on the next main-actor update without waiting for other
  Cells or for final output.
- Final replaces preview without opacity, scale, translation, or layout
  animation.
- Failure after preview keeps preview visible.
- Failure without any output keeps the solid black placeholder.
- Cancellation is normal lifecycle behavior and produces no visible error.
- A late callback after cancellation, Cell reuse, asset deletion, target-size
  change, or request replacement is ignored by exact token/key matching.

## Request and Cache Policy

### Direct requests

- Direct requests are started only by mounted Cells.
- The loader deduplicates simultaneous requests for the same identifier and
  target pixel size and fans updates out to interested Cells.
- Removing one subscriber does not cancel shared work while another subscriber
  remains.
- Removing the final subscriber always cancels the direct PhotoKit request.
  PhotoKit preheating is independent and may remain active for the key while it
  belongs to the rolling preheat range.
- Full-library task creation is forbidden.

Every direct and preheat request uses the same PhotoKit configuration:

- asynchronous delivery;
- `deliveryMode = .opportunistic`;
- `resizeMode = .fast`;
- `version = .current`;
- `isNetworkAccessAllowed = true`;
- `.aspectFill` content mode;
- the exact pixel target derived below.

`PHImageResultIsDegradedKey == true` identifies a preview. A usable
non-degraded image identifies the terminal final result. A cancellation flag,
PhotoKit error, or non-degraded callback without a usable image terminates the
request while preserving any preview already delivered. Encoding retains the
existing JPEG quality of `0.9`; unlike the current implementation, this work is
performed only for mounted direct requests, not for the complete library.

Each stream continuation installs an `onTermination` handler that unregisters
its subscriber. The loader serializes subscriber mutation and PhotoKit callback
handling, and validates a per-request token before emitting any update. This is
the cancellation and reuse boundary; cancelling a Cell task must not depend on
PhotoKit suppressing already queued callbacks.

### Target size

The request target is derived from layout rather than hard-coded:

```text
targetPixelSide = ceil(cellPointSide * displayScale)
targetPixelSize = targetPixelSide x targetPixelSide
```

The same exact target size, Aspect Fill content mode, and request options must be
used for direct requests and PhotoKit preheating so preheated results are
reusable.

### Rolling preheat

The model derives the minimum and maximum mounted indices from its registration
map. It reports that `visibleRange`, the complete ordered identifier list,
target size, and
`itemsPerViewport = columnCount * ceil(viewportHeight / cellSide)` through
`AlbumThumbnailViewport`. The loader expands the reported range by exactly one
`itemsPerViewport` before and after, clamps it to the ordered list, compares it
with its previous expanded range, and applies only the resulting delta.

Passing `nil` means that the Album grid is no longer active: it stops the
current preheat range and clears the loader's stored viewport. An empty grid
also reports `nil`; it never constructs an invalid or empty `Range<Int>`.

The loader:

- calls `startCachingImages` for identifiers entering the expanded range;
- calls `stopCachingImages` for identifiers leaving the expanded range;
- does not represent preheat as one Swift `Task` per asset;
- resets preheat when target size changes;
- removes deleted or deauthorized assets immediately;
- calls `stopCachingImagesForAllAssets` when the Album page is destroyed or on
  an explicit full reset.

SwiftUI may mount a small number of near-screen Cells as part of lazy layout.
Those Cells are treated as visible interest; correctness must not depend on an
exact fixed count of mounted views.

### In-process cache

The loader maintains a 48 MiB cost-bounded cache keyed by identifier and target
size. It stores the encoded payload delivered to Cells, reports that payload's
byte count as cache cost, and retains final over preview. Eviction is allowed at
any time and must never affect correctness.

On memory warning:

- clear the in-process cache;
- call `stopCachingImagesForAllAssets` and clear the stored preheat range;
- preserve currently rendered Cell-local images;
- allow mounted Cells to re-request as needed;
- rebuild only the current rolling range on the next viewport report.

Production forwards `UIApplication.didReceiveMemoryWarningNotification` to
`handleMemoryWarning()`, and tests invoke the same method directly. `reset()` is
the stronger full-lifecycle operation: it cancels direct work, stops all
preheating, finishes subscribers, and clears all cached state.

Photo-library deletion or loss of Limited authorization invalidates the removed
identifier across direct work, preheat, and in-process cache.

## iCloud Behavior

- Thumbnail requests allow network access so an iCloud-only asset can obtain a
  small grid representation.
- Before Upload, the application calls only `requestImage` with the normalized
  thumbnail target for cover loading. It does not call `requestAVAsset`,
  `requestPlayerItem`, `writeAssetData`, or `PHAssetResourceManager` from the
  thumbnail path. PhotoKit controls its own internal network implementation, so
  the application does not claim to measure or constrain undocumented daemon
  behavior beyond this API boundary.
- Availability probes remain network-disabled and show the cloud marker only
  when PhotoKit positively reports that the video source requires network.
- Thumbnail failure leaves black plus the independently resolved overlays.
- Selecting a cloud-backed video still does not start full source transfer.
- Full video acquisition remains owned by the Upload-page preparation flow.

## Stable Square Cell Layout

The fixed square Cell is the only layout authority:

```text
fixed side x side Cell
|- solid black background
|- fixed side x side Aspect Fill thumbnail, internally clipped
|- top-leading cloud overlay
|- top-trailing selection overlay
`- bottom-trailing duration overlay
```

The implementation must establish the fixed square before adding image content.
The thumbnail receives the same explicit square frame and is clipped inside it.
It must not determine the `ZStack` or overlay dimensions.

Overlay rules:

- selection frame remains 24 x 24pt;
- selection top inset remains 6pt;
- selection trailing inset remains 6pt;
- cloud frame and insets retain the existing confirmed values;
- duration geometry retains the existing confirmed values;
- every overlay aligns through the Cell container, preferably using explicit
  container overlays, not an infinite frame influenced by image layout;
- the entire square, including overlays, remains the Button hit target.

For any Cell side `side`, the selection center is invariant:

```text
x = side - 6 - 12
y = 6 + 12
```

This coordinate is identical for black placeholders, portrait thumbnails,
landscape thumbnails, previews, and final thumbnails.

Selection transfer animates only old/new indicator opacity with the existing
0.20-second ease-in-out curve. Thumbnail updates disable animation. Remove the
page-wide implicit selection animation so it cannot animate grid/image/overlay
layout; apply the button's opacity transition and the indicator transition at
their own views.

## Debug-Only Temporary Identity

The fallback user identifier is exactly:

```text
mavio-debug-user
```

At the beginning of the `MainTabView` lifecycle task and before coordinator
reload:

1. compile the behavior only under `#if DEBUG`;
2. read `UserCore.currentIdentity()`;
3. preserve any existing identity without replacement;
4. otherwise trim `MAVIO_DEBUG_USER_ID`;
5. use its non-empty value when supplied;
6. use `mavio-debug-user` when missing or blank;
7. update `UserCore` before calling `coordinator.reload()`.

The existing `MavioApp` duplicate injection is removed. `MainTabView` is the
single injection seam because it directly owns coordinator startup and Session
navigation. Repeated installation of the same user remains idempotent through
`UserCore.update(user:)` and must not advance the user generation.

The fallback provides only `User(id:)`. It does not create a token, authorize
network requests, bypass Release authentication, or overwrite an identity
created by a real Debug authentication flow.

The complete bootstrap type and every fallback call site remain inside
`#if DEBUG`. No code compiled into the Release configuration, and no produced
Release binary, may contain or reference `MAVIO_DEBUG_USER_ID` or
`mavio-debug-user`. The repository source may contain those literals only
inside the guarded Debug bootstrap and its Debug tests.

## Error Handling

- Thumbnail cancellation is silent and expected.
- Preview followed by terminal failure preserves preview.
- Terminal failure without output preserves black.
- Availability failure resolves to unknown and hides the cloud marker.
- Thumbnail and availability failure never disable selection.
- Asset deletion cancels work and clears selection when the deleted identifier
  is selected, preserving the existing action-button behavior.
- Debug identity removes the known `missingUser` failure from the temporary
  local flow.
- No new submission Alert, toast, or spinner is added in this scope.
- Other provisional-Session persistence failures retain existing behavior and
  require a separate error-presentation decision.

## Testing Strategy

### Loader tests

Use a deterministic fake PhotoKit adapter to verify:

- zero direct requests before a Cell subscriber exists;
- one direct request per deduplicated key;
- preview delivery before final;
- final replacement;
- terminal failure with and without preview;
- subscriber cancellation and final-subscriber request cancellation;
- exact rejection of stale callbacks;
- cached preview/final immediate delivery;
- final preference over preview for Session-card data;
- preheat start/stop deltas;
- target-size changes reset incompatible preheat/cache entries;
- asset invalidation clears direct work, preheat, and cache;
- memory reset preserves correctness.

### Model and Cell tests

Verify:

- a 300-video metadata load does not create 300 thumbnail or availability
  requests;
- only mounted Cells create direct thumbnail interest;
- Cell destruction cancels interest;
- duplicate registration events are idempotent, and a stale disappear token
  cannot remove a replacement Cell;
- only the newest generation-checked viewport update reaches stable loader
  state after rapid appear/disappear or geometry changes;
- asset removal calls `invalidate` on the shared loader before the refreshed
  grid is published;
- Album teardown clears registrations and resets the shared loader;
- availability begins only for mounted assets, at low priority, and after
  thumbnail scheduling;
- Cell destruction or identity change cancels availability work;
- preview appears independently of other Cells;
- Cell reuse cannot display another asset's late result;
- thumbnail failure leaves selection and duration usable;
- submission obtains final data, then preview, then nil in that order of
  preference using the shared loader and current normalized target size.

### Layout tests

Render `AlbumVideoCell` with black, portrait, and landscape image fixtures and
verify:

- output width and height both equal `side`;
- the selection frame is exactly 24 x 24pt;
- top and trailing insets are exactly 6pt;
- selection frame is identical across fixtures and preview/final replacement;
- thumbnail replacement does not change the Cell's measured frame;
- the complete square remains the hit target.

Tests must exercise the rendered Cell or a shared layout primitive used directly
by the rendered Cell. Merely checking metric constants is insufficient because
the existing regression passed constant-only tests.

### Debug identity tests

Verify:

- missing environment produces `mavio-debug-user` in Debug;
- blank environment produces `mavio-debug-user` in Debug;
- a trimmed explicit value overrides the fallback;
- an existing `UserCore` identity is never overwritten;
- identity installation completes before coordinator reload and Session
  creation;
- repeated installation is generation-idempotent;
- Release builds successfully without the bootstrap surface;
- code compiled for Release and produced Release binaries contain neither the
  environment key nor the fallback identifier.

## Acceptance Criteria

### Automated

- Loading metadata for 300 videos starts zero all-library thumbnail loops.
- Direct PhotoKit requests are bounded by mounted Cell interest rather than
  total library size.
- Every first usable PhotoKit preview is committed independently without waiting
  for another Cell or for final quality.
- Preview/final/cancel/stale-result tests are deterministic.
- Cache and preheat work remains bounded and is invalidated correctly.
- Selection geometry is invariant across image aspect ratios and thumbnail
  states.
- Debug identity tests pass, and Release artifact scans find no fallback identity
  content.

### Real-device verification

- Opening a large library loads only the first viewport and its rolling preheat
  neighborhood.
- Covers appear independently instead of completing as a full-library batch.
- Fast scrolling produces no wrong images, image flashback, overlay movement, or
  continuously growing memory.
- Preview-to-final replacement does not move the selection, cloud, or duration
  overlays.
- iCloud-only videos may load small thumbnails but do not begin full video
  acquisition through any application source-transfer API before Upload.
- A Debug build with no Scheme environment variables can select a video, create
  a provisional Session, and navigate to Upload.
- Release continues to require a real identity.

## Expected File Impact

- Modify `Mavio/Features/Analysis/PhotoLibraryVideoService.swift` to remove the
  grid thumbnail lifecycle from the existing module while preserving metadata,
  availability, and source operations.
- Create a focused Album thumbnail loader file under
  `Mavio/Features/Analysis/`.
- Modify `Mavio/Features/Analysis/AlbumPickerModel.swift` to remove all-library
  thumbnail/availability ownership, own the shared loader dependency, and act
  as the sole visibility/preheat coordinator.
- Modify `Mavio/Features/Analysis/VideoPickerView.swift` and create
  `Mavio/Features/Analysis/AlbumVideoCell.swift` for the dedicated square Cell.
- Modify `Mavio/Features/Analysis/DebugUserBootstrap.swift`,
  `Mavio/App/MainTabView.swift`, and `Mavio/App/MavioApp.swift` for the single
  Debug identity seam.
- Extend `MavioTests/AlbumPickerModelTests.swift` and add focused loader/Cell
  tests rather than expanding constant-only `MavioUITests` coverage.
