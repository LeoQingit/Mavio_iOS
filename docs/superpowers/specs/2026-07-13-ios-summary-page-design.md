# iOS Summary Page Design

**Status:** Approved on 2026-07-13

## Purpose

Enable the existing `Summary` segment in the iOS Clips experience and present
an exact, user-confirmed summary of the current remaining clips. The Summary
must use real persisted analysis data, update after clip deletion, preserve the
existing Clips state, and introduce no mock values or inferred visual values.

## Design Source

- Lanhu project: `Volosophy`
- Design name: `Summary`
- Design ID: `1857beb5-ed67-4520-82c5-801add090bb4`
- Design bitmap: `750 x 2088px`, representing a `375 x 1044pt` canvas
- Lanhu slice result: one exported `20 x 20pt` back-arrow slice, semantically
  identical to the existing `icon_nav_back`
- User-provided Summary assets:
  - `/Users/leoqin/Downloads/Frame_slices/`: Review the clips icon,
    `18 x 18pt`, complete 1x/2x/3x set
  - `/Users/leoqin/Downloads/Frame_slices-2/`: peak-intensity icon,
    `14 x 14pt`, complete 1x/2x/3x set

Lanhu's DDS schema for this design is unavailable. Text, shape, color, and
position annotations returned by Lanhu were used only where complete. Every
container, interaction, calculation rule, and otherwise missing value below
was explicitly confirmed by the user. Screenshot estimation is not an
implementation authority.

## Scope

This batch includes:

- enabling the existing Clips/Summary segmented control;
- fixed-parent navigation with two state-preserving child pages;
- crossfade page switching without horizontal paging gestures;
- the complete vertically scrolling Summary UI;
- real summary aggregation from current remaining clips;
- interval-union, shot de-duplication, minute-bucket, and peak calculations;
- Summary asset import;
- unit, build, simulator, and real-device verification.

This batch excludes:

- Android Summary implementation;
- new backend or network work;
- new shared toast, HUD, or Alert visuals;
- VoiceOver-specific copy or navigation semantics;
- changes to existing Clips visual parameters beyond enabling page switching
  and adding the confirmed shared navigation-bottom divider.

## Page Container and Switching

- `Clips` and `Summary` are two independent child pages under the existing
  fixed navigation bar.
- The navigation bar, back button, segmented-control frame, labels, colors,
  sizes, positions, and selected-segment geometry remain exactly as confirmed
  in `2026-07-10-ios-clips-ui-confirmation.md`, except for the new shared
  navigation-bottom divider below.
- Add one fixed 1pt divider to the navigation bottom. It spans the screen width,
  uses `rgba(255,255,255,0.05)`, and appears above both Clips and Summary.
- The selected segment continues to slide horizontally by 98pt using
  `.easeInOut(duration: 0.20)`. Label color changes use the same animation.
- Tapping either segment switches the content page. Tapping the already
  selected segment does nothing and does not reset page state or scroll.
- Content pages remain spatially fixed and crossfade using
  `.easeInOut(duration: 0.20)`. They never translate horizontally.
- Horizontal swipe-to-switch is disabled. The earlier half-visible-page
  threshold behavior is removed.
- Each page preserves its own vertical scroll offset and internal state.
- Switching from Clips to Summary pauses current video playback while
  preserving clip selection and playback position. Returning to Clips does
  not resume automatically.
- `Review the clips` performs the same page switch as tapping `Clips` and
  preserves the prior Clips scroll position and selected-clip state.
- The Summary page owns an independent vertical ScrollView. Its indicator is
  hidden and normal vertical bounce remains enabled.
- The fixed navigation bar does not scroll. Summary content begins below it.
- The page background is `rgba(12, 12, 16, 1)` and covers the full screen and
  safe areas. No additional section background is introduced.
- Existing back-button and interactive-pop behavior remain unchanged.
- While the Clips feature is interaction-locked or presenting a blocking
  overlay, the segmented control cannot switch pages.

