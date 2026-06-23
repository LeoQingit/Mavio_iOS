# Mavio Tennis Analysis SPM Design

## Purpose

Build an independent Swift Package Manager workspace at `/Users/leoqin/Developer/MavioTennisAnalysis` for tennis-audio-driven video clipping. The first release will support a complete local workflow: import a video, detect tennis ball-hit sounds from the audio track, remove long gaps between hits, stitch the remaining ranges, and export a clipped video.

The package will be developed outside `/Users/leoqin/Developer/Mavio/mavio_ios` first, then integrated into that app as a local Swift package once the core workflow is stable.

## Scope

The first phase includes:

- A multi-target Swift package named `MavioTennisAnalysis`.
- A lightweight iOS Demo app that consumes the package like the future production app will.
- Audio-based ball-hit detection using `BallHitAudioClassifier.mlmodel`.
- Hit interval planning with a configurable 5-second maximum gap rule.
- Video and audio stitching via `AVMutableComposition`.
- Unit tests for clip planning and model resource loading.

The first phase explicitly excludes:

- Player detection.
- Pose extraction.
- Action classification.
- Vision/audio combined rally analysis.
- Uploading, networking, cloud sync, auth, or backend integration.
- Android model conversion.

## Architecture

Use one independent SwiftPM package with multiple targets rather than one large target or many separate packages.

Planned package structure:

```text
/Users/leoqin/Developer/MavioTennisAnalysis
  Package.swift
  Sources/
    MavioTennisCore/
    MavioTennisAudio/
    MavioVideoClipper/
  Tests/
    MavioTennisCoreTests/
    MavioTennisAudioTests/
    MavioVideoClipperTests/
  Demo/
    MavioTennisDemo.xcodeproj
    MavioTennisDemo/
```

Target responsibilities:

- `MavioTennisCore`: shared domain types such as `TennisHit`, time range helpers, options, results, and errors.
- `MavioTennisAudio`: video audio-track reading, audio format conversion, SoundAnalysis classification, and ball-hit extraction.
- `MavioVideoClipper`: hit-based keep-range planning, removed-range reporting, composition building, and video export.

Future targets can be added without affecting the first-phase clipping feature:

- `MavioTennisVision`
- `MavioTennisAction`
- `MavioTennisRally`

Production apps should depend on `MavioVideoClipper` for this feature, not directly on the model or low-level audio analyzer.

## Public API

The high-level API will be:

```swift
public struct TennisHitVideoClipper {
    public init()

    public func exportClippedVideo(
        sourceURL: URL,
        outputURL: URL,
        options: VideoClipperOptions = .default
    ) async throws -> VideoClipResult
}
```

The lower-level detector API will be:

```swift
public struct TennisAudioHitDetector {
    public init(options: TennisAudioHitDetectionOptions = .default)

    public func detectHits(in videoURL: URL) async throws -> [TennisHit]
}
```

Core domain types:

```swift
public struct TennisHit: Sendable, Equatable {
    public let timeRange: CMTimeRange
    public let confidence: Double
    public let label: String
}

public struct VideoClipResult: Sendable {
    public let outputURL: URL
    public let detectedHits: [TennisHit]
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]
    public let originalDuration: CMTime
    public let outputDuration: CMTime
}
```

`MavioVideoClipper` may expose a pure planning component for tests and diagnostics:

```swift
public struct HitIntervalClipPlanner {
    public init()

    public func makeKeepRanges(
        hits: [TennisHit],
        assetDuration: CMTime,
        options: VideoClipperOptions
    ) -> [CMTimeRange]
}
```

## Detection Flow

Audio detection will use the latest `BallHitAudioClassifier.mlmodel` from `/Users/leoqin/Developer/TennisAnalysisKit/TennisAnalysisKit/TennisAnalysisKit/Models/BallHitAudioClassifier.mlmodel`.

The package will include the model as a SwiftPM resource:

```swift
.target(
    name: "MavioTennisAudio",
    dependencies: ["MavioTennisCore"],
    resources: [
        .process("Resources/Models")
    ]
)
```

The model will be loaded with `Bundle.module`, not the generated `BallHitAudioClassifier` Swift wrapper:

```swift
let modelURL = Bundle.module.url(
    forResource: "BallHitAudioClassifier",
    withExtension: "mlmodelc"
)
let model = try MLModel(contentsOf: modelURL, configuration: MLModelConfiguration())
```

