# Align the iOS Home content state with the Lanhu design

Status: complete
Type: AFK
Priority: P2

## Source

- Lanhu artboard: `Home（Your Sessions）`
- Artboard ID: `2b5ec179-788d-9225-6b96-893ca9ec3a8b`
- Device scale: `iOS @1x`

## What to build

When Home has at least one session, render the dedicated content-state header
layout from the supplied Lanhu artboard. Keep the empty-state Home layout
unchanged.

## Acceptance criteria

- [x] The hero and `Volosophy Rally Clipping  Free Forever` tagline are hidden
      only when at least one session exists.
- [x] The content-state title is horizontally padded by 24pt, left aligned,
      and starts 32pt below the navigation header.
- [x] The content-state title remains Sansation Bold 26pt with its existing
      gradient, but uses the design's automatic line height rather than the
      empty-state 6pt line spacing.
- [x] The content-state subtitle starts 14pt below the title, is left aligned,
      uses Inter Regular 12pt, automatic line height, and 50% white.
- [x] The content-state subtitle copy remains:
      `Upload a tennis video.\nWe will remove the empty space between each point.`
- [x] The upload button starts 30pt below the content-state subtitle; the
      existing 16pt button gap and 24pt sessions-section gap remain unchanged.
- [x] The empty state keeps its hero, centered title, tagline, centered
      subtitle, and existing spacings.
- [x] Focused tests cover both state-specific metric/style decisions.
- [x] Camera and recording files are unchanged.

## Verification

Run the focused Home UI unit tests and a generic iOS Simulator build/test gate.

Verified with:

```text
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests/testHomeMetricsMatchDesignSpec \
  -only-testing:MavioTests/MavioUITests/testHomeHeaderLayoutKeepsEmptyStateAndMatchesContentStateDesign

** TEST SUCCEEDED **
```

## Blocked by

None.
