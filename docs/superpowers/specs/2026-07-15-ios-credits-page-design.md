# iOS Credits Page Design

**Status:** Awaiting written-spec confirmation

## Purpose

Implement the Lanhu Credits page as a visual-only SwiftUI feature on top of
`codex/ui-design-tokens`. Both existing Credits entry points must open the same
page, while the page continues to use design mock data until the broader UI
work is complete and backend integration is scheduled separately.

The work is isolated on `codex/credits-page` in
`.worktrees/credits-page`. It must not copy, overwrite, or depend on the
uncommitted state of the existing `codex/ui-design-tokens` worktree.

## Design Source and Authority

- Lanhu project: `Volosophy`
- Design name: `点击积分`
- Design ID: `6ee4d596-fd6a-4577-bb36-df7027c61379`
- Design URL:
  `https://lanhuapp.com/web/#/item/project/detailDetach?pid=08b10451-dcea-49e4-8a02-60fec2c17ffc&image_id=6ee4d596-fd6a-4577-bb36-df7027c61379&tid=695062fd-1bdd-421f-a8bb-2815691ed410&project_id=08b10451-dcea-49e4-8a02-60fec2c17ffc&fromEditor=true&type=image`
- Design bitmap: `750 x 1624px`, representing a `375 x 812pt` canvas at
  `@2x`.
- Lanhu returned 90 text/shape annotations on a `187.5 x 406` half-scale
  canvas. Values used below are the exact annotations multiplied by two.
- The DDS schema was unavailable. The bitmap is therefore a visual reference
  for unannotated surfaces, not authority for inventing hidden behavior.
- User-confirmed navigation consistency overrides the Lanhu navigation-title
  annotation: this main-content page uses the same 20pt navigation title as
  `UploadAnalysisView` and `VideoPickerView`, while retaining the thin divider
  unique to the Credits design.

Existing, committed 1x/2x/3x assets and typography from
`codex/ui-design-tokens` are authoritative implementation inputs. No remote
Lanhu URL may remain in production code.

## Scope

This batch includes:

- a complete, vertically scrollable Credits page matching the Lanhu design;
- navigation from the Home top Credits button and the Profile Credits card;
- restoration of the originating tab after back navigation;
- hiding the custom bottom tab bar while the Credits page is pushed;
- an observable feature model, value models, one async data-provider seam, and
  a design-mock provider;
- deterministic model, route, copy, metric, and asset verification;
- simulator build and focused test verification.

This batch excludes:

- `MavioNetwork` changes, backend calls, DTO mapping, or a network provider;
- synchronizing the existing Home `82` and Profile `8512` entry balances;
- refresh, caching, retry, error messages, loading indicators, skeletons, or
  analytics;
- credit redemption, check-in, invitation, or unlock interactions;
- landscape-specific layout;
- VoiceOver-specific labels and Dynamic Type behavior;
- screenshot/golden-test acceptance;
- changes to the login/registration navigation style.

## Feature Boundary

The feature lives under `Mavio/Features/Credits/` and owns:

- `CreditsView`;
- `CreditsFeatureModel`;
- immutable Credits value models;
- `CreditsDataProviding`;
- `CreditsDesignMockDataProvider`;
- Credits-specific copy and layout metrics.

The feature imports SwiftUI and the existing app design tokens/assets. It does
not import `MavioNetwork`. The provider protocol is the only future data seam;
no repository, service container, generalized loading framework, or network
adapter is introduced in this batch.

## Domain and Data Contract

### Value models

The renderable state is one immutable `CreditsSnapshot` containing:

- an integer balance;
- five ordered `CreditsBenefit` values;
- ordered `CreditsHistorySection` values;
- ordered `CreditsHistoryEntry` values within each section.

Benefit identity is stable and semantic so icon selection does not depend on
array position. History-entry kind distinguishes daily check-in from a friend
joining so the View can select the correct existing icon. Display-ready date
headings and English copy remain mock presentation data for this visual batch;
date parsing and localization are out of scope.

### Initial snapshot

Before async data returns, the public snapshot is fully renderable:

- balance: `0`;
- all five unlock benefits: visible in design order;
- History title: visible;
- history sections: empty.

There is no public or visible `idle`, `loading`, `loaded`, or `failed` state.
The UI must not conditionally show loading or failure chrome.

### Provider seam

`CreditsDataProviding` exposes exactly one async operation:

```swift
func loadCredits() async throws -> CreditsSnapshot
```

