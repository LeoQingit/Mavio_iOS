# iOS Summary Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enable the iOS Clips/Summary switcher and build the approved, vertically scrolling Summary page from real current-session data.

**Architecture:** Keep `ClipsView` as the feature owner and lift its fixed navigation above two state-preserving child pages. Put all interval union, hit de-duplication, percentage, longest-clip, minute-bucket, peak, formatting, and chart geometry logic in pure internal types before building SwiftUI views, so deletion and boundary behavior are deterministic and fully unit tested.

**Tech Stack:** Swift 6, SwiftUI, Observation, CoreMedia, XCTest, Xcode asset catalogs, `xcodebuild`, `xcrun simctl`, `xcrun devicectl`.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on branch `codex/ui-design-tokens`.
- Treat `docs/superpowers/specs/2026-07-13-ios-summary-page-design.md` as the complete visual and semantic authority.
- Preserve the user's uncommitted `Mavio.xcodeproj/project.pbxproj`, `Mavio/Info-Debug.plist`, and `tmp/` changes; never stage them.
- Do not change network code, Android code, authentication behavior, shared toast/HUD visuals, or existing Clips geometry beyond the confirmed 1pt navigation divider and page switching.
- Do not introduce third-party dependencies, mock runtime data, horizontal page gestures, or inferred visual constants.
- Keep both child pages mounted, preserve their state, and use only the confirmed `0.20s easeInOut` content crossfade.
- Summary's ring, values, progress fill, and chart update without internal animation.
- Add the supplied images unchanged as 1x/2x/3x assets; do not resample, tint, trace, or substitute SF Symbols.
- Use TDD for every pure calculation and formatter. Commit tests before implementation, then commit each independently reviewable implementation slice.

---

### Task 1: Specify the Summary Projection With Failing Tests

**Files:**
- Create: `MavioTests/ClipsSummarySnapshotTests.swift`
- Test: `MavioTests/ClipsSummarySnapshotTests.swift`

**Interfaces:**
- Consumes: existing `AnalysisSession`, `AnalysisSessionClip`, `AnalysisSessionHit`, `PersistedMediaTime`, and `PersistedMediaTimeRange`.
- Produces test requirements for `ClipsSummarySnapshot.make(session:)`, `ClipsSummarySnapshot.Peak`, and the raw numeric fields implemented in Task 2.

- [x] **Step 1: Add a deterministic Session fixture builder**

Create `MavioTests/ClipsSummarySnapshotTests.swift` with imports and helpers that construct completed Sessions without filesystem or coordinator dependencies:

```swift
import CoreMedia
import XCTest
@testable import Mavio

final class ClipsSummarySnapshotTests: XCTestCase {
    private let timescale: CMTimeScale = 600

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: timescale)
    }

    private func range(_ start: Double, _ duration: Double) -> PersistedMediaTimeRange {
        PersistedMediaTimeRange(CMTimeRange(start: time(start), duration: time(duration)))
    }

    private func hit(id: UUID, start: Double, duration: Double = 0.1) -> AnalysisSessionHit {
        AnalysisSessionHit(
            id: id,
            timeRange: range(start, duration),
            confidence: 1,
            label: "hit"
        )
    }

    private func clip(
        id: UUID = UUID(),
        order: Int,
        start: Double,
        duration: Double,
        hitIDs: [UUID]
    ) -> AnalysisSessionClip {
        AnalysisSessionClip(
            id: id,
            displayOrder: order,
            sourceRange: range(start, duration),
            memberHitIDs: hitIDs,
            thumbnailFileName: "clip-\(order).png",
            cachedExportFileName: nil
        )
    }

    private func session(
        duration: Double,
        hits: [AnalysisSessionHit],
        clips: [AnalysisSessionClip]
    ) -> AnalysisSession {
        AnalysisSession(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
            ownerUserID: "summary-test-user",
            title: "Summary Test Session",
            createdAt: Date(timeIntervalSince1970: 1_000),
            sourceFileName: "source.mov",
            cardThumbnailFileName: nil,
            sourceByteCount: 1,
            sourceModificationDate: Date(timeIntervalSince1970: 1_000),
            originalDuration: PersistedMediaTime(time(duration)),
            analysisOptionsVersion: 1,
            state: .completed,
            stageName: "Complete",
            stageFraction: 1,
            overallFraction: 1,
            detectedHitCount: hits.count,
            detectedClipCount: clips.count,
            hits: hits,
            clips: clips,
            keepRanges: clips.map(\.sourceRange),
            removedRanges: [],
            activeDuration: PersistedMediaTime(.zero),
            deadDuration: PersistedMediaTime(.zero),
            reviewReductionFraction: 0,
            errorMessage: nil,
            selectedClipID: clips.first?.id,
            selectedPlaybackPosition: nil,
            originalMaximumClipOrdinal: clips.map(\.displayOrder).max() ?? 0
        )
    }
}
```

