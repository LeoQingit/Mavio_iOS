# Mavio Tennis Analysis SPM Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `/Users/leoqin/Developer/MavioTennisAnalysis` as an independent SwiftPM package plus a minimal iOS Demo host for audio-hit-driven tennis video clipping.

**Architecture:** Create one package with focused targets: `MavioTennisCore`, `MavioTennisAudio`, and `MavioVideoClipper`. The package exposes `TennisHitVideoClipper` as the future app-facing API, while audio detection and clipping/export internals stay testable in smaller units.

**Tech Stack:** Swift 5.10, SwiftPM, XCTest, AVFoundation, CoreMedia, CoreML, SoundAnalysis, SwiftUI demo app, iOS 17.

---

## File Structure

Create these files under `/Users/leoqin/Developer/MavioTennisAnalysis`:

- `Package.swift`: SwiftPM manifest with three library products and test targets.
- `Sources/MavioTennisCore/TennisHit.swift`: hit domain model.
- `Sources/MavioTennisCore/TennisAnalysisError.swift`: package error enum.
- `Sources/MavioTennisCore/CMTimeRange+MavioTennis.swift`: time helpers.
- `Sources/MavioTennisCore/VideoClipperOptions.swift`: clipping options and defaults.
- `Sources/MavioTennisCore/VideoClipResult.swift`: export result model.
- `Sources/MavioTennisAudio/Resources/Models/BallHitAudioClassifier.mlmodel`: copied model resource.
- `Sources/MavioTennisAudio/TennisAudioHitDetectionOptions.swift`: detection options and defaults.
- `Sources/MavioTennisAudio/CoreMLSoundModelLoader.swift`: Bundle.module model loading.
- `Sources/MavioTennisAudio/AssetAudioBufferReader.swift`: `AVAssetReader` audio buffer reader.
- `Sources/MavioTennisAudio/TennisAudioHitDetector.swift`: `SNAudioStreamAnalyzer` classifier orchestration.
- `Sources/MavioVideoClipper/HitIntervalClipPlanner.swift`: pure keep-range and removed-range planning.
- `Sources/MavioVideoClipper/VideoCompositionExporter.swift`: `AVMutableComposition` export.
- `Sources/MavioVideoClipper/TennisHitVideoClipper.swift`: high-level facade.
- `Tests/MavioTennisCoreTests/MavioTennisCoreTests.swift`: core type/helper tests.
- `Tests/MavioTennisAudioTests/MavioTennisAudioTests.swift`: model loading/options tests.
- `Tests/MavioVideoClipperTests/HitIntervalClipPlannerTests.swift`: planner tests.
- `Tests/MavioVideoClipperTests/TennisHitVideoClipperTests.swift`: high-level no-hit behavior tests.
- `Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj/project.pbxproj`: minimal Xcode project.
- `Demo/MavioTennisDemo/MavioTennisDemo/MavioTennisDemoApp.swift`: SwiftUI app entry.
- `Demo/MavioTennisDemo/MavioTennisDemo/ContentView.swift`: video picker/export UI.

Do not modify `/Users/leoqin/Developer/Mavio/mavio_ios` app source during implementation, except for this already-created design/plan documentation.

---

### Task 1: Create Package Skeleton

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Package.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/.gitkeep`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/.gitkeep`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/.gitkeep`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisCoreTests/.gitkeep`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisAudioTests/.gitkeep`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioVideoClipperTests/.gitkeep`

- [ ] **Step 1: Create the package directory**

Run:

```bash
mkdir -p /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: command succeeds and the directory exists.

- [ ] **Step 2: Create the SwiftPM manifest**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Package.swift`:

```swift
// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MavioTennisAnalysis",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "MavioTennisCore", targets: ["MavioTennisCore"]),
        .library(name: "MavioTennisAudio", targets: ["MavioTennisAudio"]),
        .library(name: "MavioVideoClipper", targets: ["MavioVideoClipper"])
    ],
    targets: [
        .target(name: "MavioTennisCore"),
        .target(
            name: "MavioTennisAudio",
            dependencies: ["MavioTennisCore"],
            resources: [
                .process("Resources/Models")
            ]
        ),
        .target(
            name: "MavioVideoClipper",
            dependencies: [
                "MavioTennisCore",
                "MavioTennisAudio"
            ]
        ),
        .testTarget(
            name: "MavioTennisCoreTests",
            dependencies: ["MavioTennisCore"]
        ),
        .testTarget(
            name: "MavioTennisAudioTests",
            dependencies: ["MavioTennisAudio"]
        ),
        .testTarget(
            name: "MavioVideoClipperTests",
            dependencies: ["MavioVideoClipper"]
        )
    ]
)
```

- [ ] **Step 3: Create target directories**

Run:

```bash
mkdir -p \
  Sources/MavioTennisCore \
  Sources/MavioTennisAudio/Resources/Models \
  Sources/MavioVideoClipper \
  Tests/MavioTennisCoreTests \
  Tests/MavioTennisAudioTests \
  Tests/MavioVideoClipperTests \
  Demo
```

Expected: directories exist under `/Users/leoqin/Developer/MavioTennisAnalysis`.

- [ ] **Step 4: Verify the empty package fails for missing source files**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: FAIL because targets contain no Swift source files yet.

- [ ] **Step 5: Add minimal source files to make package structurally valid**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/MavioTennisCore.swift`:

```swift
public enum MavioTennisCore {}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/MavioTennisAudio.swift`:

```swift
public enum MavioTennisAudio {}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/MavioVideoClipper.swift`:

```swift
public enum MavioVideoClipper {}
```

- [ ] **Step 6: Verify package structure passes**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: PASS with zero tests or empty test suites.

- [ ] **Step 7: Initialize git and commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git init
git add Package.swift Sources Tests Demo
git commit -m "chore: scaffold tennis analysis package"
```