The detection pipeline:

```text
AVURLAsset
  -> AVAssetReader audio track output
  -> CMSampleBuffer
  -> AVAudioPCMBuffer
  -> AVAudioConverter to mono Float32
  -> SNAudioStreamAnalyzer
  -> SNClassifySoundRequest
  -> [TennisHit]
```

Default detection options:

```text
confidenceThreshold = 0.75
windowDuration = 0.5s
overlapFactor = 0.25
targetSampleRate = 16000 Hz
```

The target sample rate is 16000 Hz because the model metadata declares `sampleRate = 16000`. This intentionally corrects the 16600 Hz constant seen in the existing `TennisAnalysisKit` source.

## Clipping Rules

Default clipping options:

```text
maxSilentGap = 5.0s
hitPaddingBefore = 1.0s
hitPaddingAfter = 1.0s
leadingContext = 3.0s
trailingContext = 3.0s
minimumKeptSegmentDuration = 0.5s
```

Rules:

1. Sort hits by start time.
2. Expand each hit by `hitPaddingBefore` and `hitPaddingAfter`.
3. Apply fixed edge context:
   - First keep range starts at `max(0, firstHit.start - leadingContext)`.
   - Last keep range ends at `min(assetDuration, lastHit.end + trailingContext)`.
4. Merge adjacent expanded ranges if their gap is `<= maxSilentGap`.
5. If adjacent expanded ranges have a gap `> maxSilentGap`, remove that middle gap.
6. Drop keep ranges shorter than `minimumKeptSegmentDuration`.
7. If no hits are detected, throw `noHitsDetected` and do not export a clipped video.

Example:

```text
source: 0s...60s
hits: 10s, 18s, 40s
leadingContext: 3s
trailingContext: 3s
hit padding: 1s

keep:
7s...19s
39s...43s
```

Removed ranges will be calculated as the complement of keep ranges within the source duration so the Demo and future app can show what was cut.

## Export Flow

`VideoCompositionExporter` will:

- Load the source `AVURLAsset`.
- Read the first video track and first audio track.
- Create an `AVMutableComposition`.
- Insert each keep range into new video and audio composition tracks at a continuous timeline cursor.
- Export using `AVAssetExportSession`.
- Return `VideoClipResult`.

If the source video has no audio track, the detector throws a clear audio-track error. If it has video but no exportable track, the exporter throws a clear export error.

## Demo Host

The Demo app will live under:

```text
/Users/leoqin/Developer/MavioTennisAnalysis/Demo/MavioTennisDemo
```

The Demo app will depend only on `MavioVideoClipper`.

Demo capabilities:

- Pick or import a video.
- Show original video path and duration.
- Run detection and export.
- Show detected hits with start, end, label, and confidence.
- Show keep ranges and removed ranges.
- Preview or share the exported video.

The Demo app is an integration and manual-verification host, not a production UI.

## Testing

Tests are split by target:

- `MavioTennisCoreTests`: domain types and time-range helper behavior.
- `MavioTennisAudioTests`: model resource loading and option validation. Fixture video tests can be added later.
- `MavioVideoClipperTests`: pure `HitIntervalClipPlanner` behavior, including:
  - dense hits merge when gaps are within 5 seconds,
  - long gaps are removed,
  - leading and trailing context are applied,
  - keep ranges are clamped to asset duration,
  - no-hit inputs produce an error at the high-level clipper boundary.

Large real tennis videos should not be committed to the test repository in phase one.

## Integration Plan

The first implementation will happen in `/Users/leoqin/Developer/MavioTennisAnalysis`.

After the package and Demo are stable, `/Users/leoqin/Developer/Mavio/mavio_ios` will add the package as a local dependency and call:

```swift
import MavioVideoClipper

let result = try await TennisHitVideoClipper().exportClippedVideo(
    sourceURL: importedVideoURL,
    outputURL: destinationURL
)
```

The current `mavio_ios` network framework work remains independent and should not block this local media-processing package.

## Open Decisions

All first-phase decisions are fixed:

- Work location: independent `/Users/leoqin/Developer/MavioTennisAnalysis` directory.
- Development shape: SwiftPM package plus minimal iOS Demo host.
- First phase scope: audio hit detection and hit-interval video clipping only.
- Edge trimming policy: fixed leading/trailing context.
- Minimum platform: iOS 17.