- [x] **Step 2: Add aggregate, overlap, and de-duplication tests**

Add tests proving that only unique hit IDs referenced by remaining clips count, overlapping source ranges are unioned, and displayed percentages complement exactly:

```swift
func testSnapshotUsesRemainingUniqueHitsAndUnionedClipDuration() {
    let a = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
    let b = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
    let orphan = UUID(uuidString: "20000000-0000-0000-0000-000000000003")!
    let input = session(
        duration: 100,
        hits: [hit(id: a, start: 10), hit(id: b, start: 30), hit(id: orphan, start: 80)],
        clips: [
            clip(order: 2, start: 0, duration: 40, hitIDs: [a, b]),
            clip(order: 1, start: 20, duration: 40, hitIDs: [b])
        ]
    )

    let snapshot = ClipsSummarySnapshot.make(session: input)

    XCTAssertEqual(snapshot.totalShots, 2)
    XCTAssertEqual(snapshot.clipCount, 2)
    XCTAssertEqual(snapshot.activeSeconds, 60, accuracy: 0.0001)
    XCTAssertEqual(snapshot.deadSeconds, 40, accuracy: 0.0001)
    XCTAssertEqual(snapshot.activePercent, 60)
    XCTAssertEqual(snapshot.reviewReductionPercent, 40)
}
```

Add a rounding-boundary test with 28.5% active time and assert the displayed pair is `29` and `71`, never `29` and `72`.

- [x] **Step 3: Add longest-clip and empty-state tests**

Add one test with equal-duration clips whose array order differs from `displayOrder`; assert the lower order wins and its unique valid hit count is used. Add one positive-duration zero-clip test asserting:

```swift
XCTAssertEqual(snapshot.totalShots, 0)
XCTAssertEqual(snapshot.clipCount, 0)
XCTAssertEqual(snapshot.longestClipShotCount, 0)
XCTAssertEqual(snapshot.longestClipSeconds, 0)
XCTAssertEqual(snapshot.activePercent, 0)
XCTAssertEqual(snapshot.reviewReductionPercent, 100)
XCTAssertNil(snapshot.peak)
```

Add a zero-duration test asserting both percentages are zero, durations are finite zeroes, and the minute bucket array is empty.

- [x] **Step 4: Add minute-bucket boundary and peak tests**

Use a 130-second source and hits whose midpoints are `0.5`, `59.9`, `60.0`, `119.9`, and `120.0`. Assert three buckets with counts `[2, 2, 1]`, proving exact boundaries enter the following bucket and the final partial minute is retained.

Add a tie test with bucket counts `[2, 2, 0]` and assert:

```swift
XCTAssertEqual(snapshot.peak, .init(bucketIndex: 0, shotCount: 2))
```

- [x] **Step 5: Run focused tests and verify RED**

Run:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /tmp/MavioSummaryTDD \
  test \
  -only-testing:MavioTests/ClipsSummarySnapshotTests \
  CODE_SIGNING_ALLOWED=NO
```

Expected: compilation fails because `ClipsSummarySnapshot` does not exist.

- [x] **Step 6: Commit the failing projection tests**

```bash
git add MavioTests/ClipsSummarySnapshotTests.swift
git commit -m "test(ios): specify summary aggregation"
```

### Task 2: Implement the Pure Summary Projection

**Files:**
- Create: `Mavio/Features/Clips/ClipsSummarySnapshot.swift`
- Test: `MavioTests/ClipsSummarySnapshotTests.swift`

**Interfaces:**
- Consumes: one immutable `AnalysisSession` value.
- Produces: `ClipsSummarySnapshot.make(session:) -> ClipsSummarySnapshot` with raw, display-neutral aggregate values and `Peak?`.

- [x] **Step 1: Define the projection contract**

Create `Mavio/Features/Clips/ClipsSummarySnapshot.swift`:

```swift
import CoreMedia
import Foundation

struct ClipsSummarySnapshot: Equatable {
    struct Peak: Equatable {
        let bucketIndex: Int
        let shotCount: Int
    }

    let totalShots: Int
    let clipCount: Int
    let originalSeconds: Double
    let longestClipShotCount: Int
    let longestClipSeconds: Double
    let activeSeconds: Double
    let deadSeconds: Double
    let activePercent: Int
    let reviewReductionPercent: Int
    let minuteShotCounts: [Int]
    let peak: Peak?

