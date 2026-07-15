# iOS Credits Page Design

**Status:** Awaiting written-spec approval

## Purpose

Implement the Lanhu Credits page as an isolated SwiftUI feature based on the
committed codex/ui-design-tokens baseline. Home and Profile must open the same
page. This batch uses deterministic design mock data, including cursor
pagination, and deliberately postpones all real backend wiring until the
broader page-adjustment work is complete.

The work remains isolated on branch codex/credits-page in
.worktrees/credits-page. It must not copy, overwrite, stash, or depend on the
uncommitted state of the existing codex/ui-design-tokens worktree.

## Design Sources and Authority

### Lanhu

- Project: Volosophy
- Design name: 点击积分
- Design ID: 6ee4d596-fd6a-4577-bb36-df7027c61379
- Canvas: 750 x 1624px, representing 375 x 812pt at @2x
- URL:
  https://lanhuapp.com/web/#/item/project/detailDetach?pid=08b10451-dcea-49e4-8a02-60fec2c17ffc&image_id=6ee4d596-fd6a-4577-bb36-df7027c61379&tid=695062fd-1bdd-421f-a8bb-2815691ed410&project_id=08b10451-dcea-49e4-8a02-60fec2c17ffc&fromEditor=true&type=image

Lanhu returned text/shape annotations and 1x/2x/3x slices, but no DDS schema.
The annotations and bitmap are authoritative for visible geometry. The
user-confirmed values in this document override conflicting OCR, inferred
bitmap values, or existing implementation defaults.

### Pagination reference

The bottom-loading behavior is adapted from the supplied
BxRefreshableScrollView source. Only its bottom-pagination semantics are
retained:

- detect when the content-end footer begins to enter the viewport;
- expose one centered activity indicator while the next page loads;
- suppress another trigger until the footer has left and re-entered.

Its 80pt threshold belongs only to pull-to-refresh and is not a bottom
pagination threshold. This feature does not import, fork, edit, or add a
dependency on the DerivedData checkout. It does not add pull-to-refresh.

### API reference

The future network contract was verified from the authenticated Scalar
documentation:

- endpoint: GET /users/me/credits;
- ordering: newest first;
- last: optional UUID query containing the previous page's final record ID;
- limit: optional integer, default 50 and maximum 200;
- response: a bare array with no next_cursor, has_more, or total fields;
- each record requires id, delta, reason, balance_after, and created_at;
- created_at is RFC 3339;
- the first request without last advances the returned records' read progress;
- later cursor requests do not advance read progress.

The future top balance remains authoritative from GET /users/me and its
credit_balance field. It must not be inferred from a history row's
balance_after.

No documentation credential, token, cookie, or other secret may be written to
the repository.

## Scope

### Included

- a complete Credits page matching the approved 375 x 812pt design;
- fixed custom navigation and one vertically scrolling body;
- navigation from the Home and Profile Credits entry areas;
- tab-bar hiding and restoration for either entry path;
- an observable Credits Feature Model with complete initial and pagination
  state;
- an app-local, reusable bottom-paginated ScrollView;
- deterministic API-shaped mock balance and 55 mock history records;
- cursor pagination with a fixed page size of 50;
- date grouping, cross-page section merging, ID de-duplication, failure
  re-arming, and cancellation;
- exact Credits-only Lanhu assets without changing shared consumers;
- focused model, pagination, route, copy, metric, and asset tests;
- simulator build and focused app-test verification.

### Excluded

- MavioNetwork source, endpoint, model, or gitlink changes;
- real backend calls or a real Credits network adapter;
- synchronization of Home's existing 82 and Profile's existing 8512;
- pull-to-refresh, caching, analytics, or background refresh;
- initial loading chrome, skeletons, initial error copy, retry buttons, or
  toast messages;
- a visible pagination error or end-of-list message;
- credit redemption, invitation, check-in, benefit-row, or history-row
  interactions;
- visual pressed states and haptics;
- changes to login or registration navigation;
- a landscape-specific redesign;
- Dynamic Type and VoiceOver-specific work;
- automated screenshot or golden-image acceptance.

The only visible loading UI in this batch is the approved bottom spinner while
a later history page is in flight.

## Architecture

### CreditsView

CreditsView owns presentation only:

- the fixed navigation surface;
- the approved summary and benefits layout;
- date-section and history-row rendering;
- composition with PaginatedScrollView;
- forwarding initial-load, load-more, cancellation, and back events.

It does not decide cursors, page completion, de-duplication, request
concurrency, date grouping, or retry eligibility.

### PaginatedScrollView

PaginatedScrollView is an app-local reusable SwiftUI component. Its public
inputs are limited to:

- whether another page is allowed;
- whether the next page is loading;
- a load-more action;
- caller-provided content.

It owns the normal vertical ScrollView, hidden indicator, content-end geometry
marker, entry/exit latch, and approved pagination footer. It knows nothing
about Credits records, UUID cursors, API DTOs, page size, or failures.

### CreditsFeatureModel

CreditsFeatureModel is @MainActor and @Observable. It owns:

- the public balance;
- the ordered raw history records;
- the ordered display sections derived from those records;
- initial-load phase;
- pagination phase;
- current cursor and fixed page size;
- seen record IDs;
- in-flight task identity and cancellation;
- the approved calendar, locale, and reference date.

The View receives read-only state and invokes model intents. In-flight task
handles and request identities are observation-ignored.

### CreditsDataSource

CreditsDataSource is the sole future data seam and exposes two async
operations:

    func fetchBalance() async throws -> Int64
    func fetchHistory(last: UUID?, limit: Int) async throws
        -> [CreditsHistoryRecord]

This batch implements only CreditsDesignMockDataSource. The Credits feature
does not import MavioNetwork. A future real adapter can independently map
UserView.credit_balance and CreditChangeView into these operations without
changing CreditsView or PaginatedScrollView.

No repository layer, service container, generalized loading framework, or
global feature store is introduced.

## Feature Model

### Value types

CreditsHistoryRecord preserves the future API structure:

- id: UUID;
- delta: Int64;
- reason: String;
- balanceAfter: Int64;
- createdAt: Date.

CreditsHistorySection contains:

- a stable calendar-day identity;
- a display title;
- ordered CreditsHistoryRecord values.

The five Credits benefits are immutable visual content in their approved
order. They remain visible in every data state and are not supplied by the
history API seam.

### Initial public state

Before data arrives:

- balance is 0;
- all five benefits are visible;
- History title is visible;
- history records and sections are empty;
- pagination cannot trigger;
- no loading, empty, failure, or retry UI is visible.

Each navigation push creates a fresh CreditsFeatureModel. Returning releases
its data and scroll position. Entering again from either tab starts again from
the initial state. Home and Profile do not share a Credits model or cache.

### Initial load state machine

The internal initial phase is one of idle, loading, loaded, or failed.

1. The page's first task event transitions idle to loading exactly once.
2. The model concurrently requests the mock balance and the first page using
   last=nil and limit=50.
3. Both values must succeed before either is published.
4. Success atomically publishes the balance and first page.
5. Failure keeps 0 and the empty history, records internal failure, and
   exposes no error or retry action.
6. Cancellation keeps 0 and the empty history.
7. A duplicate initial-load request while loading or after completion is
   ignored.
8. A cancelled or stale task identity cannot publish later.

The mock operations are asynchronous but contain no artificial delay. The
initial phase therefore may complete before a visible frame, which is
intentional.

### Initial-page completion

After the first page succeeds:

- 0 through 49 records means pagination is exhausted;
- exactly 50 records means the page remains eligible for pagination;
- the cursor is the raw response's final record ID;
- empty history continues to render only the History title;
- no footer is shown until a later page is actually loading.

### Later-page state machine

The pagination phase distinguishes unavailable, ready, loading, failed, and
exhausted states.

1. A content-end entry event can load only when the initial phase is loaded,
   pagination is ready or failed, another page is allowed, and no page task is
   running.
2. The request uses last=currentCursor and limit=50.
3. Another entry event for the same visible cycle or while loading is ignored.
4. Success de-duplicates records by ID, keeping the first occurrence and its
   position.
5. Unique older records append to the existing array in response order.
6. The next cursor is the raw response's final record ID, including when that
   final item was already seen.
7. Records on the same calendar day merge into one existing trailing date
   section, including across a page boundary.