## Shared Summary Card Surface

The four statistic cards, Active ratio card, and Activity timeline card use
the same outer surface:

- corner radius: 12pt;
- fill: `rgba(21, 23, 29, 1)`;
- inside border: 1pt;
- border gradient colors:
  `rgba(255, 255, 255, 0.05)` to `rgba(255, 255, 255, 0)`;
- border gradient locations: 0 and 1;
- border gradient start point: `(0.5, 0)`;
- border gradient end point: `(1, 1)`;
- no shadow or blur;
- inner fill is inset by 1pt and clipped to the outer rounded shape so it does
  not cover the border.

## Session Summary Heading

- Copy: `Session summary`
- Leading screen inset: 24pt
- Top distance from the bottom edge of the 1pt navigation divider: 16pt
- Font: Inter Semi Bold, 14pt
- Exact line height: 17pt
- Color: `rgba(255, 255, 255, 1)`
- Letter spacing: 0
- Distance from heading bottom to statistic cards: 16pt

## Statistic Cards

### Grid geometry

- Two responsive equal-width columns.
- Screen leading and trailing insets: 24pt.
- Horizontal column gap: 13pt.
- Fixed card height: 102pt.
- Vertical row gap: 12pt.
- Width formula: `(availableScreenWidth - 48pt - 13pt) / 2`.

### Internal geometry and typography

- Leading content inset: 12pt.
- Top label inset: 12pt.
- Label-to-value gap: 6pt.
- Value-to-description gap: 6pt.
- Label: Inter Semi Bold 12pt, exact 15pt line height,
  `rgba(114, 114, 133, 1)`.
- Main value: Sansation Bold 32pt, exact 36pt line height,
  `rgba(255, 255, 255, 1)`.
- Description: Inter Regular 12pt, exact 15pt line height,
  `rgba(255, 255, 255, 1)`.
- Letter spacing: 0.
- Main values and descriptions stay on one line, scale uniformly to a minimum
  factor of 0.7 when required, then truncate at the tail.

### Content and calculation

1. `TOTAL SHOTS`
   - Main value: count of unique remaining-clip member hit IDs that resolve to
     Session hits.
   - Description: `1 shot found` or `<N> shots found`.
2. `SESSION LENGTH`
   - Main value: original-video duration.
   - Description: `full video`.
3. `CLIPS FOUND`
   - Main value: current remaining clip count.
   - Description: `1 active segment` or `<N> active segments`.
4. `LONGEST CLIP`
   - Longest means greatest precise source-range duration.
   - A duration tie chooses the lowest `displayOrder`.
   - Main value: unique member-hit count for that clip.
   - Description: `1 shot • <duration>` or `<N> shots • <duration>`.
   - With no clips, show main value `0` and `shots • 0:00`.

Session-length and longest-clip duration formatting floors to whole seconds,
uses `m:ss` below one hour, and `h:mm:ss` at or above one hour.

## Active Ratio Card

### Outer geometry

- Top distance from the statistic grid: 12pt.
- Screen leading and trailing insets: 24pt.
- Responsive width.
- Fixed height: 386pt.
- Shared Summary card surface.

### Heading

- Copy: `Active ratio`
- Leading and top card insets: 12pt
- Inter Regular 14pt, exact 17pt line height
- `rgba(255, 255, 255, 1)`

### Ratio ring

- Fixed outer visual bounds: `132 x 132pt`.
- Position relative to card: leading 25pt, top 53pt.
- Stroke width: 17pt.
- Stroke-centerline diameter: 115pt.
- Track, gradient stops, six-o'clock start, clockwise direction, round line
  caps, and endpoint behavior reuse the current Upload analysis ring.
- Gradient sequence:
  `rgba(216,255,61,1)` to `rgba(30,255,0,1)` to
  `rgba(216,255,61,1)`.