`CreditsDesignMockDataProvider` returns the complete design snapshot. It does
not add an arbitrary delay. Tests use controlled providers when they need to
observe the pre-completion state, duplication guard, cancellation, or failure.

### Feature model behavior

`CreditsFeatureModel` is `@MainActor @Observable` and exposes the snapshot as
read-only state.

- A successful load atomically replaces the complete snapshot.
- Failure silently keeps the current snapshot.
- Cancellation silently keeps the current snapshot.
- A second load request while one is in flight is ignored.
- A cancelled or superseded request cannot publish a stale result later.
- In-flight bookkeeping, task handles, and request identity are private and
  observation-ignored. They are not UI state.
- Leaving the page cancels its outstanding load; a newly pushed Credits page
  owns a fresh model.

This preserves a clean future backend seam without adding any network behavior
now.

## Design Mock Snapshot

### Balance and explanation

- balance: `8512`
- explanation:
  `Earn credits by checking in daily and inviting friends. Spend them on premium features as they roll out.`

### Unlock benefits, in order

1. `AI Coach analysis - coming soon`
2. `Social-ready highlight reels - coming soon`
3. `Extra cloud storage - coming soon`
4. `Redeem for Volosophy swag`
5. `Early access to the Volos ball machine`

### History, in order

- `Today`
  - `Daily check-in`, `+10`
- `Jun 29`
  - `Daily check-in`, `+10`
  - `Friend joined with your code`, `+100`
- `Jun 28`
  - `Daily check-in`, `+10`
  - `Friend joined with your code`, `+100`

The unlock rows and history rows are static and non-interactive.

## Navigation and Tab Bar

### Home

- Add `.credits` to `HomeRoute`.
- The existing Home top Credits button pushes `.credits` through the existing
  `HomeAnalysisFlow` path.
- Its displayed fake balance remains `82`.

### Profile

- Introduce a small `ProfileRoute` with `.credits` and bind the Profile
  `NavigationStack` to its own path.
- Make the existing Profile Credits header/card entry tappable without changing
  its current visible layout.
- Its displayed fake balance remains `8512`.

### Shared destination behavior

- Both routes construct the same `CreditsView` with a design-mock provider.
- The destination does not share live balance state with either entry surface.
- The native/custom back action pops only the current stack and returns to the
  originating Home or Profile tab.
- The selected tab never changes as a side effect of opening Credits.
- The custom bottom tab bar is shown only when the selected tab's navigation
  path is empty. It is hidden for Credits from either tab and restored after
  the pop.
- The system navigation bar remains hidden; the Credits page draws its own
  navigation bar.

## Visual Specification

### Canvas and scrolling

- Fidelity baseline: portrait `375 x 812pt`.
- Background: `MavioUI.Colors.background` (`rgba(12,12,16,1)`) across all safe
  areas.
- Navigation remains fixed. All content below its divider is in one vertical
  `ScrollView` with indicators hidden and normal vertical bounce.
- Content uses 24pt screen-leading/trailing insets and a 24pt bottom inset.
- Other portrait iPhones retain the same insets and vertical geometry; widths
  expand responsively and shorter heights scroll.
- Status-bar and home-indicator visuals are system-owned, not recreated.

### Navigation bar

Match the main-content navigation pattern already used by
`UploadAnalysisView` and `VideoPickerView`:

- height: 54pt below the top safe area;
- centered title: `Credits`;
- title: Inter Regular 20pt, white;
- back hit area: `44 x 44pt`;
- existing `icon_nav_back`: `20 x 20pt`;
- back icon visual leading edge: 24pt;
- one full-width 1pt bottom divider in white at 5% opacity;
- no additional shadow or blur.

The divider is intentionally retained even though the compared main-content
navigation bars do not currently draw it.

### Credits summary

Geometry is measured from the navigation divider:

- `Your Credits`: 17pt top gap, Inter Medium 12pt, 15pt line height,
  `MavioUI.Colors.textSecondary`;
- balance row: 12pt below the label, fixed 40pt height;
- `icon_credits_sparkles`: `14 x 14pt`;
- icon-to-balance gap: 8pt;
- balance: Sansation Bold 36pt, 40pt line height,
  `MavioUI.Colors.primary`;
- explanation: 12pt below the balance row, Inter Regular 12pt, 16pt line
  height, secondary text, exactly two design lines at 375pt width;
- unlock card: 16pt below the explanation.

### Unlock card