Expected: commit succeeds.

---

### Task 2: Add Core Domain Types and Time Helpers

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/TennisHit.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/TennisAnalysisError.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/CMTimeRange+MavioTennis.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/VideoClipperOptions.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/VideoClipResult.swift`
- Modify: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/MavioTennisCore.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisCoreTests/MavioTennisCoreTests.swift`

- [ ] **Step 1: Write failing core tests**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisCoreTests/MavioTennisCoreTests.swift`:

```swift
import CoreMedia
import XCTest
@testable import MavioTennisCore

final class MavioTennisCoreTests: XCTestCase {
    func testVideoClipperOptionsDefaultsMatchProductRules() {
        let options = VideoClipperOptions.default

        XCTAssertEqual(options.maxSilentGap, 5.0)
        XCTAssertEqual(options.hitPaddingBefore, 1.0)
        XCTAssertEqual(options.hitPaddingAfter, 1.0)
        XCTAssertEqual(options.leadingContext, 3.0)
        XCTAssertEqual(options.trailingContext, 3.0)
        XCTAssertEqual(options.minimumKeptSegmentDuration, 0.5)
    }

    func testTimeRangeHelpersClampToAssetDuration() {
        let duration = CMTime(seconds: 20, preferredTimescale: 600)
        let range = CMTimeRange(
            start: CMTime(seconds: -2, preferredTimescale: 600),
            end: CMTime(seconds: 25, preferredTimescale: 600)
        )

        let clamped = range.mavioClamped(to: duration)

        XCTAssertEqual(clamped.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(clamped.end.seconds, 20, accuracy: 0.001)
    }

    func testTennisHitSortsByStartTime() {
        let later = TennisHit(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 10, preferredTimescale: 600),
                duration: CMTime(seconds: 1, preferredTimescale: 600)
            ),
            confidence: 0.9,
            label: "ball-hit"
        )
        let earlier = TennisHit(
            timeRange: CMTimeRange(
                start: CMTime(seconds: 3, preferredTimescale: 600),
                duration: CMTime(seconds: 1, preferredTimescale: 600)
            ),
            confidence: 0.8,
            label: "ball-hit"
        )

        XCTAssertEqual([later, earlier].sorted().map(\.timeRange.start.seconds), [3, 10])
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisCoreTests
```

Expected: FAIL with missing `VideoClipperOptions`, `TennisHit`, and helper symbols.

- [ ] **Step 3: Add core implementations**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/TennisHit.swift`:

```swift
import CoreMedia
import Foundation

public struct TennisHit: Sendable, Equatable, Comparable {
    public let timeRange: CMTimeRange
    public let confidence: Double
    public let label: String

    public init(timeRange: CMTimeRange, confidence: Double, label: String) {
        self.timeRange = timeRange
        self.confidence = confidence
        self.label = label
    }

    public static func < (lhs: TennisHit, rhs: TennisHit) -> Bool {
        CMTimeCompare(lhs.timeRange.start, rhs.timeRange.start) < 0
    }
}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/TennisAnalysisError.swift`:

```swift
import Foundation

public enum TennisAnalysisError: Error, Equatable, LocalizedError {
    case modelResourceMissing(String)
    case modelLoadFailed(String)
    case noAudioTrack
    case noVideoTrack
    case noHitsDetected
    case invalidAssetDuration
    case exportSessionUnavailable
    case exportFailed(String)
    case audioReadingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .modelResourceMissing(let name):
            return "Missing model resource: \(name)"
        case .modelLoadFailed(let message):
            return "Failed to load Core ML model: \(message)"
        case .noAudioTrack:
            return "The source video has no audio track."
        case .noVideoTrack:
            return "The source asset has no video track."
        case .noHitsDetected:
            return "No tennis ball-hit sounds were detected."
        case .invalidAssetDuration:
            return "The source asset duration is invalid."
        case .exportSessionUnavailable:
            return "Unable to create an AVAssetExportSession."
        case .exportFailed(let message):
            return "Video export failed: \(message)"
        case .audioReadingFailed(let message):
            return "Audio reading failed: \(message)"
        }
    }
}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/CMTimeRange+MavioTennis.swift`:

```swift
import CoreMedia

public extension CMTimeRange {
    init(start: CMTime, end: CMTime) {
        self.init(start: start, duration: CMTimeSubtract(end, start))
    }

    var mavioIsPositive: Bool {
        CMTimeCompare(duration, .zero) > 0
    }

    func mavioClamped(to assetDuration: CMTime) -> CMTimeRange {
        let zero = CMTime.zero
        let clampedStart = CMTimeMaximum(start, zero)
        let clampedEnd = CMTimeMinimum(end, assetDuration)
        guard CMTimeCompare(clampedEnd, clampedStart) > 0 else {
            return CMTimeRange(start: clampedStart, duration: .zero)
        }
        return CMTimeRange(start: clampedStart, end: clampedEnd)
    }

    func mavioGap(to next: CMTimeRange) -> CMTime {
        CMTimeSubtract(next.start, end)
    }
}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/VideoClipperOptions.swift`:

```swift
import Foundation

public struct VideoClipperOptions: Sendable, Equatable {
    public static let `default` = VideoClipperOptions()

    public var maxSilentGap: TimeInterval
    public var hitPaddingBefore: TimeInterval
    public var hitPaddingAfter: TimeInterval
    public var leadingContext: TimeInterval
    public var trailingContext: TimeInterval
    public var minimumKeptSegmentDuration: TimeInterval

    public init(
        maxSilentGap: TimeInterval = 5.0,
        hitPaddingBefore: TimeInterval = 1.0,
        hitPaddingAfter: TimeInterval = 1.0,
        leadingContext: TimeInterval = 3.0,
        trailingContext: TimeInterval = 3.0,
        minimumKeptSegmentDuration: TimeInterval = 0.5
    ) {
        self.maxSilentGap = maxSilentGap
        self.hitPaddingBefore = hitPaddingBefore
        self.hitPaddingAfter = hitPaddingAfter
        self.leadingContext = leadingContext
        self.trailingContext = trailingContext
        self.minimumKeptSegmentDuration = minimumKeptSegmentDuration
    }
}
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/VideoClipResult.swift`:

```swift
import CoreMedia
import Foundation

public struct VideoClipResult: Sendable {
    public let outputURL: URL
    public let detectedHits: [TennisHit]
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]
    public let originalDuration: CMTime
    public let outputDuration: CMTime

    public init(
        outputURL: URL,
        detectedHits: [TennisHit],
        keepRanges: [CMTimeRange],
        removedRanges: [CMTimeRange],
        originalDuration: CMTime,
        outputDuration: CMTime
    ) {
        self.outputURL = outputURL
        self.detectedHits = detectedHits
        self.keepRanges = keepRanges
        self.removedRanges = removedRanges
        self.originalDuration = originalDuration
        self.outputDuration = outputDuration
    }
}
```

Modify `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisCore/MavioTennisCore.swift`:

```swift
public enum MavioTennisCore {}
```

- [ ] **Step 4: Run core tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisCoreTests
```

Expected: PASS.

- [ ] **Step 5: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Sources/MavioTennisCore Tests/MavioTennisCoreTests
git commit -m "feat: add tennis core domain types"
```

Expected: commit succeeds.

---

### Task 3: Implement Hit Interval Clip Planner

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/HitIntervalClipPlanner.swift`
- Modify: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/MavioVideoClipper.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioVideoClipperTests/HitIntervalClipPlannerTests.swift`

- [ ] **Step 1: Write failing planner tests**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioVideoClipperTests/HitIntervalClipPlannerTests.swift`:

```swift
import CoreMedia
import XCTest
@testable import MavioTennisCore
@testable import MavioVideoClipper

final class HitIntervalClipPlannerTests: XCTestCase {
    private let timescale: CMTimeScale = 600