- White endpoint dot: 8pt diameter, centered on the stroke centerline, leaving
  an equal 4.5pt gap to the track's inner and outer edges.
- Hide the dot at exactly 0% and 100%; show it only for `(0, 100)`.
- Active ratio is the union duration of remaining clip ranges divided by the
  original duration, clamped to 0...1 and rounded to the nearest integer
  percent.
- A zero-duration original produces 0%.

### Ratio center copy

- Number: Sansation Bold 32pt, exact 36pt line height, white.
- Percent symbol: Inter Regular 12pt, exact 17pt line height,
  `rgba(114,114,133,1)`.
- Number and symbol use dynamic widths, align at their bottoms, have a 2pt
  gap, and are horizontally centered as one group.
- `ACTIVE PLAY`: Inter Regular 9pt, exact 11pt line height,
  `rgba(114,114,133,1)`, 2pt below the number row, horizontally centered.
- The complete center-copy group is centered within the ring.

### Duration legend

- Two fixed-position legend groups begin 177pt from the card leading edge.
- First group top: 76pt from card top.
- Text-block vertical gap: 16pt.
- Color swatches: `12 x 12pt`, 3pt radius.
- Swatch-to-text gap: 8pt.
- Active swatch: `rgba(203,255,61,1)`.
- Dead-time swatch: `rgba(38,42,53,1)`.
- Value: Sansation Bold 16pt, exact 18pt line height, white.
- Description: 4pt below value, Inter Regular 11pt, exact 13pt line height,
  `rgba(114,114,133,1)`.
- Values stay on one line, scale to 0.7, then tail-truncate.
- Active play is precise remaining-range union duration.
- Waiting/dead time is `max(originalDuration - activeDuration, 0)`.
- Compact duration floors seconds. Below one hour it uses `Xm Ys`; at or above
  one hour it uses `Xh Ym Zs`. Units are separated by one space. Zero is
  `0m 0s`.

### Review reduction

- Row leading inset: 12pt; top position: 217pt.
- `Review time cut by `: Inter Regular 14pt, exact 17pt line height, white.
- Dynamic percentage: 4pt after the prefix, Inter Semi Bold 14pt, exact 17pt
  line height, `rgba(203,255,61,1)`.
- Displayed reduction is exactly `100 - displayedActiveRatio` when original
  duration is positive; a zero-duration original produces 0%.
- Description top position: 244pt; leading inset: 12pt.
- Copy: `Watch <activeMinutes> of clips instead of the <originalMinutes> full video.`
- Inter Regular 12pt, exact 15pt line height.
- Dynamic duration substrings are white; all other copy is
  `rgba(114,114,133,1)`.
- Both minute values round to the nearest whole minute and always use `Xm`,
  including values at or above 60 minutes.
- The description is one line, scales to 0.7, then tail-truncates.

### Active-duration progress track

- Leading and trailing card insets: 12pt.
- Top position: 275pt.
- Fixed height: 9pt.
- Track and fill radius: 4pt.
- Track: `rgba(38,42,53,1)`.
- Fill: `rgba(203,255,61,1)`.
- Fill fraction equals the precise active ratio before display rounding.
- The time label is 6pt below the track, Inter Regular 10pt, exact 12pt line
  height, `rgba(114,114,133,1)`.
- Label format floors to whole seconds and uses `m:ss` / `h:mm:ss`.
- The label center follows the fill endpoint but clamps so the complete label
  remains inside the track's leading and trailing bounds.

### Review button

- Leading and trailing card insets: 12pt.
- Fixed height: 56pt.
- Top gap from the time-label bottom: 16pt.
- Bottom card inset: 12pt.
- Radius: 12pt.
- Solid 1pt inside border: `rgba(255,255,255,0.05)`.
- Fill inset by 1pt: `rgba(18,18,24,0.90)`.
- No gradient, shadow, or blur.
- Local `icon_summary_review_clips`: `18 x 18pt`.
- Icon-to-title gap: 8pt.
- `Review the clips`: Inter Regular 15pt, exact 20pt line height, white.
- Icon and title are centered as one group.
- The complete button is interactive and remains enabled with zero clips.