8. A response of 0 through 49 items transitions to exhausted.
9. A response of exactly 50 items returns to ready.
10. If a full response cannot advance the cursor, the model silently exhausts
    pagination to prevent an infinite request loop.
11. Success does not scroll, animate insertion, reorder earlier records, or
    change the top balance.
12. Failure preserves all visible data and the failed cursor. It shows no
    error UI and does not immediately retry.
13. The component must observe the content-end marker leave the viewport and
    enter again before it emits the next retry event.
14. A retry uses the same failed cursor.

### Cancellation

The custom back button explicitly cancels the current initial or pagination
task before it dismisses the destination. An interactive edge-swipe or an
external navigation-path removal cancels from the destination's disappearance
or model teardown lifecycle instead, because those system-driven pops cannot
guarantee a pre-pop callback. Cancellation is silent in both paths. Task
identity guards ensure that a late completion cannot mutate a released or
newly created model even if lifecycle cancellation occurs after the pop has
started.

## Date and Display Mapping

- Group records with the device's current calendar and time zone.
- Compare a record day to the model's injected reference date.
- The matching day title is Today.
- Every other title uses fixed English en_US_POSIX format MMM d, such as
  Jun 29.
- Preserve API response ordering rather than performing a second sort.
- Preserve response order for equal timestamps.
- The Mock reference day is local noon on 2026-06-30 in the model's injected
  calendar and time zone so the design remains stable in every time zone.
- Construct every Mock timestamp from local date components in that same
  calendar and time zone; do not use one fixed UTC instant.
- Use local 12:00 for Daily check-in and local 11:00 for Friend joined on each
  two-row day so Daily check-in is deterministically newer without risking a
  date shift at time-zone boundaries.
- A future real data source switches the reference date to the actual current
  date while retaining the device time zone.

The API does not define a reason enum. This batch therefore uses only two
display-ready mock values:

- Daily check-in, mapped to the dedicated Credits check-in icon;
- Friend joined with your code, mapped to the dedicated Credits friend icon.

The real server reason-code mapping is explicitly deferred. No unknown-reason
fallback is invented in this batch.

Delta formatting is:

- positive: a leading plus sign, for example +10;
- negative: a leading hyphen-minus, for example -10;
- zero: 0;
- no thousands separators;
- one color for every sign: rgba(203,255,61,1);
- Sansation Bold 14pt with a 20pt line height.

balanceAfter remains part of the record and is internally consistent in Mock
data, but it does not drive the visible balance.

## Deterministic Mock Data

### Balance and benefits

- loaded balance: 8512;
- initial balance: 0;
- all five benefits are visible before and after loading.

Benefits, in order:

1. AI Coach analysis - coming soon
2. Social-ready highlight reels - coming soon
3. Extra cloud storage - coming soon
4. Redeem for Volosophy swag
5. Early access to the Volos ball machine

AI is uppercase. No OCR-derived Al spelling is allowed.

### History

The Mock contains 55 stable, API-shaped records with deterministic UUIDs,
timestamps, reasons, deltas, and balanceAfter values.

- Today, based on 2026-06-30:
  - Daily check-in, +10
- Jun 29:
  - Daily check-in, +10
  - Friend joined with your code, +100
- Jun 28:
  - Daily check-in, +10
  - Friend joined with your code, +100
- Jun 27 through Jun 3:
  - Daily check-in, +10
  - Friend joined with your code, +100

Within each two-row date, Daily check-in is newer and appears first. The first
page contains 50 records and ends at Jun 5's Daily check-in. The second page
contains five records and begins at Jun 5's Friend joined record, proving that
cross-page records merge back into the same Jun 5 section. The second page's
short count exhausts pagination.

balanceAfter values are calculated backwards from loaded balance 8512 using
the ordered deltas:

- the newest record has balanceAfter=8512;
- for every older record at index i, its balanceAfter equals the immediately
  newer record's balanceAfter minus the immediately newer record's delta.

They are not arbitrary placeholders.

## Navigation and Entry Hit Areas

### Home

- Add a Credits destination to the existing Home navigation flow.
- The existing visible value remains 82.
- Visible group: 14pt sparkle, 4pt gap, existing Sansation Regular 14pt value.
- The clickable rectangle is 22pt high and vertically centered on the visible
  group.