    static func make(session: AnalysisSession) -> Self {
        let original = finiteNonnegative(session.originalDuration.cmTime.seconds)
        let hitByID = Dictionary(uniqueKeysWithValues: session.hits.map { ($0.id, $0) })
        let remainingIDs = Set(session.clips.flatMap(\.memberHitIDs))
        let remainingHits = remainingIDs.compactMap { hitByID[$0] }
        let active = unionDuration(
            session.clips.map { $0.sourceRange.cmTimeRange },
            limitedTo: original
        )
        let activeFraction = original > 0 ? min(max(active / original, 0), 1) : 0
        let activePercent = Int((activeFraction * 100).rounded())
        let longest = longestClip(in: session.clips)
        let buckets = minuteBuckets(
            originalSeconds: original,
            hits: remainingHits
        )
        let maximum = buckets.max() ?? 0
        let peak = maximum > 0
            ? buckets.firstIndex(of: maximum).map { Peak(bucketIndex: $0, shotCount: maximum) }
            : nil

        return Self(
            totalShots: remainingHits.count,
            clipCount: session.clips.count,
            originalSeconds: original,
            longestClipShotCount: longest.map {
                Set($0.memberHitIDs).intersection(remainingIDs).filter { hitByID[$0] != nil }.count
            } ?? 0,
            longestClipSeconds: longest.map {
                finiteNonnegative($0.sourceRange.cmTimeRange.duration.seconds)
            } ?? 0,
            activeSeconds: active,
            deadSeconds: max(original - active, 0),
            activePercent: activePercent,
            reviewReductionPercent: original > 0 ? 100 - activePercent : 0,
            minuteShotCounts: buckets,
            peak: peak
        )
    }
}
```

Keep helper methods private static methods on `ClipsSummarySnapshot`; do not add state to `AnalysisSession`.

- [x] **Step 2: Implement deterministic interval union**

Implement `unionDuration(_:limitedTo:)` by clamping every finite range to `0...original`, sorting by start then end, and merging when `next.start <= current.end`. Ignore invalid, empty, negative, and non-finite ranges. Sum merged durations only once.

Use `CMTimeGetSeconds` only at the projection boundary and perform the pure union in `Double` seconds so malformed times cannot propagate NaN into the UI.

- [x] **Step 3: Implement longest-clip selection and minute buckets**

Implement longest selection with this exact comparator:

```swift
private static func longestClip(in clips: [AnalysisSessionClip]) -> AnalysisSessionClip? {
    clips.min { lhs, rhs in
        let left = finiteNonnegative(lhs.sourceRange.cmTimeRange.duration.seconds)
        let right = finiteNonnegative(rhs.sourceRange.cmTimeRange.duration.seconds)
        if left != right { return left > right }
        return lhs.displayOrder < rhs.displayOrder
    }
}
```

For minute buckets, allocate `Int(ceil(originalSeconds / 60))` entries. Compute each hit midpoint as `start + duration / 2`; ignore non-finite or negative midpoints and values beyond the source end. Use `Int(floor(midpoint / 60))`, clamped to the last bucket so a midpoint exactly at a positive source end remains representable.

- [x] **Step 4: Run projection tests and verify GREEN**

Run the Task 1 focused command.

Expected: `ClipsSummarySnapshotTests` passes with zero failures.

- [x] **Step 5: Commit the projection**

```bash
git add Mavio/Features/Clips/ClipsSummarySnapshot.swift
git commit -m "feat(ios): derive summary metrics from remaining clips"
```

### Task 3: Specify and Implement Summary Formatting and Geometry

**Files:**
- Create: `MavioTests/ClipsSummaryPresentationTests.swift`
- Create: `Mavio/Features/Clips/ClipsSummaryPresentation.swift`
- Test: `MavioTests/ClipsSummaryPresentationTests.swift`

**Interfaces:**
- Consumes: raw seconds, counts, percentages, available chart width, and bucket counts.
- Produces: `ClipsSummaryFormatting`, `ClipsSummaryTimelineLayout`, and `ClipsSummaryProgressLabelLayout` pure APIs used by Tasks 5 and 6.

- [x] **Step 1: Write fail-first formatter tests**

Create `MavioTests/ClipsSummaryPresentationTests.swift` and assert:

```swift
XCTAssertEqual(ClipsSummaryFormatting.clock(0), "0:00")
XCTAssertEqual(ClipsSummaryFormatting.clock(65.99), "1:05")
XCTAssertEqual(ClipsSummaryFormatting.clock(3_665.99), "1:01:05")
XCTAssertEqual(ClipsSummaryFormatting.compact(0), "0m 0s")
XCTAssertEqual(ClipsSummaryFormatting.compact(991), "16m 31s")
XCTAssertEqual(ClipsSummaryFormatting.compact(3_691), "1h 1m 31s")
XCTAssertEqual(ClipsSummaryFormatting.roundedMinutes(991), "17m")
XCTAssertEqual(ClipsSummaryFormatting.roundedMinutes(3_624), "60m")
XCTAssertEqual(ClipsSummaryFormatting.axis(30), "30 sec")
XCTAssertEqual(ClipsSummaryFormatting.axis(1_799), "29 min")
XCTAssertEqual(ClipsSummaryFormatting.axis(4_500), "1h 15m")
XCTAssertEqual(ClipsSummaryFormatting.foundShots(1), "1 shot found")
XCTAssertEqual(ClipsSummaryFormatting.foundShots(2), "2 shots found")
XCTAssertEqual(ClipsSummaryFormatting.activeSegments(1), "1 active segment")
XCTAssertEqual(ClipsSummaryFormatting.longestClip(shots: 2, seconds: 39), "2 shots • 0:39")
XCTAssertEqual(ClipsSummaryFormatting.peakRange(bucketIndex: 60), "min 60-61")
```

- [x] **Step 2: Write fail-first chart and label layout tests**

Assert the `5:6` ratio and exact width conservation:

```swift
let layout = ClipsSummaryTimelineLayout.make(bucketCount: 35, availableWidth: 303)
XCTAssertEqual(layout.barWidth / layout.gap, 5.0 / 6.0, accuracy: 0.0001)
XCTAssertEqual(
    layout.barWidth * 35 + layout.gap * 34,
    303,
    accuracy: 0.0001
)
XCTAssertLessThan(
    ClipsSummaryTimelineLayout.make(bucketCount: 600, availableWidth: 303).barWidth,
    1
)
XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 0, maximum: 10), 0)
XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 10, maximum: 10), 128)
XCTAssertEqual(ClipsSummaryTimelineLayout.height(count: 5, maximum: 10), 64)
```

Assert progress-label clamping for 0%, 50%, and 100% using a 303pt track and a 30pt label.

- [x] **Step 3: Run focused presentation tests and verify RED**

Run:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /tmp/MavioSummaryTDD \
  test \
  -only-testing:MavioTests/ClipsSummaryPresentationTests \
  CODE_SIGNING_ALLOWED=NO
```

