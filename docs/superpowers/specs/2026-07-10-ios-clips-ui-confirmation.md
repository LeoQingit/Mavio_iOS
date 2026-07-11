# iOS Clips UI Confirmation Ledger

This document is the implementation gate for the iOS Clips experience. Clips UI code must not be written until every semantic and visual row is explicitly confirmed by the user.

## Source Designs

| State | Lanhu design ID | Status |
| --- | --- | --- |
| Primary Clips review | `d10dcd80-9f2c-46b4-aada-9f65039122ae` | Semantic and visual review in progress |
| Full original-video overlay | `699b18b2-c756-40d4-bc10-f09d3e97a943` | Semantic and visual confirmation complete |
| No clips selected | `7347437e-7cab-4411-8497-9691cb3f4fbb` | Semantic and visual review pending |
| Some clips selected | `e88c864f-60aa-4ff9-9d23-4021bb2dde85` | Semantic and visual review pending |
| All clips selected | `975ec2db-5238-4cfe-8fef-2061c0bea885` | Semantic and visual review pending |
| Saved to Photos confirmation | `ee386088-25dc-4ec5-a1c7-55572fd414c8` | Semantic and visual review pending |
| Single-clip playback overlay | `280a0820-cb11-4115-8681-009cfdd46458` | Semantic and visual review pending |
| Playback-speed menu | `e7b1e024-2604-4f37-8e51-8d408711d637` | Semantic and visual review pending |

## Binding Rules

- Every control, component, view, and visible state requires an explicitly confirmed meaning.
- Every visible parameter requires an explicitly confirmed iOS point/color/font/effect value.
- Lanhu's `187.5 x 406` metadata and half-scale annotations are not implementation values unless the user explicitly confirms them as such.
- Screenshot scaling, proportional conversion, interpolation, visual estimation, and deriving an unknown value from another value are prohibited.
- An unconfirmed row blocks Clips UI implementation.

## Confirmed Semantics

### Watch Original