- width: available screen width minus 48pt;
- fixed baseline height: 208pt;
- corner radius: 12pt;
- fill and subtle top-to-bottom-trailing border match the existing Profile
  card surface: dark 90%-opaque card fill and a 1pt white-to-transparent
  gradient border at 5% maximum opacity;
- internal horizontal inset: 16pt;
- heading top inset: 12pt;
- heading: `What credits unlock`, Inter Semi Bold 14pt, 20pt line height,
  secondary text;
- heading-to-first-row gap: 16pt;
- benefit row height: 16pt;
- benefit-row vertical gap: 16pt;
- icon: existing dedicated unlock asset, `14 x 14pt`;
- icon-to-copy gap: 10pt;
- copy: Inter Regular 13pt, 16pt line height, primary text, one line;
- the five rows remain in the exact mock order.

The card owns a local Credits surface implementation. This batch does not
refactor the private Profile card component or create a global card system.

### History

- `History`: 16pt below the unlock card, Inter Semi Bold 16pt, 20pt line
  height, white;
- first date heading: 16pt below the History heading;
- date heading: Inter Medium 12pt, 20pt line height, secondary text;
- first entry: 12pt below its date heading;
- entries within one date: 12pt vertical gap;
- next date heading: 24pt after the prior section's final entry;
- entry height: 20pt;
- icon: `14 x 14pt`, aligned to the 24pt screen inset;
- icon-to-label gap: 10pt;
- label: Inter Regular 14pt, 20pt line height, white;
- delta: trailing-aligned at the 24pt screen inset, Sansation Bold 14pt,
  20pt line height, primary green;
- daily entry asset: `icon_credit_history_check_in`;
- friend entry asset: `icon_gift_muted`;
- History renders no empty-state copy, placeholder, or row separators when its
  section array is empty.

### Assets

Use these committed asset-catalog names only:

- `icon_nav_back`
- `icon_credits_sparkles`
- `icon_credit_unlock_ai_coach`
- `icon_credit_unlock_highlight_reels`
- `icon_credit_unlock_cloud_storage`
- `icon_credit_unlock_swag_box`
- `icon_credit_unlock_volos_machine`
- `icon_credit_history_check_in`
- `icon_gift_muted`

No asset download or asset-catalog replacement is required.

## Verification

### Model tests

Focused tests must prove:

- the initial snapshot is balance `0`, contains all five benefits in order,
  and has no history sections;
- success performs one complete snapshot replacement;
- failure retains the prior snapshot;
- cancellation retains the prior snapshot and a late result cannot publish;
- simultaneous/duplicate load requests call the provider once;
- the design mock balance, benefit order, history-section order, entry order,
  copy, kinds, and deltas match this specification.

### UI, routing, and assets

Automated checks must cover:

- Credits copy, metrics, and asset-name constants;
- all Credits assets load from the app bundle;
- the Credits view can be hosted with its initial model;
- Home and Profile expose Credits routes;
- the tab-bar visibility rule hides it for a non-empty path on either selected
  tab and restores it for an empty path;
- the app builds for an iOS Simulator;
- focused app tests pass on the available simulator.

No screenshot or pixel-diff test is required. The user owns final visual
acceptance on an actually run app.

## Worktree and Integration Contract

- Base: committed `codex/ui-design-tokens` at worktree creation time
  (`ed75991914994bb87c6b99b6d096253712c46b90`).
- Implementation branch: `codex/credits-page`.
- Implementation worktree:
  `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/credits-page`.
- Do not modify `Packages/MavioNetwork` or its parent gitlink.
- Commit only Credits-related source, tests, and tracked design/plan/issue
  documentation.
- Before integration, re-check the existing
  `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens`
  worktree.
- If that target worktree is dirty, do not merge into it; provide the clean
  Credits commit SHA for later integration.
- If it is clean, merge `codex/credits-page` into `codex/ui-design-tokens` and
  rerun the focused tests and simulator build from the target worktree.

## Acceptance Criteria

- Both existing entry points open one shared Credits page.
- Back returns to the originating tab and restores the bottom tab bar.
- The 375 x 812pt page visually matches the approved Lanhu design, including
  its navigation divider, copy, order, typography, spacing, colors, and icons.
- Initial and loaded snapshots behave exactly as specified without visible
  loading or error states.
- No network work is introduced.
- Automated model, route, asset, hosting, test, and build checks pass.
- The implementation is delivered as clean Credits commits without disturbing
  either pre-existing dirty worktree.
- Final visual acceptance remains with the user.