Expected: compilation fails because all three presentation types are missing.

- [x] **Step 4: Commit the failing presentation tests**

```bash
git add MavioTests/ClipsSummaryPresentationTests.swift
git commit -m "test(ios): specify summary formatting and chart layout"
```

- [x] **Step 5: Implement exact presentation helpers**

Create `Mavio/Features/Clips/ClipsSummaryPresentation.swift` with these internal APIs:

```swift
enum ClipsSummaryFormatting {
    static func clock(_ seconds: Double) -> String
    static func compact(_ seconds: Double) -> String
    static func roundedMinutes(_ seconds: Double) -> String
    static func axis(_ seconds: Double) -> String
    static func foundShots(_ count: Int) -> String
    static func activeSegments(_ count: Int) -> String
    static func longestClip(shots: Int, seconds: Double) -> String
    static func peakRange(bucketIndex: Int) -> String
    static func peakShots(_ count: Int) -> String
}

struct ClipsSummaryTimelineLayout: Equatable {
    let barWidth: CGFloat
    let gap: CGFloat

    static func make(bucketCount: Int, availableWidth: CGFloat) -> Self {
        guard bucketCount > 0, availableWidth > 0 else { return .init(barWidth: 0, gap: 0) }
        let units = CGFloat(bucketCount * 5 + max(bucketCount - 1, 0) * 6)
        let unit = availableWidth / units
        return .init(barWidth: unit * 5, gap: unit * 6)
    }

    static func height(count: Int, maximum: Int) -> CGFloat {
        guard count > 0, maximum > 0 else { return 0 }
        return CGFloat(count) / CGFloat(maximum) * 128
    }
}

enum ClipsSummaryProgressLabelLayout {
    static func leading(fillX: CGFloat, labelWidth: CGFloat, trackWidth: CGFloat) -> CGFloat {
        min(max(fillX - labelWidth / 2, 0), max(trackWidth - labelWidth, 0))
    }
}
```

Use floored whole seconds for `clock`, `compact`, and `axis`; use nearest-minute rounding only for `roundedMinutes`. Preserve all confirmed spaces and single/plural copy exactly.

- [x] **Step 6: Run focused projection and presentation tests**

Run both `ClipsSummarySnapshotTests` and `ClipsSummaryPresentationTests` in one `xcodebuild test` invocation.

Expected: both suites pass with zero failures.

- [x] **Step 7: Commit the presentation implementation**

```bash
git add Mavio/Features/Clips/ClipsSummaryPresentation.swift
git commit -m "feat(ios): add summary presentation helpers"
```