- `Watch original` is an actionable button on the primary Clips page.
- Tapping it presents a full-screen overlay above the current Clips page; it does not push a new navigation destination.
- The underlying Clips page remains in place and is blurred and darkened while the overlay is visible.
- The overlay plays the complete original source video rather than the currently selected clip range.
- Closing the overlay restores the previously selected clip and its paused playback position.
- At rest, the underlying Clips page uses an 8pt Gaussian blur while the full original-video overlay is visible.
- At rest, a pure black scrim with 0.45 opacity appears above the blurred Clips page and below the full original-video overlay content.
- Tapping the blurred background does not dismiss the overlay.
- The video-player body is not draggable and has no drag-to-dismiss gesture.
- A dedicated close button is placed below the video view. The vertical clear gap from the video view's bottom edge to the close button's visible outer-frame top edge is exactly 20pt.
- The close button is icon-only, uses the existing `icon_close` asset, and displays no text label.
- The close button's visible frame and hit target are both fixed at 44 x 44pt.
- `icon_close` renders at a fixed 24 x 24pt and is centered horizontally and vertically inside the button.
- The 44 x 44pt button background is fully transparent, with no fill, border, shadow, or visible corner shape. Only the white `icon_close` asset is visible.
- The close button's horizontal center is exactly aligned with the video view's horizontal center.
- The close button uses a plain visual style. Pressing it does not scale the icon, change icon opacity, or add a highlighted background.
- Closing uses `.easeInOut(duration: 0.20)`. In one animation transaction, overlay-content opacity changes from 1 to 0, scrim opacity changes from 0.45 to 0, and background blur changes from 8pt to 0. Position and scale do not change.
- After that close animation completes, the prior selected clip and paused playback position are restored.
- Presenting uses `.easeInOut(duration: 0.20)`. In one animation transaction, overlay-content opacity changes from 0 to 1, scrim opacity changes from 0 to 0.45, and background blur changes from 0 to 8pt. Position and scale do not change.
- At presentation start, the full original video seeks to 00:00. Playback begins only after the 0.20-second presentation animation completes.
- The full-original overlay uses the fixed title `Full Video`.
- Its trailing metadata uses the exact original-asset duration followed by the fixed text `| Original footage`.
- The metadata duration and the player's end-time label always use the same exact duration value; the metadata is not rounded to a whole minute.
- Time formatting is shared across overlay metadata and player labels: durations below one hour use `m:ss`; durations at or above one hour use `h:mm:ss`. Whole displayed seconds are floored, not rounded. Minutes and seconds are zero-padded where required; hours are not padded.
- The player's leading time label is the absolute current position in the full original source. It starts at 0:00, updates during playback, immediately reflects a scrub target, uses the shared formatter, and never switches to clip-relative time.
- White segments on the full-original progress track represent analyzed active ranges; dark gaps represent dead time.
- The full-original track remains continuously playable and seekable across the entire source duration. Segment graphics are informational and never constrain seek or playback.
- Active-range geometry is proportional to source time: `x = range.start / video.duration * track.width` and `width = range.duration / video.duration * track.width`. Active ranges are not rendered as equal-width units.
- Active ranges have a minimum visible width of 1pt: `displayWidth = max(proportionalWidth, 1pt)`. Their leading position remains tied to the true proportional start time.
- If a minimum-width segment would cross the track's trailing edge, its displayed origin is clamped with `displayX = min(proportionalX, trackWidth - displayWidth)` so the entire segment remains inside the track.
- At the end of full-original playback, the player pauses, seeks to 00:00, and remains paused. The next play action starts from 00:00.
- The leading player control toggles playback. Paused state shows a local play asset; playing state shows a local pause asset. Neither state may use an SF Symbol.
- The user permits a temporary pause placeholder during development. This is not an approved final visual asset and must be replaced before final Clips visual acceptance.
- The temporary pause placeholder is SF Symbol `pause.fill`. It uses the same confirmed visual size and color as the play asset, is not added as a final asset constant, and must be replaced by the final local asset.
- Play and pause visuals use a fixed 14 x 14pt frame.
- Play and pause visuals use #FFFFFF at 100% opacity. The temporary pause symbol uses template rendering with the same white color.
- The 14 x 14pt play/pause visual is positioned with its left edge exactly 12pt from the player view's left edge and its bottom edge exactly 12pt from the player view's bottom edge.
- The play/pause hit target is a transparent 22 x 22pt frame centered on the 14 x 14pt visual. It adds no visible background, remains fully inside the player view, and has exactly 8pt between its left and bottom edges and the corresponding player edges.
- The current-time and total-duration labels share one style: Inter Regular at 11pt with an exact 12pt line height, #FFFFFF at 100% opacity, zero letter spacing, one line, and no font scaling.
- The current-time label begins exactly 8pt after the play/pause visual's right edge and is vertically center-aligned with that visual.
- The total-duration label's right edge is exactly 12pt from the player view's right edge. It is vertically center-aligned with the play/pause visual and current-time label, uses its intrinsic full formatted-text width, and never truncates.
- The progress track begins exactly 8pt after the current-time label's reserved frame and ends exactly 8pt before the total-duration label. Both time labels remain fully visible.
- The progress-track origin, trailing edge, and width are resolved once when the full-original overlay is presented and remain fixed for that presentation. Changes in the current-time string must never resize or shift the track in real time.
- When the overlay is presented, the app measures every formatted timestamp possible from 00:00 through the video's floored total duration using the confirmed Inter Regular 11pt style. The maximum measured width becomes the current-time label's fixed-width frame for that presentation. Current text is leading-aligned within that frame, and neither playback nor scrubbing triggers another layout measurement.
- The progress track has a fixed 14pt visual-layout height and shares the same vertical center line as the play/pause visual and both time labels, with no additional vertical offset. This visual height does not define the track's interactive hit target, which requires separate confirmation.
- Active-range and dead-time segment strips all use a fixed 8pt height, are vertically centered within the 14pt progress-track visual container, and vary only in horizontal origin and width.
- Active-range segments use #FFFFFF at 100% opacity. Dead-time segments use `rgba(29, 29, 29, 0.40)`. These colors express active-versus-dead-time semantics only and do not change before or after the playback thumb.
- Active-range and dead-time ranges continuously cover the track according to their actual source-time intervals. Adjacent ranges meet directly with no fixed spacing, and no artificial gap may alter the proportional time mapping.
- The complete 8pt-high segment strip is clipped to one outer shape with a 3pt corner radius. Only the track's leading and trailing outer ends are rounded; internal active/dead-time boundaries remain square.
- The scrubber thumb has a fixed 14 x 14pt circular frame. Its center lies on the 8pt segment strip's center line, so it extends 3pt above and below that strip while remaining fully inside the 14pt track visual container.
- The scrubber thumb is composed of three stacked solid circles rather than a simplified stroke: a bottom 14pt-diameter `rgba(255, 255, 255, 1)` circle, a middle 12pt-diameter `rgba(30, 30, 30, 1)` circle, and a top 10pt-diameter `rgba(255, 255, 255, 1)` circle.
- All three thumb circles are exactly concentric. No separate border, shadow, or glow is added, and their size, color, and opacity remain unchanged while pressed, dragged, and released.
- The thumb center maps directly to source time with `track.minX + (currentTime / duration) * track.width`. At 00:00 the center lies on the track's leading edge and the 14pt thumb extends 7pt into the left 8pt label gap; at total duration it behaves symmetrically at the trailing edge. The center is not inset or clamped by the thumb radius.
- The scrubber thumb has a transparent 22 x 22pt gesture hit target that remains concentric with the 14pt visual. A scrub can begin only when the gesture starts inside this hit target, and the target provides no additional visual feedback.
- The track background consumes pointer events across exactly the fixed track width and a transparent 22pt-high region centered on the track. Outside the thumb hit target, a track tap has no visual response and does not seek, change playback, or toggle control visibility.
- The bottom control-background layer is fixed at 52pt high, bottom-aligned, and always covers the player's complete responsive width rather than using a fixed screen width.
- Its gradient colors are `Color(red: 0.11, green: 0.11, blue: 0.11, opacity: 0)` at location 0 and `Color(red: 0.11, green: 0.11, blue: 0.11, opacity: 1)` at location 1. The gradient starts at `(0.5, 0)` and ends at `(1, 1)`.
- The gradient lies above the video pixels and below the controls, and is clipped by the player's 12pt shape. Tapping an uncovered part of this gradient is treated exactly like tapping the video body and toggles control visibility; individual controls retain event priority and do not propagate their taps to that toggle.
- The 52pt gradient is part of the complete control-visibility set. It fades between opacity 1 and 0 together with the controls using the confirmed `.easeInOut(duration: 0.20)` opacity-only transition. When the hide animation completes, the gradient and controls disable hit testing while the video-body tap target remains available to show them again.
- The current-time and total-duration labels do not participate in hit testing. Tapping their visible positions falls through to the video-body tap target and toggles the complete in-player control set. The play/pause button, track background, and thumb continue to intercept events according to their confirmed rules.
- Video-image taps hide and show only the in-player control set: the 52pt gradient, play/pause button, both time labels, segment track, and scrubber thumb. The `Full Video` title row, video image itself, and below-player close button remain visible and do not participate in this control-visibility toggle.
- Active/dead-time segment strips render below the complete three-circle scrubber thumb. No strip may cover any part of the thumb, and crossing a segment boundary does not change the thumb's color or opacity.
- During normal playback, the current-time label and thumb consume the same AVPlayer time snapshot at 30Hz. Thumb position changes have no implicit animation, easing, or spring. Periodic updates stop while paused; while scrubbing, the gesture directly drives both the label and thumb.
- During an active scrub, horizontal gesture positions are clamped to the track's leading and trailing edges, mapping respectively to 00:00 and total duration. The thumb center never leaves those edges, and moving the finger back inside resumes direct horizontal mapping without cancelling the gesture.
- Once a scrub starts inside the thumb's 22 x 22pt hit target, it remains active until release or system cancellation regardless of vertical finger distance from the track. Only the horizontal coordinate drives progress, and vertical departure never toggles control visibility.
- The scrub gesture has a 0pt minimum movement threshold. Touch-down inside the thumb hit target immediately records prior playback state and pauses. Releasing without movement preserves the same target time, then resumes only if playback was active before touch-down.
- If iOS cancels an active scrub, the player keeps the last valid drag target, performs the same zero-tolerance exact seek as a normal release, and restores the pre-scrub playback state only after seek completion. It does not revert to the pre-drag position, and controls remain visible.
- The Clips flow is portrait-only, including the full-original overlay. Device rotation does not switch this UI into landscape. Leaving the Clips flow restores the app's pre-existing orientation support; no landscape layout may be inferred in this implementation batch.
- The full-original overlay keeps the system status bar visible with light content. Status-bar text and symbols remain above the app blur and scrim and do not participate in their opacity animation, while the application content behind the status-bar region is still blurred and darkened.
- The system Home Indicator remains visible in white above the app blur and scrim. It does not hide with in-player controls and does not participate in the overlay opacity animation.
- The Clips page begins preloading the local original video before the full-original overlay is requested. Tapping `Watch original` still starts the 0.20-second presentation immediately. Until AVPlayer is ready, the player content is solid #000000, title and controls remain visible at 00:00, and no spinner, HUD, or toast is added. Autoplay begins only after both player readiness and presentation-animation completion.
- If the app resigns active or enters the background during full-original playback, playback pauses at the current position and controls become visible using the confirmed 0.20-second fade. Returning to the foreground keeps the overlay open at that position and paused; only an explicit play-button action resumes.
- Phone/Siri-style audio interruptions and wired/Bluetooth output disconnections pause full-original playback, preserve its position and overlay, and show controls. Playback never auto-resumes when the interruption ends or a route returns; the user must explicitly press play.
- Full-original playback uses the source video's audio track with `AVAudioSession.Category.playback` and `.moviePlayback`, does not mix with other-app audio, and remains audible when the hardware silent switch is enabled. The app still pauses on background entry and does not provide background playback.
- The full-original overlay exposes only play/pause, current time, the draggable full-source segmented track, total duration, and the below-player close button. It provides no speed, mute, volume, download, delete, stitch, AirPlay, Picture in Picture, or system-full-screen control.
- If original-video failure is known before presentation, the overlay does not open. If failure arrives after presentation, the overlay closes with its confirmed 0.20-second animation. Both paths preserve and restore the prior selected clip and paused position, then show a system Alert on Clips with title `Unable to Play Video`, message `The original video is unavailable.`, and one `OK` action. No custom failure view or automatic retry is added.
- All full-original-overlay typography uses the confirmed fixed point sizes and weights. Dynamic Type and the system Bold Text setting do not alter typography or layout. This implementation batch adds no VoiceOver-specific semantics.
- Player controls are not permanently visible. A single tap on the video image hides the visible controls.
- A subsequent single tap on the video image restores all controls. Video-image taps toggle the complete control set; taps on individual controls do not toggle control visibility.
- Controls never hide on a timer. Visibility changes only in response to an explicit video-image tap.
- Control visibility transitions use `.easeInOut(duration: 0.20)` and opacity only. Hidden controls disable hit testing; no control changes position or scale.
- On initial presentation, the complete player-control set is visible.
- When full-original playback reaches the end, controls automatically become visible using the confirmed 0.20-second ease-in-out opacity transition before the player remains paused at 00:00.
- Scrubbing records whether playback was active, pauses at drag start, updates seek target and the leading time label during dragging, and spans the full source range from 00:00 through duration.
- On scrub release, playback resumes only if it was active before scrubbing; otherwise the player remains paused.
- Tapping the progress track does not seek. Seeking is available only by dragging the scrubber thumb.
- A track-background tap is consumed by the control and has no visual response; it does not seek, change playback state, or toggle control visibility.
- During scrubbing, AVPlayer may use nearby keyframes for responsive preview while UI time and thumb position follow the gesture exactly.
- On release, the player performs a zero-tolerance seek to the final target. Only after that exact seek completes does it restore the pre-scrub playback state.
- Full-original video content uses Aspect Fit inside the player view. It preserves the entire source frame and aspect ratio with no cropping or stretching.
- Aspect-Fit letterbox regions use #000000 at 100% opacity.
- The complete player view uses a fixed 12pt corner radius and clips video content, black letterbox regions, and the bottom control layer to that same shape.
- The full-original player has 24pt horizontal screen margins and a responsive width of `screenWidth - 48pt`; it has no fixed width.
- Player height uses the fixed design-container ratio 327:177: `height = round(playerWidth * 177 / 327)`. Positive values use ordinary nearest-whole-point rounding. Source-video aspect ratio does not change the container ratio.
- Adding the close button does not move the existing title row or player vertically. It only appends a 20pt gap and the 44pt close button below the player.
- The player's vertical center is `screenHeight / 2` using the full screen bounds, not the safe-area frame. The close button does not affect this anchor.
- The vertical clear gap from the title row's visible-content bottom edge to the player view's top edge is exactly 16pt.
- The `Full Video` title's left edge is inset 8pt from the player view's left edge. The trailing `duration | Original footage` metadata's right edge is inset 8pt from the player view's right edge.
- The title and trailing metadata share one horizontal row, use flexible space between them, and are vertically center-aligned.
- The `Full Video` title uses Inter Medium at 15pt with an exact 18pt line height, #FFFFFF at 100% opacity, zero letter spacing, and a single line.
- The trailing `duration | Original footage` metadata uses Inter Regular at 11pt with an exact 14pt line height, #727285 at 100% opacity, zero letter spacing, and a single line.
- The shared title-row container has a fixed height of 18pt and no additional vertical padding. The title fills that line height, the 14pt metadata line is vertically centered within it, and the container's bottom edge is exactly 16pt above the player view.
- Activating the close button ends full-original playback, closes the overlay, and restores the prior selected clip and paused position.

## Open Semantic Decisions

- Remaining component and state semantics listed in Source Designs.

## Superseded Decisions

- On 2026-07-11, the user cancelled the complete drag-to-dismiss design, including two-dimensional dragging, the 37%-of-screen threshold, distance-linked blur and scrim changes, return spring, and release-position opacity fade. None of those parameters may be implemented.

## Visual Parameter Gate

The confirmed full-original-overlay parameters above are approved. Each remaining state will receive an explicit table covering canvas/safe area, hierarchy, dimensions, coordinates, spacing, typography, colors, borders, radii, shadows, blur, opacity, clipping, scrolling, animation, assets, and dynamic-content rules.