- Its horizontal bounds extend 10pt beyond each side of the visible group.
- Visual right inset remains 24pt and the existing 50pt header remains
  unchanged.

### Profile

- Give the Profile NavigationStack its own Credits route/path.
- The existing visible value remains 8512.
- Only the right sparkle, balance, and disclosure group is clickable.
- Visible group: 16pt sparkle, 4pt gap, Sansation Bold 24pt natural-width
  balance, 4pt gap, 14pt disclosure.
- The clickable rectangle is 44pt high and vertically centered on the group.
- Its horizontal bounds extend 10pt beyond each side of the visible group.
- The left Credits title, information icon, blank card area, invite code, copy
  button, and explanatory copy do not navigate.

### Destination behavior

- Both entry points construct the same CreditsView with a fresh Mock-backed
  model.
- Navigation uses standard NavigationStack push and pop.
- The system interactive edge-swipe back behavior remains available.
- There is no custom transition.
- Opening Credits does not change the selected tab.
- The custom tab bar is hidden whenever the selected Home or Profile path is
  non-empty and is restored after pop.
- The system navigation bar remains hidden because Credits draws its approved
  navigation surface.

## Visual Specification

### Coordinate system and responsive rules

- Fidelity baseline: portrait 375 x 812pt.
- Horizontal screen width is W.
- The navigation divider's bottom edge is the vertical zero for body offsets.
- The navigation remains fixed; the entire body below it scrolls as one unit.
- Other widths keep the same 24pt horizontal margins with no maximum width.
- Device safe-area differences move the page anchor but do not change internal
  vertical geometry.
- Short screens scroll. Tall screens preserve the top geometry.
- Landscape uses the same margins and scroll rules without a special layout.
- Scroll indicators are hidden and normal vertical bounce remains enabled.
- There is no pull-to-refresh.
- The body and bottom safe area use rgba(12,12,16,1).
- Letter spacing is zero for every text style on the page.

Responsive horizontal positions:

- primary content x=24, width=W-48;
- balance sparkle x=24;
- balance text x=46;
- card x=24, width=W-48;
- card heading and benefit icons x=40;
- benefit text x=64;
- history icons x=24;
- history labels x=48;
- history deltas have right edge W-24.

Baseline body top positions relative to the divider bottom:

- Your Credits: +16;
- balance row: +43;
- explanation: +95;
- benefit card: +143;
- History: +367;
- Today: +403;
- Today row: +435;
- Jun 29: +479;
- Jun 29 rows: +511 and +543;
- Jun 28: +587;
- Jun 28 rows: +619 and +651;
- final baseline row frame ends at +671.

### Navigation surface

- The top safe area and navigation content use rgba(18,18,24,0.90).
- Navigation content height below the top safe area is 54pt.
- Title is Credits, absolutely centered across the screen.
- Title uses Inter Regular 20pt, white, with the existing main-page intrinsic
  line height.
- There is no right-side item.
- Existing global back asset: 20 x 20pt, no tint.
- Back icon visual leading edge: 24pt.
- Back hit area: 44 x 44pt, vertically centered.
- Divider: full width, 1pt, white at 5% opacity.
- No blur, shadow, or additional overlay.
- Status bar content is light.

### Credits summary

- Horizontal inset: 24pt.
- Your Credits: Inter Medium 12pt, 15pt line height, rgba(114,114,133,1).
- The gap from the label frame bottom to the balance row is 12pt.
- Balance row height: 40pt.
- Credits-specific sparkle: 16 x 16pt.
- Sparkle-to-value gap: 6pt.
- Sparkle and value are vertically centered in the 40pt row.
- Loaded value: 8512; initial value: 0.
- Value: Sansation Bold 36pt, 40pt line height,
  rgba(203,255,61,1), natural width.
- The gap from the balance row to the explanation is 12pt.
- Explanation: Inter Regular 12pt, 16pt line height,
  rgba(114,114,133,1), total height 32pt.
- Explanation uses this explicit line break:

    Earn credits by checking in daily and inviting friends.
    Spend them on premium features as they roll out.

- The second sentence always occupies its own line.
- The gap from the explanation to the card is 16pt.
- Letter spacing is zero.

### Benefit card