### Task 4: Import the Supplied Summary Assets

**Files:**
- Create: `Mavio/Assets.xcassets/icon_summary_review_clips.imageset/Contents.json`
- Create: `Mavio/Assets.xcassets/icon_summary_review_clips.imageset/icon_summary_review_clips.png`
- Create: `Mavio/Assets.xcassets/icon_summary_review_clips.imageset/icon_summary_review_clips@2x.png`
- Create: `Mavio/Assets.xcassets/icon_summary_review_clips.imageset/icon_summary_review_clips@3x.png`
- Create: `Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset/Contents.json`
- Create: `Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset/icon_summary_peak_intensity.png`
- Create: `Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset/icon_summary_peak_intensity@2x.png`
- Create: `Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset/icon_summary_peak_intensity@3x.png`
- Modify: `Mavio/Design/MavioUI.swift`

**Interfaces:**
- Consumes: `/Users/leoqin/Downloads/Frame_slices/` and `/Users/leoqin/Downloads/Frame_slices-2/`.
- Produces: `MavioUI.Assets.iconSummaryReviewClips` and `MavioUI.Assets.iconSummaryPeakIntensity`.

- [x] **Step 1: Copy supplied files without image processing**

Map the 18pt set to `icon_summary_review_clips` and the 14pt set to `icon_summary_peak_intensity`. Preserve bytes while renaming each scale file.

- [x] **Step 2: Add complete asset-catalog manifests**

Each `Contents.json` must declare `universal` 1x/2x/3x files and Xcode version 1 metadata, matching existing asset sets.

- [x] **Step 3: Register semantic asset constants**

Add inside `MavioUI.Assets`:

```swift
static let iconSummaryReviewClips = "icon_summary_review_clips"
static let iconSummaryPeakIntensity = "icon_summary_peak_intensity"
```

- [x] **Step 4: Verify dimensions and catalog discovery**

Run:

```bash
sips -g pixelWidth -g pixelHeight \
  Mavio/Assets.xcassets/icon_summary_review_clips.imageset/*.png \
  Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset/*.png
```

Expected: Review files are 18x18, 36x36, and 54x54; peak files are 14x14, 28x28, and 42x42.

- [x] **Step 5: Commit assets and constants**

```bash
git add \
  Mavio/Assets.xcassets/icon_summary_review_clips.imageset \
  Mavio/Assets.xcassets/icon_summary_peak_intensity.imageset \
  Mavio/Design/MavioUI.swift
git commit -m "feat(ios): add summary page icons"
```

### Task 5: Build the Summary SwiftUI Components

**Files:**
- Create: `Mavio/Features/Clips/ClipsSummaryView.swift`
- Create: `Mavio/Features/Clips/ClipsSummaryRatioCard.swift`
- Create: `Mavio/Features/Clips/ClipsSummaryTimelineCard.swift`
- Test: `MavioTests/ClipsSummaryPresentationTests.swift`

**Interfaces:**
- Consumes: `ClipsSummarySnapshot`, presentation helpers, Mavio typography/colors, and both Summary assets.
- Produces: `ClipsSummaryView(session:reviewClips:)`, a self-contained vertical ScrollView that never owns playback or persistence.

- [x] **Step 1: Add fail-first ring-geometry assertions**

Add these assertions to `ClipsSummaryPresentationTests` before creating the
ring implementation:

```swift
func testSummaryRatioRingUsesConfirmedOuterGeometryAndDotEndpoints() {
    XCTAssertEqual(SummaryRatioRingGeometry.outerDiameter, 132)
    XCTAssertEqual(SummaryRatioRingGeometry.lineWidth, 17)
    XCTAssertEqual(SummaryRatioRingGeometry.centerlineDiameter, 115)
    XCTAssertEqual(SummaryRatioRingGeometry.dotDiameter, 15)
    XCTAssertFalse(SummaryRatioRingGeometry.showsDot(fraction: 0))
    XCTAssertTrue(SummaryRatioRingGeometry.showsDot(fraction: 0.5))
    XCTAssertFalse(SummaryRatioRingGeometry.showsDot(fraction: 1))
}
```

Run only this test and verify compilation fails because
`SummaryRatioRingGeometry` does not exist, then commit the failing test:

```bash
git add MavioTests/ClipsSummaryPresentationTests.swift
git commit -m "test(ios): specify summary ring geometry"
```

- [x] **Step 2: Add shared Summary metrics and card surface**

In `ClipsSummaryView.swift`, define internal `ClipsSummaryMetrics` constants copied exactly from the approved spec and a reusable `SummaryCardSurface` that layers:

```swift
RoundedRectangle(cornerRadius: 12)
    .fill(
        LinearGradient(
            colors: [Color.white.opacity(0.05), Color.white.opacity(0)],
            startPoint: .init(x: 0.5, y: 0),
            endPoint: .bottomTrailing
        )
    )

RoundedRectangle(cornerRadius: 11)
    .fill(Color(red: 21 / 255, green: 23 / 255, blue: 29 / 255))
    .padding(1)
```

Clip the complete surface at 12pt. Do not use `.stroke`, because the confirmed border is a full 1pt gradient layer with an inset fill.

- [x] **Step 3: Implement the heading and statistic grid**

Define:

```swift
struct ClipsSummaryView: View {
    let session: AnalysisSession
    let reviewClips: () -> Void

    var body: some View {
        let snapshot = ClipsSummarySnapshot.make(session: session)
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Text("Session summary")
                SummaryStatsGrid(snapshot: snapshot)
                ClipsSummaryRatioCard(snapshot: snapshot, reviewClips: reviewClips)
                ClipsSummaryTimelineCard(snapshot: snapshot)
            }
            .padding(.bottom, 12)
        }
    }
}
```

Apply the exact 24pt screen insets, 16pt heading gaps, 13pt responsive column gap, 102pt card heights, 12pt row gaps, typography, copy, 0.7 minimum scale, and tail truncation from the spec. Use `GeometryReader` only to compute equal column width; it must not create a screen-height dependency.

- [x] **Step 4: Implement the ratio ring and legend**

In `ClipsSummaryRatioCard.swift`, create `SummaryRatioRingGeometry` with the
tested `outerDiameter`, `lineWidth`, `centerlineDiameter`, `dotDiameter`, and
`showsDot(fraction:)` members. Then create a 386pt fixed-height ZStack card and
implement `SummaryRatioRing` with a 132pt outer frame, an inset of 8.5pt before
stroking at 17pt, a six-o'clock clockwise angular-gradient arc, and a 15pt dot
whose center radius is 57.5pt. Hide the dot at 0 and 1. Do not animate fraction
changes.

Center the dynamic percentage group and place the fixed right legend using the exact offsets, swatches, formatting, scaling, and truncation rules from the spec.

- [x] **Step 5: Implement review reduction, progress, and button**

Still in `ClipsSummaryRatioCard.swift`:

- build the mixed-color `Review time cut by` line with an `AttributedString` and a 4pt explicit inter-run spacer;
- build the one-line mixed-color rounded-minute description;
- render the 9pt track and precise active-fraction fill without animation;
- use a `GeometryReader` plus `ClipsSummaryProgressLabelLayout.leading` to clamp the clock label;
- render the 56pt local-icon button with responsive 12pt card insets, 12pt radius, 1pt solid white-5% border, inset `rgba(18,18,24,0.90)` fill, 18pt icon, 8pt gap, and 15pt/20pt title;
- call only `reviewClips` on activation.

- [x] **Step 6: Implement the minute chart and peak row**

In `ClipsSummaryTimelineCard.swift`, render the 233pt fixed card. Use an internal chart `GeometryReader` whose width is card width minus 24pt. Obtain bar width/gap from `ClipsSummaryTimelineLayout`, anchor every bar to the shared baseline at card y=201pt, and use exact normal/peak colors and 2pt radii.

Hide the complete peak row when `snapshot.peak == nil`. Otherwise render dynamic range, count, 18pt badge, supplied 14pt icon, 5/3/5pt badge insets, and confirmed fonts. Render fixed left/center/right axis anchors without allowing text width to affect chart width.

- [x] **Step 7: Run Summary unit tests and a compile build**

Run the two focused suites, then:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/MavioSummaryBuild \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Expected: all focused tests pass and the app build reports `BUILD SUCCEEDED`.

- [x] **Step 8: Commit the Summary UI**

```bash
git add \
  Mavio/Features/Clips/ClipsSummaryView.swift \
  Mavio/Features/Clips/ClipsSummaryRatioCard.swift \
  Mavio/Features/Clips/ClipsSummaryTimelineCard.swift \
  MavioTests/ClipsSummaryPresentationTests.swift
git commit -m "feat(ios): build summary page content"
```

### Task 6: Enable Fixed Navigation and Crossfade Page Switching

**Files:**
- Modify: `Mavio/Features/Clips/ClipsPlayerViews.swift`
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Test: `MavioTests/ClipsSummaryPresentationTests.swift`

**Interfaces:**
- Consumes: `ClipsSummaryView(session:reviewClips:)` and existing `ClipsFeatureModel` playback state.
- Produces: interactive `ClipsSegmentedControl(selectedIndex:onSelect:)`, internal `ClipsSection`, fixed shared navigation/divider, and state-preserving crossfade content.