## Activity Timeline Card

### Outer geometry and headings

- Top gap from Active ratio card: 12pt.
- Screen leading and trailing insets: 24pt.
- Responsive width.
- Fixed height: 233pt.
- Shared Summary card surface.
- Bottom distance to the bottom safe-area top when fully scrolled: 12pt.
- `Activity timeline`: leading and top insets 12pt, Inter Regular 14pt,
  exact 17pt line height, white.
- `SHOTS PER MINUTE`: trailing inset 12pt, top inset 15pt, right-aligned,
  Inter Regular 11pt, exact 13pt line height,
  `rgba(114,114,133,1)`.

### Minute buckets

- Every original-video minute is one bucket. A final partial minute is a
  distinct bucket.
- A hit is included only when its ID belongs to at least one remaining clip.
  Hit IDs are de-duplicated.
- A hit is assigned using its time-range midpoint. An exact minute-boundary
  midpoint belongs to the following bucket.
- Bar order is chronological.
- The chart is fixed-width and never scrolls horizontally.
- Chart leading and trailing insets: 12pt.
- With two or more buckets, the first bar's leading edge and final bar's
  trailing edge align with the chart bounds; all inter-bar gaps are equal.
  Bar width and gap preserve a `5:6` ratio until bar width reaches its `12pt`
  maximum, after which the remaining width is distributed into the gaps. A
  single bar is `12pt` or narrower and centered. Sub-1pt widths are allowed
  and there is no minimum width.
- Baseline: 201pt from card top.
- Maximum available bar height: 128pt.
- The maximum bucket maps to 128pt; every other nonzero bucket scales linearly.
  A zero bucket has 0pt height and no minimum visible height.
- Bar radius: half the rendered bar width, producing a capsule.
- Normal bar: `rgba(98,117,72,1)`.
- Peak bar: `rgba(203,255,61,1)`.
- If peaks tie, only the chronologically earliest peak is highlighted.
- The chart is display-only with no tap, drag, tooltip, or selection behavior.

### Peak summary

- Hidden completely when every bucket is zero.
- Leading inset: 12pt; top inset: 40pt.
- Range copy: `min X-Y`, always integer minutes, including `min 60-61` and
  final partial buckets such as `min 58-59`.
- Range style: Inter Regular 11pt, exact 13pt line height,
  `rgba(114,114,133,1)`.
- Count gap: 4pt.
- Count style: Sansation Bold 12pt, exact 13pt line height, white.
- Count copy: `1 shot` or `<N> shots`.
- Range and count are baseline aligned.
- Badge gap after count: 12pt.
- Badge height: 18pt; radius: 14pt;
  background `rgba(216,255,61,0.10)`.
- Badge leading padding: 5pt.
- Local `icon_summary_peak_intensity`: `14 x 14pt`.
- Icon-to-label gap: 3pt.
- Badge trailing padding: 5pt.
- `PEAK INTENSITY`: Inter Regular 9pt, exact 11pt line height,
  `rgba(203,255,61,1)`.
- Dynamic single-line content scales to 0.7, then tail-truncates.

### Axis labels

- Leading label: `0:00`, left-aligned.
- Center label: 50% of original duration, centered on the chart.
- Trailing label: original duration, right-aligned.
- These three labels are fixed chart anchors and do not change with bucket
  count or bar width.
- Labels are 12pt above the card bottom, Inter Regular 10pt, exact 12pt line
  height, `rgba(114,114,133,1)`.
- Label widths are content-driven and do not change chart geometry.
- Duration values floor before formatting.
- Below one minute use `<N> sec`; below one hour use `<N> min`; at or above one
  hour use `<H>h <M>m`. Values and units have one space where shown.
