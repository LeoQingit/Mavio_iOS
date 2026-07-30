# iOS Launch Screen Design

## Status

Approved for implementation. The product and visual decisions in this document were confirmed before implementation; there are no open decisions.

## Source of truth

- Lanhu project: `Volosophy`
- Design index: `42`
- Design name: `启动页`
- Design id: `5c0ab847-46b1-4c28-ab68-9152d9139da3`
- Lanhu design analysis and slice inspection were both run on 2026-07-16.
- The design contains two slices: `背景` and `Frame 2`.
- `背景` is the same remote resource used by the existing login-registration design. The app must reuse `login_registration_background`; it must not add a duplicate launch background asset.
- `Frame 2` is the complete green symbol plus white VOLOSOPHY wordmark. Its logical size is 154 pt × 112 pt, with exact iOS raster sizes of 154×112, 308×224, and 462×336 pixels.
- The Lanhu 375×812 composition places the logo visually around x=110, y=304. Those absolute coordinates are reference-only. The approved cross-device rule below is authoritative.

## Selected approach

Use two visually identical launch layers:

1. A native static iOS launch storyboard covers process cold start before SwiftUI exists.
2. A SwiftUI launch overlay renders the same background and logo during the first SwiftUI frame, remains visible for at least 600 ms, then is removed without animation once the existing root route is ready.

Native-only was rejected because it cannot guarantee visual continuity while SwiftUI constructs the root hierarchy. SwiftUI-only was rejected because it cannot cover the system launch interval. No custom launch framework or dependency is needed.

## Visual contract

Both native and SwiftUI layers must render the same composition:

- Use a fixed dark presentation independent of the device light/dark setting.
- Paint black behind all image content as a fallback.
- Reuse `login_registration_background` as a resizable aspect-fill image, pin it to the full screen, clip overflow, and ignore safe areas.
- Add one semantic image asset for the complete launch logo. It must contain the approved 1x/2x/3x PNGs and must not be reconstructed with text or multiple approximate assets.
- Render the logo at exactly 154 pt × 112 pt without distortion.
- Position the logo center at:
  - `x = fullScreenWidth / 2`
  - `y = fullScreenHeight / 2 - 40 pt`
- “Full screen” includes the status bar and Home Indicator regions. Safe-area geometry must not be used as the positioning basis.
- The same formula applies in portrait and landscape. Landscape has no alternate layout.
- Background content continues to aspect-fill and crop when orientation or screen size changes; the logo remains 154×112.
- The system owns the real status bar and Home Indicator. Neither may be embedded in an image or drawn by the app.
- Launch-time status bar content is light/white. Status-bar configuration must be the smallest platform configuration that achieves this and must not unintentionally restyle unrelated screens.

## Native launch layer

- Add a static `LaunchScreen.storyboard` (or the exact platform-equivalent static launch mechanism if project inspection proves it can express the same constraints).
- Root background is fixed black/dark.
- Background image view uses `login_registration_background`, aspect fill, clipping, and four edge constraints to the full root view.
- Logo image view uses the complete semantic launch logo, aspect fit, width 154, height 112, center X 0, and center Y -40 relative to the full root view.
- Do not add fake status-bar or Home Indicator layers.
- Both Debug and Release target configurations must reference the native launch screen through their effective Info.plist configuration.
- The storyboard and both assets must be compiled into the app resources.

## SwiftUI launch layer

- Add a small, independent SwiftUI view responsible only for the launch composition.
- Use full-screen geometry rather than safe-area geometry to calculate the logo center.
- The SwiftUI background, crop mode, logo asset, dimensions, and offsets must match the native layer exactly.
- Present this view above the existing `ContentView`; construct the existing root hierarchy normally behind it.
- Start the minimum-display clock when the mounted SwiftUI overlay begins its presentation task.
- Remove the overlay only after both conditions have completed: the next available MainActor turn after the synchronous root route is established, and a 600 ms minimum display interval.
- Use a non-blocking monotonic async clock for the 600 ms interval. Do not block the main thread, use `asyncAfter` or a timer, or add a readiness network request.
- Disable transition and implicit animation when the overlay is removed.
- The presentation state is process-scoped and consumed once. Returning from background to foreground must not present it again.
- Do not reset the gate from `scenePhase`.

## Routing and behavior invariants

- `ContentView` remains the authority for authentication/main routing.
- Existing debug routing through `MAVIO_DEBUG_SHOW_MAIN` remains unchanged.
- The launch feature must not change authentication state, login state, navigation destinations, or final root-page selection.
- No network request, loading text, progress indicator, control, interaction, special VoiceOver behavior, or Dynamic Type behavior is added.
- No remote Lanhu URL may remain in source code, asset metadata, storyboards, plist files, tests, specs, or other committed repository content.
- Only iOS is in scope. Android is unchanged.

## Asset contract

- Semantic asset name: `launch_volosophy_logo`.
- Required files:
  - `launch_volosophy_logo.png`: 154×112 pixels, 1x
  - `launch_volosophy_logo@2x.png`: 308×224 pixels, 2x
  - `launch_volosophy_logo@3x.png`: 462×336 pixels, 3x
- Each file must be byte-identical to the corresponding approved Lanhu download response obtained with the required Lanhu Referer header.
- `Contents.json` declares universal 1x, 2x, and 3x entries.
- `login_registration_background.imageset` remains the only background asset used by both login-registration and launch UI.

## Test and verification contract

Automated regression coverage must prove:

- The semantic logo asset name and all three declared iOS scales.
- Exact logo raster dimensions and approved-download byte identity.
- No duplicate launch background resource exists and both launch layers use `login_registration_background`.
- Native launch storyboard is compiled and referenced by both Debug and Release effective Info.plists.
- Native background uses aspect fill, clipping, and full-root edge constraints.
- Native logo constraints are 154×112, center X 0, and center Y -40.
- SwiftUI uses the same asset names, background fill/crop behavior, logo dimensions, and full-screen center formula.
- The SwiftUI gate presents once per process, remains visible for at least 600 ms from the start of its mounted presentation task, does not reset on foreground activation, and dismisses without animation.
- Gate timing tests use an injected clock/sleeper so the suite does not wait for wall-clock time.
- Existing auth/main route selection remains unchanged.
- Portrait 375×812 yields a logo center of (187.5, 366), while larger portrait and landscape sizes follow the same formula.
- A generic iOS Simulator Debug build succeeds.

Visual verification must include:

- Cold-start screenshots on a 375×812 simulator and at least one larger full-screen simulator.
- A landscape launch/SwiftUI-layer check using the same center formula.
- Native launch to SwiftUI overlay continuity, with no white flash, black flash, background jump, logo size jump, or animation.
- If Leo's iPhone is online, build, install, and cold-launch on the device for human visual acceptance.

## Acceptance criteria

- The cold-start first frame is the approved dark background plus complete logo.
- Native LaunchScreen and SwiftUI launch overlay are visually continuous.
- On 375×812, the logo is 154×112, horizontally centered, and centered 40 pt above the full-screen center.
- Other portrait sizes and landscape use the same responsive formula without stretching the logo.
- On fast launches, the SwiftUI layer remains visible for at least 600 ms so the brand mark is perceptible instead of flashing; slower root preparation remains authoritative and is never shortened.
- Foreground resume does not replay the launch layer, and routing is unchanged.
- The implementation contains no remote Lanhu URL, duplicate background asset, network behavior, or unrelated platform work.
- Automated checks and independent reviews pass before human visual acceptance is requested.