- [x] **Step 1: Make the segmented control explicitly interactive**

Change its signature to:

```swift
struct ClipsSegmentedControl: View {
    let selectedIndex: Int
    let onSelect: (Int) -> Void
```

Keep the current 198x36 outer capsule, 96x32 selection block, x offsets 2/100, label centers, fonts, and `.easeInOut(duration: 0.2)` movement unchanged. Add two plain transparent 99x36 buttons over the leading and trailing halves; each invokes `onSelect(0)` or `onSelect(1)`. Do not add drag gestures or press effects.

- [x] **Step 2: Lift navigation above both child pages**

Add:

```swift
private enum ClipsSection: Int {
    case clips
    case summary
}

@State private var selectedSection = ClipsSection.clips
```

Refactor the old `page` into a fixed outer VStack:

```swift
VStack(spacing: 0) {
    navigationBar(model)
    Color.white.opacity(0.05).frame(height: 1)
    ZStack {
        clipsPage(model, geometry: geometry)
            .opacity(selectedSection == .clips ? 1 : 0)
            .allowsHitTesting(selectedSection == .clips)

        if let session = model.session {
            ClipsSummaryView(session: session) {
                select(.clips, model: model)
            }
            .opacity(selectedSection == .summary ? 1 : 0)
            .allowsHitTesting(selectedSection == .summary)
        }
    }
    .animation(.easeInOut(duration: 0.2), value: selectedSection)
}
```

Remove the navigation bar from the Clips child content only; preserve every existing Clips content/list geometry below it.

- [x] **Step 3: Centralize section selection side effects**

Add:

```swift
private func select(_ section: ClipsSection, model: ClipsFeatureModel) {
    guard section != selectedSection,
          !model.isInteractionLocked,
          model.overlayRequest == nil else { return }
    if section == .summary {
        model.mainPlayer.pause(showControls: true)
        model.isSpeedMenuVisible = false
    }
    withAnimation(.easeInOut(duration: 0.2)) {
        selectedSection = section
    }
}
```

Pass `selectedSection.rawValue` and `select` into the segmented control. Repeated taps return before animation. Keep both child views mounted so their ScrollViews preserve offsets. Do not add a `TabView`, paging `ScrollView`, `DragGesture`, or `.id(selectedSection)`.

- [x] **Step 4: Run full Clips/Summary tests**

Run:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /tmp/MavioSummaryTDD \
  test \
  -only-testing:MavioTests/ClipsSummarySnapshotTests \
  -only-testing:MavioTests/ClipsSummaryPresentationTests \
  -only-testing:MavioTests/ClipsFormattingTests \
  CODE_SIGNING_ALLOWED=NO
```

Expected: all selected suites pass with zero failures.

- [x] **Step 5: Commit page switching**

```bash
git add \
  Mavio/Features/Clips/ClipsPlayerViews.swift \
  Mavio/Features/Clips/ClipsView.swift \
  MavioTests/ClipsSummaryPresentationTests.swift
git commit -m "feat(ios): enable clips summary switching"
```

### Task 7: Verify Visual Fidelity, Deletion Updates, and Device Behavior

**Files:**
- Modify: `docs/superpowers/plans/2026-07-13-ios-summary-page.md`

**Interfaces:**
- Consumes: completed implementation from Tasks 1-6.
- Produces: test/build evidence, simulator screenshots, physical-device acceptance build, and completed plan checklist.

- [x] **Step 1: Run the complete iOS unit suite**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /tmp/MavioSummaryFullTests \
  test \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `TEST SUCCEEDED` with zero failures.

- [x] **Step 2: Run a Release simulator build**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/MavioSummaryRelease \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Expected: `BUILD SUCCEEDED`.

- [x] **Step 3: Verify 375pt and responsive portrait layouts**

Launch with the existing explicit Debug user and a completed real local Session. Capture simulator screenshots at a 375pt-wide device and at one narrower or wider portrait device. Verify against the spec property-by-property:

```text
Fixed navigation and 1pt divider
16pt heading top gap
Responsive two-column statistics
132pt outer ring with 17pt stroke and 15pt endpoint dot
386pt Active ratio card
233pt timeline card
No overlap, unexpected wrapping, or remote image URL
12pt final-card safe-area spacing
```

- [x] **Step 4: Verify switching and state retention**

Manually verify:

```text
Tap Summary: selected block slides, content crossfades, Clips video pauses.
Tap selected Summary again: no animation or state reset.
Tap Review the clips: returns by crossfade to the former Clips scroll offset.
Swipe horizontally: no page switch occurs.
Return to Summary: former Summary vertical offset is retained.
```

- [x] **Step 5: Verify live deletion projection**

Delete one clip and compare Summary total shots, clip count, longest clip, active/dead durations, reduction, and timeline against that clip's persisted range/member IDs. Delete all remaining clips and verify the exact confirmed zero state without a new empty-state view. Confirm `Review the clips` remains enabled.

- [ ] **Step 6: Build, install, and launch on the configured iPhone**

Build with the user's existing Team and bundle identifier without editing the dirty project file. Install the resulting app, then launch with:

```bash
xcrun devicectl device process launch \
  --device C3CDA859-E415-5B40-990D-FBA95F0747B1 \
  --terminate-existing \
  --environment-variables '{"MAVIO_DEBUG_SHOW_MAIN":"1","MAVIO_DEBUG_USER_ID":"codex-device-test"}' \
  ai.volosophy