- Outer frame: x=24, width=W-48, height=208pt.
- Outer radius: 12pt.
- The outer bounds are a structural gradient underlay:
  - color 0: white at 5%;
  - color 1: white at 0%;
  - locations: 0 and 1;
  - start point: 0.5, 0;
  - end point: 1, 1.
- The gradient underlay is clipped to the 12pt outer radius.
- Inner fill frame: x=1, y=1, width=outer width minus 2,
  height=206pt.
- Inner radius: 11pt.
- The inner fill is clipped to the 11pt inner radius.
- Inner fill uses the exact normalized source value
  rgba(0.07,0.07,0.09,0.90). Do not replace it with a rounded integer-color
  approximation.
- Card title: What credits unlock.
- Title x inset: 16pt; top inset: 12pt.
- Title: Inter SemiBold 14pt, 20pt line height,
  rgba(114,114,133,1).
- Title-to-first-row gap: 16pt.
- Each benefit row is 16pt high.
- Benefit-row gap is 16pt.
- Benefit icon: 16 x 16pt, x inset 16pt.
- Icon-to-copy gap: 8pt.
- Copy: Inter Regular 13pt, 16pt line height, white, one line.
- Final row frame ends with a 16pt bottom inset.
- Icons retain embedded colors with no tint or additional opacity.
- The card has no shadow.

### History

- History is 16pt below the benefit card.
- History: x=24, Inter SemiBold 16pt, 20pt line height, white.
- First date is 16pt below the History frame.
- Date: Inter Medium 12pt, 20pt line height,
  rgba(114,114,133,1).
- First row is 12pt below its date frame.
- Each row frame is 20pt high.
- Same-date row gap: 12pt.
- The next date frame begins 24pt after the prior date's final row.
- Icon: 16 x 16pt at x=24, vertically centered in the 20pt row.
- Label x=48, Inter Regular 14pt, 20pt line height, white.
- Delta right edge=W-24, Sansation Bold 14pt, 20pt line height,
  rgba(203,255,61,1).
- There are no row separators, row backgrounds, click actions, pressed
  visuals, or haptics.
- Initial or truly empty history shows only the History heading.
- All text is single-line except the explicit two-line explanation.
- Letter spacing is zero.
- No minimumScaleFactor, custom compression, or truncation behavior is added.
  The approved Mock values fit at 375pt.

### Paginated ScrollView and footer

- PaginatedScrollView is a normal vertical ScrollView under the fixed
  navigation divider.
- A zero-height, fully transparent geometry marker sits at the exact end of
  History content and adds no layout space.
- Load more fires when the marker crosses into the viewport from below.
- There is no positive or negative prefetch distance.
- One visible-entry cycle emits at most one event.
- Failure requires the marker to leave and cross in again.
- While a later page loads, a full-width 30pt footer appears immediately after
  the final 20pt history row with no external gap.
- Footer internal top and bottom padding are 5pt each.
- Spinner: system circular medium indicator, 20 x 20pt,
  horizontally centered in the page.
- Spinner color: rgba(114,114,133,1).
- Footer background is transparent and exposes the body background.
- Footer has no copy, divider, border, radius, shadow, mask, or overlay.
- Idle, initial loading, failure, empty, and exhausted states use a zero-height
  footer.
- There is no No more data message.
- Footer insertion/removal and row insertion use no explicit transition,
  fade, or animation. The system spinner keeps only its native rotation.
- Successful append preserves the user's scroll position and does not
  auto-scroll.
- Outside the temporary 30pt loading footer, body bottom padding is 0pt.

## Asset Contract

Replace these six Credits-dedicated image sets with the current exact Lanhu
1x/2x/3x slices:

- icon_credit_unlock_ai_coach;
- icon_credit_unlock_highlight_reels;
- icon_credit_unlock_cloud_storage;
- icon_credit_unlock_swag_box;
- icon_credit_unlock_volos_machine;
- icon_credit_history_check_in.

Add two Credits-only image sets from the current exact Lanhu slices:

- icon_credit_balance_sparkles, the dedicated 16pt balance sparkle;
- icon_credit_history_friend_joined, the dedicated 16pt friend-history icon.

Add corresponding Credits-specific MavioUI asset-name constants named
creditBalanceSparkles and creditHistoryFriendJoined.