- Dynamic labels stay on one line, scale to 0.7, then tail-truncate.

## Recalculation and Empty Results

- Summary is a projection of the current persisted Session, not a snapshot of
  initial analysis output.
- Every successful single or bulk clip deletion updates Summary when it next
  renders, including progressive partial bulk deletion.
- Remaining clip ranges are unioned before active-duration calculation;
  overlap is never double-counted.
- Remaining member hit IDs are unioned before shot calculation; duplicate IDs
  are never double-counted.
- Hits not referenced by a remaining clip do not contribute to total shots or
  the timeline.
- With no remaining clips:
  - total shots: 0;
  - clips found: 0;
  - longest clip: `0` and `shots • 0:00`;
  - active ratio: 0%;
  - active duration: `0m 0s`;
  - dead time: complete original duration;
  - review reduction: 100% for a positive original duration, otherwise 0%;
  - timeline bars: all zero;
  - peak summary and badge: hidden;
  - Review the clips remains enabled.
- Summary values, ring, track, and bars update immediately without internal
  number, drawing, or height animations. Only the approved page crossfade and
  selected-segment slide animate.

## Asset Names

- Add `icon_summary_review_clips.imageset` from
  `/Users/leoqin/Downloads/Frame_slices/`.
- Add `icon_summary_peak_intensity.imageset` from
  `/Users/leoqin/Downloads/Frame_slices-2/`.
- Register `iconSummaryReviewClips` and `iconSummaryPeakIntensity` in
  `MavioUI.Assets`.
- Preserve the supplied 1x/2x/3x files without resampling or tinting.
- Reuse existing `icon_nav_back`; do not import the duplicate Lanhu back slice.

## Architecture

### Summary snapshot

A pure `SummarySnapshot` projection owns all aggregation and chart semantics.
It consumes one `AnalysisSession` and produces display-neutral values:

- unique remaining hit count;
- current clip count;
- longest clip and its unique hit count;
- unioned active duration and derived dead duration;
- displayed active and review percentages;
- minute buckets and optional earliest peak;
- raw source and clip durations for formatting.

This projection must not mutate `AnalysisSession`. It exists outside SwiftUI
so interval, boundary, deletion, zero-data, and formatting cases can be unit
tested deterministically.

### View composition

- `ClipsView` owns the selected `ClipsSection` and fixed navigation.
- `ClipsSegmentedControl` becomes interactive through an explicit selection
  callback while retaining its existing geometry and animation.
- The existing Clips content and new Summary ScrollView remain mounted in a
  ZStack. Opacity and hit testing reflect the selected section.
- `SummaryView` receives the current `AnalysisSession` value and a
  `reviewClips` callback. It computes or receives a pure snapshot and contains
  no persistence or playback ownership.
- Existing `ClipsFeatureModel`, coordinator, player, deletion, and export
  ownership remain unchanged except for the explicit pause performed during a
  section switch.

## Verification

- Unit-test interval union, overlapping clips, hit de-duplication, longest
  ties, minute boundaries, partial final minutes, earliest peak ties, zero
  clips, zero duration, percentage complements, and every formatter.
- Unit-test fixed chart layout math for one, design-scale, and high bucket
  counts, including sub-1pt bars.
- Build the iOS app without changing the user's signing configuration.
- Verify on a 375pt-wide simulator and at least one narrower/wider portrait
  size that cards remain responsive, single-line copy follows its scaling
  rule, and no overlap occurs.
- Verify segment slide and content crossfade use 0.20-second ease-in-out,
  preserve both scroll offsets, and expose no horizontal paging gesture.
- Verify switching to Summary pauses playback without losing position.
- Verify progressive clip deletion changes Summary values and a final deletion
  produces the confirmed zero state.
- Install and run on the already configured physical device after simulator
  verification.