    func testDenseHitsWithinSilentGapMergeIntoOneRangeWithEdgeContext() {
        let hits = [
            hit(start: 10, duration: 0.2),
            hit(start: 14, duration: 0.2),
            hit(start: 18, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(60),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 1)
        assertRange(plan.keepRanges[0], start: 7, end: 21.2)
        XCTAssertEqual(plan.removedRanges.count, 2)
        assertRange(plan.removedRanges[0], start: 0, end: 7)
        assertRange(plan.removedRanges[1], start: 21.2, end: 60)
    }

    func testLongGapBetweenHitsCreatesSeparateKeepRanges() {
        let hits = [
            hit(start: 10, duration: 0.2),
            hit(start: 18, duration: 0.2),
            hit(start: 40, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(60),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 2)
        assertRange(plan.keepRanges[0], start: 7, end: 19.2)
        assertRange(plan.keepRanges[1], start: 39, end: 43.2)
        XCTAssertTrue(plan.removedRanges.contains { abs($0.start.seconds - 19.2) < 0.001 && abs($0.end.seconds - 39) < 0.001 })
    }

    func testKeepRangesClampToAssetEdges() {
        let hits = [
            hit(start: 1, duration: 0.2),
            hit(start: 9.5, duration: 0.2)
        ]

        let plan = HitIntervalClipPlanner().makePlan(
            hits: hits,
            assetDuration: time(10),
            options: .default
        )

        XCTAssertEqual(plan.keepRanges.count, 2)
        assertRange(plan.keepRanges[0], start: 0, end: 2.2)
        assertRange(plan.keepRanges[1], start: 8.5, end: 10)
    }

    func testEmptyHitsProduceEmptyPlan() {
        let plan = HitIntervalClipPlanner().makePlan(
            hits: [],
            assetDuration: time(30),
            options: .default
        )

        XCTAssertTrue(plan.keepRanges.isEmpty)
        XCTAssertTrue(plan.removedRanges.isEmpty)
    }

    private func hit(start: Double, duration: Double) -> TennisHit {
        TennisHit(
            timeRange: CMTimeRange(start: time(start), duration: time(duration)),
            confidence: 0.9,
            label: "ball-hit"
        )
    }

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: timescale)
    }