```

Expected: the temporary Debug account opens Home directly; opening a completed Session shows Clips, and Summary matches simulator behavior.

- [x] **Step 7: Run final diff and ownership checks**

```bash
git diff --check
git status --short
git diff -- Mavio.xcodeproj/project.pbxproj Mavio/Info-Debug.plist
rg -n "https://.*lanhu|FigmaCover|lanhu-oss" Mavio MavioTests
```

Expected: no whitespace errors or Lanhu remote URLs; the user's pre-existing project/plist diff remains unstaged and unmodified by Summary commits.

- [x] **Step 8: Complete documentation and commit verification notes**

Mark completed steps and record exact test, build, simulator, and device evidence in this plan. Commit only the plan:

```bash
git add docs/superpowers/plans/2026-07-13-ios-summary-page.md
git commit --only docs/superpowers/plans/2026-07-13-ios-summary-page.md \
  -m "docs(ios): complete summary page plan"
```

## Verification Evidence (2026-07-13)

- Focused Summary/Clips run: `/tmp/MavioSummaryFocusedFinal/Logs/Test/Test-Mavio-2026.07.13_14-39-02-+0800.xcresult`; all 22 selected projection, presentation, formatting, selection-policy, ring-geometry, and scrub tests passed.
- Complete suite run: `/tmp/MavioSummaryFullFinal/Logs/Test/Test-Mavio-2026.07.13_14-40-02-+0800.xcresult`; every Summary, Clips, analysis-session, UI, configuration, and storage test passed. The run failed only the two pre-existing, out-of-scope `NetworkWiringTests` refresh-cleanup timing tests. Re-running the complete suite while skipping exactly those two tests succeeded (`/tmp/MavioSummaryFullExceptKnownNetwork`).
- Release simulator build: `/tmp/MavioSummaryReleaseFinal`; `BUILD SUCCEEDED` for both arm64 and x86_64 simulator architectures.
- Responsive visual checks: `/tmp/mavio-summary-375-top.png` and `/tmp/mavio-summary-402-top-harness.png` confirmed fixed navigation, responsive two-column statistics, 132pt ring geometry, fixed card heights, readable single-line copy, and 24pt page insets on 375pt and 402pt portrait widths. The temporary Summary launch harness used only for screenshots was removed before the final commits.
- Deletion checks: `/tmp/mavio-summary-one-clip-deleted-stable.png` confirmed recalculated 7 shots, 3 clips, 3m48s active, 8m12s dead, 32% active, 68% reduction, and the updated earliest peak. `/tmp/mavio-summary-zero-clips-stable2.png` confirmed the specified zero-copy state and enabled Review button. This check exposed the minimum 0% lime arc; commits `5856c51` and `9c456ad` added fail-first coverage and removed it.
- Initial-layout regression: launching the final non-harness build on iPhone 17 Pro with the real four-clip fixture produced no `Invalid frame dimension` messages. `/tmp/mavio-summary-post-regression-launch.png` records the stable launch, and the original fixture manifest was restored afterward.
- Switching checks: segmented selection, 0.20s crossfade, repeated-tap no-op, playback pause on entering Summary, Review return, absence of horizontal paging, and retained mounted-page state were checked during Task 6; selection-policy tests lock the side effects.
- Ownership checks: `git diff --check` passed; no Summary commit touches `Mavio.xcodeproj/project.pbxproj` or `Mavio/Info-Debug.plist`; no Lanhu/Figma remote design URL remains in `Mavio` or `MavioTests`; the user's existing project/plist/tmp changes remain unstaged.
- Physical-device acceptance remains open. `Leo's iPhone` (`C3CDA859-E415-5B40-990D-FBA95F0747B1`) was unavailable to `devicectl`. The arm64 device build compiled through linking and selected Team `869BNUC264`, bundle `ai.volosophy`, and the matching provisioning profile, but command-line signing stopped at `codesign` with `errSecInternalComponent` because the login-keychain private key was not accessible. No install or device launch is claimed.