Do not replace or alter shared sparkle, gift, Profile, Sign-up, or other
consumers. Keep the existing global icon_nav_back unchanged. Every Credits
slice renders at its natural approved size with no tint or added opacity. No
remote Lanhu URL may remain in production source.

## Interaction and System Behavior

- Benefit and history rows are static.
- There are no custom pressed visuals or haptics anywhere on Credits.
- Status bar and home indicator remain system-owned.
- No custom bottom safe-area view is drawn.
- Outstanding tasks cancel silently on back.
- The system edge-swipe back gesture remains available.
- Dynamic Type and VoiceOver labels are explicitly outside this batch.

## Verification

### Feature Model tests

Tests must prove:

- initial balance 0, all five benefits, and empty history;
- one initial request despite duplicate task events;
- initial requests use last=nil and limit=50;
- balance and first history page publish atomically;
- one-side failure retains 0 and empty history;
- initial cancellation and stale completion cannot publish;
- 0, 49, and 50 record first-page completion behavior;
- later requests use the prior raw final ID and limit=50;
- one in-flight request per cursor/visible cycle;
- ID de-duplication keeps first-seen order;
- raw last ID becomes the next cursor;
- an unadvanced full-page cursor stops pagination;
- 0, 49, and 50 record later-page completion behavior;
- Jun 5 records merge into one section across the page boundary;
- later-page failure preserves records and permits only a re-armed retry;
- cancellation on back cannot append;
- successful append does not modify the top balance;
- delta formatting for positive, negative, and zero;
- fixed-English Today and MMM d date formatting;
- all 55 Mock records, deterministic IDs, order, copy, deltas, and
  balanceAfter consistency.

### Pagination component tests

Tests must prove:

- no pull-to-refresh surface exists;
- a marker crossing from below emits once;
- a continuously visible marker does not emit twice;
- leaving and re-entering re-arms the event;
- canLoadMore and isLoadingMore gates are honored;
- footer height is 30pt only while loading and 0pt otherwise;
- spinner and footer visual constants match this specification.

### UI, routing, and assets

Automated checks must cover:

- all approved navigation, summary, card, History, footer, entry-hit-area, and
  typography constants;
- all Credits assets load from the app bundle;
- shared asset names remain unchanged;
- initial and loaded CreditsView hosting;
- Home and Profile Credits routes;
- Home's 22pt and Profile's 44pt hit-area metrics;
- the tab bar hides for either non-empty selected path and restores after pop;
- the app builds for the available iOS Simulator;
- focused app tests pass.

No automated screenshot or pixel-diff acceptance is required. The user owns
final visual acceptance on an actually run app.

## Worktree and Integration Contract

- Base at worktree creation:
  ed75991914994bb87c6b99b6d096253712c46b90.
- Implementation branch: codex/credits-page.
- Implementation worktree:
  /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/credits-page.
- Packages/MavioNetwork remains at its existing gitlink and is not modified.
- Commit only Credits-related source, assets, tests, and tracked design/plan
  documentation.
- Before integration, re-check
  /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens.
- If the target worktree remains dirty, do not merge, stash, overwrite, or
  commit its unrelated changes. Preserve the clean Credits commits and report
  the exact integration blocker.
- If the target is clean, merge codex/credits-page into
  codex/ui-design-tokens and rerun the focused tests and simulator build there.

## Acceptance Criteria

- Home and Profile open the same Credits page only from the approved hit
  areas.
- Back returns to the originating tab and restores its tab bar.
- The fixed navigation and 375 x 812pt body match every approved coordinate,
  color, font, line height, radius, asset, copy, and responsive rule.
- Initial state shows 0, all benefits, and an empty History with no visible
  loading or error chrome.
- Loaded Mock state shows balance 8512 and the approved first five records.
- Scrolling reaches a cursor-paginated 50-record first page, uses the approved
  footer, appends five older records, merges Jun 5 correctly, and then silently
  exhausts.
- Pagination failure, retry re-arming, de-duplication, and cancellation behave
  exactly as specified.
- No real network work, refresh behavior, cache, end message, or unrelated
  refactor is introduced.
- Automated model, component, route, asset, hosting, test, and build checks
  pass.
- The user completes final visual acceptance before integration is considered
  finished.