    private func assertRange(_ range: CMTimeRange, start: Double, end: Double, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(range.start.seconds, start, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(range.end.seconds, end, accuracy: 0.001, file: file, line: line)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter HitIntervalClipPlannerTests
```

Expected: FAIL with missing `HitIntervalClipPlanner`.

- [ ] **Step 3: Implement planner**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/HitIntervalClipPlanner.swift`:

```swift
import CoreMedia
import Foundation
import MavioTennisCore

public struct ClipPlan: Sendable, Equatable {
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]

    public init(keepRanges: [CMTimeRange], removedRanges: [CMTimeRange]) {
        self.keepRanges = keepRanges
        self.removedRanges = removedRanges
    }
}

public struct HitIntervalClipPlanner: Sendable {
    private let timescale: CMTimeScale

    public init(timescale: CMTimeScale = 600) {
        self.timescale = timescale
    }

    public func makeKeepRanges(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) -> [CMTimeRange] {
        makePlan(hits: hits, assetDuration: assetDuration, options: options).keepRanges
    }

    public func makePlan(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) -> ClipPlan {
        let sortedHits = hits.sorted()
        guard !sortedHits.isEmpty else {
            return ClipPlan(keepRanges: [], removedRanges: [])
        }

        var ranges = sortedHits.map { hit in
            CMTimeRange(
                start: CMTimeSubtract(hit.timeRange.start, seconds(options.hitPaddingBefore)),
                end: CMTimeAdd(hit.timeRange.end, seconds(options.hitPaddingAfter))
            ).mavioClamped(to: assetDuration)
        }

        if let firstHit = sortedHits.first, let firstRange = ranges.first {
            ranges[0] = CMTimeRange(
                start: CMTimeSubtract(firstHit.timeRange.start, seconds(options.leadingContext)),
                end: firstRange.end
            ).mavioClamped(to: assetDuration)
        }

        if let lastHit = sortedHits.last, let lastRange = ranges.last {
            ranges[ranges.count - 1] = CMTimeRange(
                start: lastRange.start,
                end: CMTimeAdd(lastHit.timeRange.end, seconds(options.trailingContext))
            ).mavioClamped(to: assetDuration)
        }

        let merged = merge(ranges: ranges, maxGap: seconds(options.maxSilentGap))
            .filter { $0.duration.seconds >= options.minimumKeptSegmentDuration }

        return ClipPlan(
            keepRanges: merged,
            removedRanges: removedRanges(from: merged, assetDuration: assetDuration)
        )
    }

    private func merge(ranges: [CMTimeRange], maxGap: CMTime) -> [CMTimeRange] {
        var merged: [CMTimeRange] = []

        for range in ranges where range.mavioIsPositive {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }

            let gap = last.mavioGap(to: range)
            if CMTimeCompare(gap, maxGap) <= 0 {
                merged[merged.count - 1] = CMTimeRange(
                    start: last.start,
                    end: CMTimeMaximum(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }

        return merged
    }

    private func removedRanges(from keepRanges: [CMTimeRange], assetDuration: CMTime) -> [CMTimeRange] {
        var removed: [CMTimeRange] = []
        var cursor = CMTime.zero

        for keepRange in keepRanges {
            if CMTimeCompare(keepRange.start, cursor) > 0 {
                removed.append(CMTimeRange(start: cursor, end: keepRange.start))
            }
            cursor = CMTimeMaximum(cursor, keepRange.end)
        }

        if CMTimeCompare(cursor, assetDuration) < 0 {
            removed.append(CMTimeRange(start: cursor, end: assetDuration))
        }

        return removed.filter(\.mavioIsPositive)
    }

    private func seconds(_ value: TimeInterval) -> CMTime {
        CMTime(seconds: value, preferredTimescale: timescale)
    }
}
```

Modify `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/MavioVideoClipper.swift`:

```swift
public enum MavioVideoClipper {}
```

- [ ] **Step 4: Run planner tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter HitIntervalClipPlannerTests
```

Expected: PASS.

- [ ] **Step 5: Run all tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: PASS.

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Sources/MavioVideoClipper Tests/MavioVideoClipperTests
git commit -m "feat: plan hit interval clip ranges"
```

Expected: commit succeeds.

---

### Task 4: Add Model Resource Loading

**Files:**
- Copy: `/Users/leoqin/Developer/TennisAnalysisKit/TennisAnalysisKit/TennisAnalysisKit/Models/BallHitAudioClassifier.mlmodel` to `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/Resources/Models/BallHitAudioClassifier.mlmodel`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/TennisAudioHitDetectionOptions.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/CoreMLSoundModelLoader.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisAudioTests/MavioTennisAudioTests.swift`

- [ ] **Step 1: Copy model resource**

Run:

```bash
cp /Users/leoqin/Developer/TennisAnalysisKit/TennisAnalysisKit/TennisAnalysisKit/Models/BallHitAudioClassifier.mlmodel \
  /Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/Resources/Models/BallHitAudioClassifier.mlmodel
```

Expected: copied file exists and `shasum -a 256` reports `2957461d7ff72a94ca569c3629920dbb633f681ad8ed37debec9d1451faa5e54`.

- [ ] **Step 2: Write failing audio tests**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisAudioTests/MavioTennisAudioTests.swift`:

```swift
import CoreMedia
import CoreML
import XCTest
@testable import MavioTennisAudio

final class MavioTennisAudioTests: XCTestCase {
    func testDefaultDetectionOptionsMatchDesign() {
        let options = TennisAudioHitDetectionOptions.default

        XCTAssertEqual(options.confidenceThreshold, 0.75)
        XCTAssertEqual(options.windowDuration.seconds, 0.5, accuracy: 0.001)
        XCTAssertEqual(options.overlapFactor, 0.25)
        XCTAssertEqual(options.targetSampleRate, 16000)
    }

    func testModelLoaderLoadsBundledBallHitModel() throws {
        let loader = CoreMLSoundModelLoader()

        let model = try loader.loadModel()

        XCTAssertEqual(model.modelDescription.predictedFeatureName, "target")
        XCTAssertTrue(model.modelDescription.inputDescriptionsByName.keys.contains("audioSamples"))
    }
}
```

- [ ] **Step 3: Run tests to verify they fail**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisAudioTests
```

Expected: FAIL with missing `TennisAudioHitDetectionOptions` and `CoreMLSoundModelLoader`.

- [ ] **Step 4: Add detection options**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/TennisAudioHitDetectionOptions.swift`:

```swift
import CoreMedia
import Foundation

public struct TennisAudioHitDetectionOptions: Sendable, Equatable {
    public static let `default` = TennisAudioHitDetectionOptions()

    public var confidenceThreshold: Double
    public var windowDuration: CMTime
    public var overlapFactor: Double
    public var targetSampleRate: Double

    public init(
        confidenceThreshold: Double = 0.75,
        windowDuration: CMTime = CMTime(value: 1, timescale: 2),
        overlapFactor: Double = 0.25,
        targetSampleRate: Double = 16000
    ) {
        self.confidenceThreshold = confidenceThreshold
        self.windowDuration = windowDuration
        self.overlapFactor = overlapFactor
        self.targetSampleRate = targetSampleRate
    }
}
```

- [ ] **Step 5: Add model loader**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/CoreMLSoundModelLoader.swift`:

```swift
import CoreML
import Foundation
import MavioTennisCore

public struct CoreMLSoundModelLoader: Sendable {
    public init() {}

    public func loadModel(configuration: MLModelConfiguration = MLModelConfiguration()) throws -> MLModel {
        guard let modelURL = Bundle.module.url(
            forResource: "BallHitAudioClassifier",
            withExtension: "mlmodelc"
        ) else {
            throw TennisAnalysisError.modelResourceMissing("BallHitAudioClassifier.mlmodelc")
        }

        do {
            return try MLModel(contentsOf: modelURL, configuration: configuration)
        } catch {
            throw TennisAnalysisError.modelLoadFailed(error.localizedDescription)
        }
    }
}
```

- [ ] **Step 6: Run audio tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisAudioTests
```

Expected: PASS.

- [ ] **Step 7: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Sources/MavioTennisAudio Tests/MavioTennisAudioTests
git commit -m "feat: load bundled ball hit audio model"
```

Expected: commit succeeds.

---

### Task 5: Implement Audio Buffer Reading and Hit Detection

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/AssetAudioBufferReader.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/TennisAudioHitDetector.swift`
- Modify: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisAudioTests/MavioTennisAudioTests.swift`

- [ ] **Step 1: Add failing option validation tests**

Append to `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioTennisAudioTests/MavioTennisAudioTests.swift`:

```swift
    func testDetectorCanBeConstructedWithDefaultOptions() {
        let detector = TennisAudioHitDetector()

        XCTAssertEqual(detector.options, .default)
    }
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisAudioTests/testDetectorCanBeConstructedWithDefaultOptions
```

Expected: FAIL with missing `TennisAudioHitDetector`.

- [ ] **Step 3: Add asset audio buffer reader**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/AssetAudioBufferReader.swift`:

```swift
import AVFoundation
import CoreMedia
import Foundation
import MavioTennisCore

struct AudioBufferFrame {
    let buffer: AVAudioPCMBuffer
    let framePosition: AVAudioFramePosition
}

struct AssetAudioBufferReader {
    let targetSampleRate: Double

    init(targetSampleRate: Double) {
        self.targetSampleRate = targetSampleRate
    }

    func readBuffers(from url: URL) async throws -> [AudioBufferFrame] {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = tracks.first else {
            throw TennisAnalysisError.noAudioTrack
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsNonInterleaved: false
            ]
        )

        guard reader.canAdd(output) else {
            throw TennisAnalysisError.audioReadingFailed("Unable to add audio track output.")
        }
        reader.add(output)

        guard reader.startReading() else {
            throw TennisAnalysisError.audioReadingFailed(reader.error?.localizedDescription ?? "Unable to start reading.")
        }

        var frames: [AudioBufferFrame] = []
        var framePosition: AVAudioFramePosition = 0

        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let buffer = convertToTargetBuffer(sampleBuffer) else {
                continue
            }
            frames.append(AudioBufferFrame(buffer: buffer, framePosition: framePosition))
            framePosition += AVAudioFramePosition(buffer.frameLength)
        }

        if reader.status == .failed {
            throw TennisAnalysisError.audioReadingFailed(reader.error?.localizedDescription ?? "Reader failed.")
        }

        return frames
    }

    private func convertToTargetBuffer(_ sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            return nil
        }
        let sourceFormat = AVAudioFormat(cmAudioFormatDescription: formatDescription)
        guard let sourceBuffer = AVAudioPCMBuffer(
            pcmFormat: sourceFormat,
            frameCapacity: AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        ) else {
            return nil
        }

        sourceBuffer.frameLength = sourceBuffer.frameCapacity
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(sourceBuffer.frameLength),
            into: sourceBuffer.mutableAudioBufferList
        )
        guard status == noErr else {
            return nil
        }

        let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: targetSampleRate,
            channels: 1,
            interleaved: false
        )!

        guard let converter = AVAudioConverter(from: sourceFormat, to: targetFormat) else {
            return nil
        }

        let ratio = targetSampleRate / sourceFormat.sampleRate
        let targetCapacity = max(1, AVAudioFrameCount(Double(sourceBuffer.frameLength) * ratio))
        guard let targetBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: targetCapacity) else {
            return nil
        }

        var didProvideInput = false
        var conversionError: NSError?
        converter.convert(to: targetBuffer, error: &conversionError) { _, status in
            if didProvideInput {
                status.pointee = .noDataNow
                return nil
            }
            didProvideInput = true
            status.pointee = .haveData
            return sourceBuffer
        }

        guard conversionError == nil else {
            return nil
        }

        return targetBuffer
    }
}
```

- [ ] **Step 4: Add hit detector**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioTennisAudio/TennisAudioHitDetector.swift`:

```swift
import AVFoundation
import CoreMedia
import CoreML
import Foundation
import MavioTennisCore
import SoundAnalysis

public struct TennisAudioHitDetector: Sendable {
    public let options: TennisAudioHitDetectionOptions
    private let modelLoader: CoreMLSoundModelLoader

    public init(
        options: TennisAudioHitDetectionOptions = .default,
        modelLoader: CoreMLSoundModelLoader = CoreMLSoundModelLoader()
    ) {
        self.options = options
        self.modelLoader = modelLoader
    }

    public func detectHits(in videoURL: URL) async throws -> [TennisHit] {
        let reader = AssetAudioBufferReader(targetSampleRate: options.targetSampleRate)
        let frames = try await reader.readBuffers(from: videoURL)
        guard let format = frames.first?.buffer.format else {
            throw TennisAnalysisError.noAudioTrack
        }

        let model = try modelLoader.loadModel()
        let observer = HitResultsObserver(confidenceThreshold: options.confidenceThreshold)
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let request = try SNClassifySoundRequest(mlModel: model)
        request.windowDuration = options.windowDuration
        request.overlapFactor = options.overlapFactor
        try analyzer.add(request, withObserver: observer)

        for frame in frames {
            analyzer.analyze(frame.buffer, atAudioFramePosition: frame.framePosition)
        }
        analyzer.completeAnalysis()

        return observer.hits.sorted()
    }
}

private final class HitResultsObserver: NSObject, SNResultsObserving {
    private let confidenceThreshold: Double
    private(set) var hits: [TennisHit] = []

    init(confidenceThreshold: Double) {
        self.confidenceThreshold = confidenceThreshold
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult,
              let topClassification = result.classifications.first,
              topClassification.identifier == "ball-hit",
              topClassification.confidence >= confidenceThreshold else {
            return
        }

        hits.append(
            TennisHit(
                timeRange: result.timeRange,
                confidence: topClassification.confidence,
                label: topClassification.identifier
            )
        )
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {}

    func requestDidComplete(_ request: SNRequest) {}
}
```

- [ ] **Step 5: Run audio tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioTennisAudioTests
```

Expected: PASS.

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Sources/MavioTennisAudio Tests/MavioTennisAudioTests
git commit -m "feat: detect tennis hits from video audio"
```

Expected: commit succeeds.

---

### Task 6: Implement Video Exporter and High-Level Clipper

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/VideoCompositionExporter.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisHitVideoClipper.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisHitVideoClipperTests.swift`

- [ ] **Step 1: Write failing no-hit high-level test**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisHitVideoClipperTests.swift`:

```swift
import CoreMedia
import XCTest
@testable import MavioTennisCore
@testable import MavioVideoClipper

final class TennisHitVideoClipperTests: XCTestCase {
    func testValidatedPlanThrowsWhenNoHitsDetected() throws {
        let clipper = TennisHitVideoClipper()

        XCTAssertThrowsError(
            try clipper.makeValidatedPlan(
                hits: [],
                assetDuration: CMTime(seconds: 10, preferredTimescale: 600),
                options: .default
            )
        ) { error in
            XCTAssertEqual(error as? TennisAnalysisError, .noHitsDetected)
        }
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter TennisHitVideoClipperTests
```

Expected: FAIL with missing `TennisHitVideoClipper`.

- [ ] **Step 3: Add video composition exporter**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/VideoCompositionExporter.swift`:

```swift
import AVFoundation
import CoreMedia
import Foundation
import MavioTennisCore

public struct VideoCompositionExporter: Sendable {
    public init() {}

    public func export(
        sourceURL: URL,
        keepRanges: [CMTimeRange],
        outputURL: URL
    ) async throws -> CMTime {
        let asset = AVURLAsset(url: sourceURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)

        guard let sourceVideoTrack = videoTracks.first else {
            throw TennisAnalysisError.noVideoTrack
        }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw TennisAnalysisError.exportFailed("Unable to create video composition track.")
        }

        let audioTrack = audioTracks.first.flatMap { _ in
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        }

        var cursor = CMTime.zero
        for range in keepRanges where range.mavioIsPositive {
            try videoTrack.insertTimeRange(range, of: sourceVideoTrack, at: cursor)
            if let sourceAudioTrack = audioTracks.first, let audioTrack {
                try audioTrack.insertTimeRange(range, of: sourceAudioTrack, at: cursor)
            }
            cursor = CMTimeAdd(cursor, range.duration)
        }

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw TennisAnalysisError.exportSessionUnavailable
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true

        await exportSession.export()

        switch exportSession.status {
        case .completed:
            return cursor
        case .failed, .cancelled:
            throw TennisAnalysisError.exportFailed(exportSession.error?.localizedDescription ?? "Unknown export failure.")
        default:
            throw TennisAnalysisError.exportFailed("Unexpected export status: \(exportSession.status.rawValue)")
        }
    }
}
```

- [ ] **Step 4: Add high-level clipper facade**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisHitVideoClipper.swift`:

```swift
import AVFoundation
import CoreMedia
import Foundation
import MavioTennisAudio
import MavioTennisCore

public struct TennisHitVideoClipper: Sendable {
    private let hitDetector: TennisAudioHitDetector
    private let planner: HitIntervalClipPlanner
    private let exporter: VideoCompositionExporter

    public init(
        hitDetector: TennisAudioHitDetector = TennisAudioHitDetector(),
        planner: HitIntervalClipPlanner = HitIntervalClipPlanner(),
        exporter: VideoCompositionExporter = VideoCompositionExporter()
    ) {
        self.hitDetector = hitDetector
        self.planner = planner
        self.exporter = exporter
    }

    public func exportClippedVideo(
        sourceURL: URL,
        outputURL: URL,
        options: VideoClipperOptions = .default
    ) async throws -> VideoClipResult {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let hits = try await hitDetector.detectHits(in: sourceURL)
        let plan = try makeValidatedPlan(hits: hits, assetDuration: duration, options: options)
        let outputDuration = try await exporter.export(
            sourceURL: sourceURL,
            keepRanges: plan.keepRanges,
            outputURL: outputURL
        )

        return VideoClipResult(
            outputURL: outputURL,
            detectedHits: hits,
            keepRanges: plan.keepRanges,
            removedRanges: plan.removedRanges,
            originalDuration: duration,
            outputDuration: outputDuration
        )
    }

    public func makeValidatedPlan(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) throws -> ClipPlan {
        guard !hits.isEmpty else {
            throw TennisAnalysisError.noHitsDetected
        }
        guard CMTimeCompare(assetDuration, .zero) > 0 else {
            throw TennisAnalysisError.invalidAssetDuration
        }
        let plan = planner.makePlan(hits: hits, assetDuration: assetDuration, options: options)
        guard !plan.keepRanges.isEmpty else {
            throw TennisAnalysisError.noHitsDetected
        }
        return plan
    }
}
```

- [ ] **Step 5: Run video clipper tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis --filter MavioVideoClipperTests
```

Expected: PASS.

- [ ] **Step 6: Run all tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: PASS.

- [ ] **Step 7: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Sources/MavioVideoClipper Tests/MavioVideoClipperTests
git commit -m "feat: export hit interval clipped videos"
```

Expected: commit succeeds.

---

### Task 7: Create Minimal iOS Demo Host

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj/project.pbxproj`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/MavioTennisDemoApp.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/ContentView.swift`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/Info.plist`

- [ ] **Step 1: Create Demo app directories**

Run:

```bash
mkdir -p \
  /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj \
  /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo
```

Expected: directories exist.

- [ ] **Step 2: Create SwiftUI app entry**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/MavioTennisDemoApp.swift`:

```swift
import SwiftUI

@main
struct MavioTennisDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

- [ ] **Step 3: Create Demo content view**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/ContentView.swift`:

```swift
import AVFoundation
import MavioVideoClipper
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedVideoURL: URL?
    @State private var result: VideoClipResult?
    @State private var statusText = "Select a tennis video to begin."
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            List {
                Section("Input") {
                    PhotosPicker(selection: $selectedItem, matching: .videos) {
                        Label("Choose Video", systemImage: "video")
                    }
                    .onChange(of: selectedItem) { _, newValue in
                        Task { await loadSelectedVideo(newValue) }
                    }

                    if let selectedVideoURL {
                        Text(selectedVideoURL.lastPathComponent)
                            .font(.footnote)
                    }
                }

                Section("Action") {
                    Button {
                        Task { await exportClip() }
                    } label: {
                        if isRunning {
                            ProgressView()
                        } else {
                            Label("Analyze & Export", systemImage: "scissors")
                        }
                    }
                    .disabled(selectedVideoURL == nil || isRunning)
                }

                Section("Status") {
                    Text(statusText)
                }

                if let result {
                    Section("Hits") {
                        ForEach(Array(result.detectedHits.enumerated()), id: \.offset) { index, hit in
                            Text("#\(index + 1) \(hit.label) \(hit.timeRange.start.seconds.formatted(.number.precision(.fractionLength(2))))s confidence \(hit.confidence.formatted(.number.precision(.fractionLength(2))))")
                        }
                    }

                    Section("Keep Ranges") {
                        ForEach(Array(result.keepRanges.enumerated()), id: \.offset) { index, range in
                            Text("#\(index + 1) \(range.start.seconds.formatted(.number.precision(.fractionLength(2))))s - \(range.end.seconds.formatted(.number.precision(.fractionLength(2))))s")
                        }
                    }

                    Section("Output") {
                        Text(result.outputURL.path)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Tennis Clipper")
        }
    }

    private func loadSelectedVideo(_ item: PhotosPickerItem?) async {
        result = nil
        guard let item else { return }
        do {
            guard let sourceURL = try await item.loadTransferable(type: URL.self) else {
                statusText = "Unable to load selected video URL."
                return
            }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destination)
            selectedVideoURL = destination
            statusText = "Video ready: \(destination.lastPathComponent)"
        } catch {
            statusText = "Video import failed: \(error.localizedDescription)"
        }
    }

    private func exportClip() async {
        guard let selectedVideoURL else { return }
        isRunning = true
        defer { isRunning = false }

        do {
            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("tennis-clip-\(UUID().uuidString)")
                .appendingPathExtension("mp4")
            let clipper = TennisHitVideoClipper()
            result = try await clipper.exportClippedVideo(
                sourceURL: selectedVideoURL,
                outputURL: outputURL,
                options: .default
            )
            statusText = "Export complete."
        } catch {
            statusText = "Export failed: \(error.localizedDescription)"
        }
    }
}
```

- [ ] **Step 4: Create Info.plist**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>$(DEVELOPMENT_LANGUAGE)</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$(PRODUCT_NAME)</string>
    <key>CFBundlePackageType</key>
    <string>$(PRODUCT_BUNDLE_PACKAGE_TYPE)</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>NSPhotoLibraryUsageDescription</key>
    <string>Select videos for local tennis clipping.</string>
</dict>
</plist>
```

- [ ] **Step 5: Create minimal Xcode project**

Create directory:

```bash
mkdir -p /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj
```

Create `/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj/project.pbxproj` manually with this exact project shape:

- has target name `MavioTennisDemo`,
- has bundle id `com.mavio.tennis.demo`,
- uses `objectVersion = 60`,
- uses one `PBXProject` with `mainGroup`, `productRefGroup`, `targets`, `packageReferences`, and Debug/Release configuration lists,
- uses one `PBXNativeTarget` named `MavioTennisDemo` with `com.apple.product-type.application`,
- includes one `PBXSourcesBuildPhase` containing build files for `MavioTennisDemoApp.swift` and `ContentView.swift`,
- includes one empty `PBXResourcesBuildPhase`,
- includes one `PBXFrameworksBuildPhase` containing a build file for the Swift package product dependency `MavioVideoClipper`,
- references the local package through `XCLocalSwiftPackageReference` with `relativePath = ../../Package.swift`,
- references the package product through `XCSwiftPackageProductDependency` with `productName = MavioVideoClipper`,
- sets `IPHONEOS_DEPLOYMENT_TARGET = 17.0`,
- sets `INFOPLIST_FILE = MavioTennisDemo/Info.plist`,
- sets `PRODUCT_BUNDLE_IDENTIFIER = com.mavio.tennis.demo`,
- sets `SWIFT_VERSION = 5.9`,
- sets `TARGETED_DEVICE_FAMILY = "1,2"`,
- includes file references for `MavioTennisDemoApp.swift`, `ContentView.swift`, `Info.plist`, and product `MavioTennisDemo.app`.

Do not use `xcodegen`, `tuist`, or another external project generator; this machine does not currently provide those tools.

- [ ] **Step 6: Verify Demo project lists**

Run:

```bash
xcodebuild -list -project /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj
```

Expected: lists scheme or target `MavioTennisDemo`.

- [ ] **Step 7: Build Demo for simulator**

Run:

```bash
xcodebuild build \
  -project /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj \
  -scheme MavioTennisDemo \
  -destination 'generic/platform=iOS Simulator'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 8: Commit**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add Demo
git commit -m "feat: add tennis clipper demo app"
```

Expected: commit succeeds.

---

### Task 8: Final Verification and Documentation

**Files:**
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/README.md`
- Create: `/Users/leoqin/Developer/MavioTennisAnalysis/docs/manual-verification.md`

- [ ] **Step 1: Create package README**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/README.md`:

```markdown
# MavioTennisAnalysis

SwiftPM package for local tennis-video analysis and hit-interval clipping.

## Products

- `MavioTennisCore`: shared domain types.
- `MavioTennisAudio`: audio-track ball-hit detection using `BallHitAudioClassifier.mlmodel`.
- `MavioVideoClipper`: hit-based clip planning and video export.

## First-phase workflow

```swift
import MavioVideoClipper

let result = try await TennisHitVideoClipper().exportClippedVideo(
    sourceURL: importedVideoURL,
    outputURL: outputURL
)
```

Default clipping rules:

- remove gaps longer than 5 seconds between detected hits,
- keep 3 seconds before the first hit,
- keep 3 seconds after the last hit,
- keep 1 second around each intermediate hit.

## Build

```bash
swift test
xcodebuild build -project Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj -scheme MavioTennisDemo -destination 'platform=iOS Simulator,name=iPhone 17'
```
```

- [ ] **Step 2: Create manual verification guide**

Create `/Users/leoqin/Developer/MavioTennisAnalysis/docs/manual-verification.md`:

```markdown
# Manual Verification

Use the Demo app for end-to-end validation.

1. Launch `MavioTennisDemo`.
2. Pick a tennis video with an audio track.
3. Tap `Analyze & Export`.
4. Confirm the app reports detected hits.
5. Confirm keep ranges and removed ranges are visible.
6. Open the exported file path from the simulator container or share it from the app when sharing support is added.
7. Confirm the exported video has synchronized audio and video.

Expected behavior:

- Videos without audio show a clear no-audio error.
- Videos with no detected hits show a clear no-hit error.
- Gaps longer than 5 seconds between hits are removed.
- The first hit keeps 3 seconds of leading context when available.
- The last hit keeps 3 seconds of trailing context when available.
```

- [ ] **Step 3: Run full SwiftPM tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: PASS.

- [ ] **Step 4: Build Demo**

Run:

```bash
xcodebuild build \
  -project /Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo/MavioTennisDemo.xcodeproj \
  -scheme MavioTennisDemo \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Inspect git status**

Run:

```bash
git -C /Users/leoqin/Developer/MavioTennisAnalysis status --short
```

Expected: only README/docs changes before commit.

- [ ] **Step 6: Commit docs**

Run:

```bash
cd /Users/leoqin/Developer/MavioTennisAnalysis
git add README.md docs/manual-verification.md
git commit -m "docs: document tennis analysis package"
```

Expected: commit succeeds.

---

## Self-Review

Spec coverage:

- Independent work location is covered by Task 1.
- Multi-target SPM package is covered by Tasks 1 through 4.
- Audio model resource and Bundle.module loading are covered by Task 4.
- Audio track reading and SoundAnalysis detection are covered by Task 5.
- Hit interval clipping rules, including strategy B edge context, are covered by Task 3.
- Video/audio composition export is covered by Task 6.
- Minimal iOS Demo host is covered by Task 7.
- Documentation and verification are covered by Task 8.

Deferred-work scan:

- The plan contains no unresolved marker tokens or deferred implementation steps.
- Task 7 Step 5 specifies the required `project.pbxproj` object graph and verification commands without depending on unavailable external project generators.

Type consistency:

- `TennisHit`, `VideoClipperOptions`, `VideoClipResult`, `TennisAudioHitDetectionOptions`, `ClipPlan`, `HitIntervalClipPlanner`, `VideoCompositionExporter`, and `TennisHitVideoClipper` signatures are introduced before later use.
