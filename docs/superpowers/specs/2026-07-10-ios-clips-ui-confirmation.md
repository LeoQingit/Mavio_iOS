# iOS Clips UI Confirmation Ledger

This document is the implementation gate for the iOS Clips experience. Clips UI code must not be written until every semantic and visual row is explicitly confirmed by the user.

## Source Designs

| State | Lanhu design ID | Status |
| --- | --- | --- |
| Primary Clips review | `d10dcd80-9f2c-46b4-aada-9f65039122ae` | Semantic and visual review in progress |
| Full original-video overlay | `699b18b2-c756-40d4-bc10-f09d3e97a943` | Semantic and visual confirmation complete |
| No clips selected | `7347437e-7cab-4411-8497-9691cb3f4fbb` | State semantics confirmed; detailed review pending |
| Some clips selected | `e88c864f-60aa-4ff9-9d23-4021bb2dde85` | State semantics confirmed; detailed review pending |
| All clips selected | `975ec2db-5238-4cfe-8fef-2061c0bea885` | State semantics confirmed; detailed review pending |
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

### Primary Clips Page

- The navigation back button always returns to the Home root, whether Clips was entered after analysis completion or reopened from a Home Session. It clears the active Upload/Clips navigation path rather than revealing the completed Upload page, pauses playback, persists the selected clip and playback position, and neither deletes nor reanalyzes the Session.
- The iOS leading-edge interactive back gesture remains enabled. Completing it performs the same Home return, pause, and persistence as the back button; cancelling it leaves Clips and playback state unchanged. It never reveals the completed Upload page.
- Clips reuses the approved Upload navigation geometry: a fully transparent 54pt bar beginning at the top safe-area bottom, with no title, separator, or shadow. Its 44 x 44pt back target is vertically centered; the local `icon_nav_back` renders at 20 x 20pt with its visible left edge exactly 24pt from the screen edge.
- The navigation segmented control always shows `Clips` and `Summary`, enters with `Clips` selected, and keeps Clips content visible. Summary is a disabled visual placeholder in this batch: it does not switch, navigate, animate, or respond to horizontal swipes.
- The segmented control has a fixed 198 x 36pt outer frame, is horizontally and vertically centered within the 54pt navigation bar, and does not stretch on wider screens.
- Its outer capsule uses `rgba(32, 32, 38, 1)` with an 18pt corner radius, no border, shadow, or blur, and clips its contents to that shape.
- The selected `Clips` segment has a fixed 96 x 32pt frame, begins 2pt from the outer capsule's leading edge, is vertically centered with 2pt top and bottom insets, and uses a 16pt corner radius without changing the 198pt outer frame.
- The selected segment uses a solid `rgba(216, 216, 216, 1)` fill with no border, shadow, blur, or gradient.
- Both labels use Inter Semi Bold at 13pt with an exact 16pt line height, zero letter spacing, one line, and fixed sizing. `Clips` uses `rgba(12, 12, 16, 1)` and `Summary` uses `rgba(114, 114, 133, 1)`.
- Summary remains disabled and cannot trigger a state change in this batch, but the segmented control is implemented as a reusable component with selected-segment movement capability for future enablement. The current Clips page renders only its initial leading selection state.
- When future-enabled Summary is selected, the 96 x 32pt selected segment ends 2pt from the outer capsule's trailing edge, at x = 100pt relative to the capsule, for a total 98pt horizontal translation. Its vertical position, size, and corner radius remain unchanged throughout.
- Future selected-segment movement uses `.easeInOut(duration: 0.20)` and changes horizontal position only, with no spring, overshoot, opacity, size, corner-radius, or color change on the segment itself.
- When switching is future-enabled, the selected label uses `rgba(12, 12, 16, 1)` and the unselected label uses `rgba(114, 114, 133, 1)`. Both color changes run concurrently with the selected-segment movement using the same 0.20-second ease-in-out; font, size, position, and opacity remain fixed. This batch renders only the confirmed initial colors.
- Relative to the 198 x 36pt capsule, the Clips label center is `(50pt, 18pt)` and the Summary label center is `(148pt, 18pt)`. Labels never move; the selected segment's center aligns with the corresponding fixed label center at each endpoint.
- The 54pt navigation bar remains fixed. Your clips summary, source timeline, player card, All clips header, and all clip rows share one vertical ScrollView; the All clips header is not sticky, no nested list scroll view is used, and the scroll indicator is hidden.
- The visible top edge of `Your clips` is exactly 12pt below the navigation bar. Main scrolling content uses 24pt screen margins on both sides unless an individual child receives a separately confirmed inset, and content does not underlap the navigation bar.
- The `Your clips` heading uses Inter Medium at 14pt with an exact 17pt line height, `rgba(255, 255, 255, 1)`, zero letter spacing, one fixed-size line, and aligns to the 24pt main-content leading edge.
- The duration beneath `Your clips` is the summed duration of all currently effective clip ranges, not original-video duration. It recomputes after deletion, uses `m:ss` below one hour and `h:mm:ss` at or above one hour with displayed seconds floored, and shows `0:00` when no effective clips remain.
- Review reduction is calculated from precise unformatted durations as `(originalDuration - effectiveClipDuration) / originalDuration * 100`, rounded to the nearest whole percent and clamped to 0...100. Copy is always `-<value>% review time`; it recomputes after deletion, shows `-100% review time` with no effective clips, and `-0% review time` for a zero-duration source.
- The duration/review-reduction row begins exactly 8pt below the visible bottom of `Your clips`, aligns to the 24pt main leading edge, and uses Inter Regular at 11pt with an exact 14pt line height, `rgba(114, 114, 133, 1)`, zero letter spacing, one line, and fixed sizing.
- Duration and review reduction are separated by an independent 1 x 8pt `rgba(114, 114, 133, 1)` rectangle, not a text glyph. It is vertically centered in the 14pt row and has 6pt clear space from each neighboring text's visible edge.
- The `Watch original` button has a fixed 125 x 34pt frame, ends 24pt from the screen's trailing edge, is vertically centered against the leading 39pt title-and-metadata stack, and never stretches or resizes to its copy.
- The button uses a solid `rgba(32, 32, 38, 1)` fill, a 17pt corner radius, no border, shadow, blur, or gradient, and clips content to its capsule.
- `Watch original` uses local `icon_watch_original` in a 16 x 16pt untinted frame, followed by a 4pt gap and fixed copy `Watch original` in Inter Regular 12pt with an exact 16pt line height and `rgba(255, 255, 255, 1)`. The icon-and-label group is horizontally and vertically centered.
- The complete 125 x 34pt Watch original capsule is its hit target, with no expansion beyond its shape. It uses a plain press style with no opacity, color, size, scale, shadow, or highlight change. Repeated activation is disabled as soon as overlay presentation starts and re-enabled only after dismissal completes.
- The top source-distribution track represents the complete original duration. Green ranges are coverage from currently effective clips and dark ranges are the complementary dead time; deletion recomputes both. It is display-only, has no playback-position thumb, and cannot be tapped, dragged, or used to seek.
- The distribution track begins exactly 9pt below the visible bottom of the metadata row, has 24pt screen margins, a responsive `screenWidth - 48pt` width, and a fixed 28pt height on every supported portrait width.
- The distribution track clips all active/dead-time layers to one 4pt outer corner radius, uses a 1pt `rgba(255, 255, 255, 0.20)` border, has no shadow or blur, and is not a capsule.
- The distribution track uses a solid `rgba(35, 35, 35, 1)` dead-time base and `rgba(216, 255, 61, 0.80)` active ranges. Neither selection nor playback state changes these colors, and no played/unplayed palette is added.
- Active ranges map proportionally with `x = range.start / originalDuration * trackWidth` and `width = range.duration / originalDuration * trackWidth`, have a 1pt minimum visible width, add no fixed spacing, and render above the continuous dead-time base. A minimum-width range crossing the trailing edge clamps only its origin to `trackWidth - displayWidth`.
- Each active-range strip has a fixed 26pt height inside the 28pt distribution track.
- Each 26pt active strip is vertically centered inside the 28pt track with exactly 1pt top and bottom inset. Individual strips have no corner radius; the track's 4pt outer clip is the only rounding.
- The visible top of the legend row is exactly 12pt below the distribution track's visible bottom, and dynamic legend copy does not change that spacing.
- The 1pt distribution-track border is drawn entirely inside the fixed 28pt frame, does not alter component dimensions, preserves the 4pt outside radius, and renders above the active and dead-time layers so they never cover it.
- Legend copy is `Active play: <activeMinutes>m` and `Dead time: <deadMinutes>m`. Each precise duration is independently rounded to its nearest whole minute, always remains in `m` units even above 60 minutes, displays `0m` below 30 seconds, and recomputes after deletion. `deadDuration` is `max(0, originalDuration - activeDuration)`.
- Both legend markers are 8 x 8pt with a 2pt corner radius and no border, shadow, or gradient. Active play uses `rgba(180, 211, 56, 1)`; Dead time uses `rgba(70, 70, 70, 1)`.
- Legend labels use Inter Regular at 11pt with an exact 14pt line height, `rgba(114, 114, 133, 1)`, zero letter spacing, one line, and fixed sizing. Each marker has a 4pt gap to its label, and marker and text are vertically center-aligned.
- The Active play marker starts at the 24pt main leading edge. Its intrinsic-width group precedes the Dead time group with exactly 16pt from the Active label's visible trailing edge to the Dead marker. No Spacer or edge-to-edge distribution is used, and row height is fixed at 14pt.
- The main player card begins exactly 12pt below the legend row's visible bottom, has 24pt screen margins and responsive `screenWidth - 48pt` width, and aligns horizontally with the source-distribution track.
- Its video region matches card width. At 375pt screen width it is 327 x 177pt; otherwise height is `round(playerWidth * 177 / 327)` using ordinary nearest-whole-point rounding. Source-video aspect ratio does not alter this container ratio.
- Selected-clip video uses Aspect Fit with no crop or stretch. Unused container area is `rgba(0, 0, 0, 1)`, and content mode remains unchanged when clips switch.
- The main player card uses stacked layers rather than adjoining video and footer blocks. The information-background layer begins at the same top edge as the video and has total height `videoHeight + 56pt`, exposing a 56pt information area below the overlaid video. That complete background layer uses a solid `rgba(18, 18, 24, 1)` fill, is clipped to a 12pt corner radius, and has no border, shadow, blur, or gradient. The video layer sits above it, shares the same top edge and width, and is independently clipped to a 12pt corner radius on all four corners.
- Main-player endpoint labels are fixed absolute source timestamps for the selected clip: the leading label is source start and the trailing label is source end. They do not change during playback or scrubbing; current position is expressed only by progress fill and thumb. Both use the shared floored `m:ss` / `h:mm:ss` formatter.
- The main player's play/pause control reuses the full-original specification: a 14 x 14pt white visual 12pt from the video's leading and bottom edges, inside a concentric transparent 22 x 22pt hit target with no press feedback. Paused uses the local play asset; playing ultimately requires a local pause asset, with temporary `pause.fill` permitted only during development.
- Main-player start/end labels use Inter Regular 11pt with an exact 12pt line height, white, zero letter spacing, one line, fixed sizing, and complete untruncated intrinsic widths. Start begins 8pt after the play visual; end finishes 12pt before the video trailing edge; both share its vertical center. Layout may resolve once per selected clip but remains fixed during that clip's playback.
- The main progress track begins 8pt after the fixed start-time label and ends 8pt before the fixed end-time label, consuming the remaining width. It resolves once when the selected clip changes and retains fixed leading, trailing, and width values during that clip's playback and scrubbing.
- The main progress track uses a fixed 14pt visual container with an 8pt strip, a 3pt strip radius, no border, shadow, or blur, and vertical center alignment with the play visual and endpoint labels. Its geometry may change only when clip selection changes; playback, pause, scrubbing, and time-label updates never resize or shift it, matching Full Video's fixed-layout semantics.
- Its unplayed base is `rgba(29, 29, 29, 0.40)` and played fill is `rgba(255, 255, 255, 1)`. Fill fraction is `(currentTime - clipStart) / (clipEnd - clipStart)` clamped to 0...1. No buffer indicator or active/dead segmentation appears on this clip-relative progress strip.
- The main-player thumb fully reuses the full-original visual and interaction frame: concentric 14pt white, 12pt `rgba(30, 30, 30, 1)`, and 10pt white solid circles, no extra effect or state styling, and a concentric transparent 22 x 22pt hit target. Its center is `track.minX + clipProgress * track.width`, overhangs 7pt at each track endpoint, and always renders above the fill.
- Main-player scrubbing reuses full-original behavior within `clipStart...clipEnd`: only the 22pt thumb target starts a zero-threshold drag; touch-down records state and pauses; track taps are consumed without seek; vertical departure does not cancel; horizontal targets clamp to the clip; release or system cancellation performs zero-tolerance seek and resumes only if previously playing. Normal thumb updates run at 30Hz with no implicit animation.
- The main player reuses the 52pt full-width bottom gradient, bottom-aligned and clipped to the video's 12pt shape, with colors from `Color(0.11, 0.11, 0.11, opacity: 0)` to `Color(0.11, 0.11, 0.11, opacity: 1)`, locations `[0, 1]`, start `(0.5, 0)`, and end `(1, 1)`. It lies between video and controls, and uncovered gradient taps behave as video-body taps.
- Main-player controls are visible on initial Clips entry. Video-body taps toggle the 52pt gradient, play button, endpoint labels, track, and thumb using opacity-only `.easeInOut(duration: 0.20)` with no timer; hidden controls disable hit testing. The exposed 56pt information area remains visible and the video-body target can always restore controls.
- Normal-mode row selection, reselecting the current row from its start, clip-end rewind, app inactivity/background, and audio interruption all force main-player controls visible. If hidden, they fade in with the confirmed 0.20-second ease-in-out and do not auto-hide again.
- Clip ordinals are assigned once in source-time order at analysis completion and remain stable after deletion. Values 1...9 display as 01...09, 10...99 as two digits, and 100+ in full. Player information and list rows always show the same stable ordinal.
- Player-information clip duration is `clipEnd - clipStart`, not an absolute source timestamp. Below one hour it uses `mm:ss` with at least two minute digits; at or above one hour it uses `h:mm:ss`. Displayed seconds are floored and the value does not change during playback.
- Shot copy uses the clip's associated deduplicated hit count, never live visual estimation. It displays `1 shot` for one and `<N> shots` for zero or values above one, and remains fixed during playback.
- The player-information `Clip <ordinal>` title begins 16pt from the card leading edge and its visible top is 12pt below the video bottom. It uses Inter Medium 13pt with an exact 16pt line height, white, zero letter spacing, one line, and fixed sizing.
- The `duration / shots` metadata row begins 4pt below the title's visible bottom, aligns to the same leading edge, and uses Inter Regular 11pt with an exact 14pt line height, `rgba(114, 114, 133, 1)`, zero letter spacing, one line, and fixed sizing.
- Duration and shots are separated by the same independent 1 x 8pt `rgba(114, 114, 133, 1)` rectangle used above, vertically centered in the 14pt row with 6pt clear space on both sides.
- Player-information actions appear in leading-to-trailing order as playback speed, current-clip download-to-Photos, and current-clip delete. Normal playback mode has no stitch or share action, and every visible action applies only to the currently selected clip.
- Clip playback supports exactly 0.5x, 0.75x, and 1x. Default is 1x, no faster or custom rates are offered, and the information-area speed control always displays the current rate.
- Playback rate is transient and defaults to 1x. Selecting a different clip resets to 1x before that clip plays. Full Video itself always plays at 1x without overwriting the selected clip's stored rate; closing it restores that clip and rate. Leaving Clips discards the rate, so reopening starts at 1x.
- Reselecting the current clip seeks to its start and plays without resetting speed. Only a change to a different clip ID resets playback rate to 1x.
- Speed-control copy is exactly `0.5x`, `0.75x`, or `1x` with no space and no superscript. It uses Inter Regular 16pt with an exact 19pt line height, `rgba(114, 114, 133, 1)`, zero letter spacing, one fixed-size line.
- The speed control uses a transparent 44 x 44pt hit target vertically centered in the exposed 56pt information area. Copy is trailing-aligned within it so every rate shares one fixed trailing edge. Plain pressing causes no color, opacity, or scale change.
- Download and delete use local `icon_clip_download` and `icon_clip_delete` at their original colors. Each visual and hit target is exactly 24 x 24pt, centered vertically in the exposed 56pt information area, with a transparent plain button and no press-state visual change.
- The delete button's 24pt hit frame ends exactly 16pt before the card trailing edge and has no additional outer frame or padding.
- The download button's 24pt frame ends exactly 16pt before the delete button's leading edge. Both share one vertical center, and the intervening gap is not interactive.
- The speed control's 44pt frame ends exactly 18pt before the download button's leading edge. It shares the same vertical center, and the gap is not interactive.
- The speed button toggles its menu without pausing or changing control visibility. Selecting a rate applies it immediately, closes the menu, and preserves prior playback. Tapping anywhere outside both button and menu closes the menu without changing rate or playback.
- Beginning a ScrollView drag closes the speed menu immediately without changing rate or playback. The menu does not move with the card, and the same drag continues scrolling normally.
- The speed menu is a fixed 72 x 89pt overlay whose trailing edge aligns with the 44pt speed button and whose top overlaps that button's bottom by 2pt. It renders above the card and following list without contributing layout height.
- The speed menu uses a solid `rgba(28, 28, 30, 1)` background, 8pt corner radius, and a 1pt inside `rgba(255, 255, 255, 0.05)` border. It has no shadow or blur and clips content to its rounded shape.
- The menu has 4pt top and bottom padding and three contiguous 27pt full-width rows in order 0.5x, 0.75x, 1x. Rows have no spacing or separators, and each complete row is interactive.
- Every speed row uses centered Inter Regular 12pt with an exact 15pt line height, `rgba(114, 114, 133, 1)`, and zero letter spacing. The current rate has no checkmark, background, or color highlight, and pressing causes no opacity, scale, or background change.
- Speed-menu presentation and dismissal use opacity-only `.easeInOut(duration: 0.20)` with no position, size, or scale change. The closing menu remains mounted and interactive only until its fade completes, then is removed and disables hit testing.
- Activating current-clip download immediately pauses at the current position and forces controls visible. Success, failure, and cancellation all leave playback paused at that position; playback resumes only through a later explicit play action.
- Current-clip download exports exact `clipStart...clipEnd` from the persisted original at normal 1x timing, preserving video orientation and original audio. It contains no UI overlay, saves exactly one video to Photos, and does not mutate the Session source or clip.
- On the first download attempt with undetermined authorization, the app requests `PHAccessLevel.readWrite`, not add-only access. Existing sufficient authorization proceeds directly; denied or restricted authorization prevents export and routes to the separately confirmed permission-error handling.
- Both `.authorized` and `.limited` Photos read/write states permit export and save. `.denied` and `.restricted` prevent export, and Limited does not trigger another forced authorization picker.
- Denied or restricted Photos access presents a system Alert titled `Photos Access Required` with message `Allow photo library access in Settings to save clips.`, actions `Cancel` and `Open Settings`, and the latter opens this app's Settings page. Dismissal keeps Clips visible and playback paused at its preserved position.
- After authorization and export start, a blocking HUD shows truthful progress, prevents all Clips taps, scrolling, back-button, and edge-swipe navigation, and keeps playback paused. Cancel stops export, cleans temporary files, and dismisses the HUD. Successful Photos save dismisses the HUD before presenting `Saved to Photos`.
- Export or Photos-save failure dismisses the HUD and presents a system Alert titled `Unable to Save Video` with message `The clip couldn't be saved to Photos. Please try again.`, actions `Cancel` and `Try Again`. Retry repeats complete export/save for the same clip; Cancel only dismisses. Both preserve selected clip and paused position.
- Current-clip delete is immediate. Tapping its 24pt button presents no confirmation Alert and directly starts the persisted deletion operation.
- After successful deletion, selection moves to the next remaining clip in source order, or the previous one if no next exists. The replacement seeks exactly to its start, remains paused at 1x with controls visible, and the list does not auto-scroll. Deleting the final clip enters the separately confirmed empty-video state.
- During persisted deletion, playback pauses and speed, download, delete, and row-selection mutations are disabled. No HUD, spinner, or toast appears. Scroll position remains fixed while persistence runs; successful persistence atomically refreshes statistics, source track, player, and list, with a required row-removal animation whose exact parameters are confirmed separately.
- After deletion selects a replacement, the player continues using the persisted original source rather than a standalone exported clip file. Its bounded range changes to the replacement's absolute `clipStart...clipEnd`, AVPlayer seeks exactly to source `clipStart`, clip-relative progress and thumb are at 00:00/the leading edge, visible endpoint labels remain absolute source timestamps, and playback stays paused.
- Only after deletion persistence succeeds, the removed row fades from opacity 1 to 0 while its full height collapses to zero using `.easeInOut(duration: 0.20)`. Following rows move upward through the same layout animation; there is no scale or horizontal translation, and the row is removed after completion.
- At row-removal animation start, statistics, source track, replacement-player content/metadata, and new selected-row styling update immediately without crossfade. Only removed-row opacity/height and following-row positions animate. Final deletion switches to the empty-video state immediately at the same point.
- Persistence failure performs no row animation or data update, preserves the original player paused at its pre-delete position, and presents a system Alert titled `Unable to Delete Clip` with message `The clip couldn't be deleted. Please try again.`, actions `Cancel` and `Try Again`. Retry targets the same clip.
- The All clips section background begins exactly 12pt below the main player card's visible bottom. The gap shows only the page background with no divider, and the section remains part of the same ScrollView.
- The All clips header spans the full screen at a fixed 56pt height with `rgba(18, 18, 24, 1)`, no corner radius, shadow, or blur, and is not inset as a card. It has a 1pt `rgba(255, 255, 255, 0.05)` bottom divider.
- `All clips` begins 24pt from the screen leading edge, is vertically centered in the 56pt header, and uses Inter Medium 14pt with an exact 17pt line height, white, zero letter spacing, one fixed-size line.
- The normal-mode Select button is fixed at 83 x 30pt, ends 24pt from the screen trailing edge, is vertically centered in the 56pt header, uses a 15pt corner radius, and never resizes to its copy.
- The All clips bottom divider spans the complete screen width, is drawn as a 1pt line inside the 56pt header's bottom edge, adds no height, and has no horizontal inset.
- The Select capsule uses `rgba(126, 126, 126, 0.15)` fill and a 1pt inside `rgba(216, 255, 61, 0.20)` border with its confirmed 15pt radius, no shadow, blur, or gradient.
- Select uses untinted local `icon_clip_select` at 18 x 18pt, a 10pt gap, and `Select` in Inter Medium 12pt with an exact 15pt line height and `rgba(203, 255, 61, 1)`. The combined group is horizontally and vertically centered.
- The complete 83 x 30pt Select capsule is its hit target with no outside expansion. It uses a plain press style with no color, opacity, size, scale, shadow, or highlight change, and disables duplicate activation as soon as multi-select entry begins.
- Normal clip rows use 24pt screen margins, responsive `screenWidth - 48pt` width, fixed 72pt height, 8pt corner radius, and fixed 8pt vertical spacing between adjacent rows.
- The first clip row begins exactly 8pt below the All clips header's bottom divider. That gap shows only the page background and contains no second divider.
- An unselected normal clip row uses solid `rgba(18, 18, 24, 1)`, its confirmed 8pt corner radius, no border, shadow, blur, or gradient, and clips content to the row shape.
- The currently selected normal row uses `rgba(126, 126, 126, 0.10)`, an 8pt corner radius, and a 1pt inside `rgba(216, 255, 61, 0.60)` border with no shadow, blur, or gradient. The border does not change the fixed 72pt frame.
- When current clip changes, old and new row fill/border colors crossfade to their target styles with `.easeInOut(duration: 0.20)`. Only color and border opacity animate; geometry, corner radius, and content opacity remain fixed, and video switching/playback does not wait for completion.
- Row ordinals use Inter Regular 14pt with an exact 17pt line height, zero letter spacing, one fixed-size line. Unselected color is `rgba(114, 114, 133, 1)` and selected color is `rgba(203, 255, 61, 1)`, transitioning with the same 0.20-second row selection animation.
- All rows share one ordinal-column width equal to the maximum rendered width of the Session's formatted ordinal strings. The column begins 12pt from each row's leading edge, shorter ordinals are trailing-aligned so final digits line up, the thumbnail begins 8pt after the column, and every ordinal is vertically centered in its row. Column lifetime requires separate confirmation.
- Ordinal-column width is measured from the Session's original maximum ordinal and fixed for the page. It does not shrink after deletion, and reopening uses that persisted original maximum rather than only remaining clips, preventing thumbnail/text horizontal shifts.
- Each thumbnail is fixed at 62 x 46pt, begins 8pt after the ordinal column, is vertically centered in the 72pt row, and uses Aspect Fill clipped to an 8pt radius with no border, shadow, or overlay.
- Row title is `Clip <stable ordinal> • <shot copy>` with one space around the bullet and confirmed singular/plural rules. It begins 8pt after the thumbnail and uses Inter Medium 12pt with an exact 15pt line height, one fixed-size line, `rgba(114, 114, 133, 1)` unselected and white selected.
- Row timestamp is absolute `<clipStart>-<clipEnd>` with an unspaced ASCII hyphen and the shared floored `m:ss` / `h:mm:ss` formatter. It aligns with title leading, begins 8pt below the title's visible bottom, and uses Inter Regular 10pt with an exact 14pt line height, `rgba(114, 114, 133, 1)` in all states, one fixed-size line.
- The title/timestamp block has total visible height 37pt and is vertically centered in the 72pt row with exactly 17.5pt top and bottom space and no additional offsets.
- Row trailing duration floors to whole seconds and uses compact units with no spaces: below 60 seconds `<s>s`; below one hour `<m>m<s>s`; at or above one hour `<h>h<m>m<s>s`. Zero-valued units are omitted, so examples include `9s`, `1m16s`, `1h2m3s`, `1h5s`, `2m`, and `1h`; zero duration is `0s`.
- The complete trailing-duration label ends 12pt before the row trailing edge, is vertically centered, and uses Inter Regular 13pt with an exact 16pt line height, `rgba(114, 114, 133, 1)`, zero letter spacing, one fixed-size untruncated line with intrinsic width.
- Middle title/timestamp content ends at least 16pt before the trailing duration. Duration always remains complete; when space is insufficient, each middle line truncates at its tail with an ellipsis, without font scaling, wrapping, or moving ordinal, thumbnail, or duration.
- The complete 72pt normal-mode row is tappable with plain press styling. Selecting another clip resets rate to 1x, seeks exactly to its start, shows controls, and autoplays; selecting the current clip retains rate but otherwise restarts identically. Scroll gestures do not activate rows.
- Rapid row selection is latest-wins: UI immediately selects the newest row, earlier pending seeks are cancelled or generation-discarded, stale completion callbacks cannot play, and only the newest exact seek completion starts one playback command.
- At scroll end, the final row's visible bottom can rest exactly 24pt above the bottom safe-area top. Scroll content therefore uses `bottomSafeArea + 24pt` bottom inset, extends to the screen bottom, keeps the Home Indicator clear, and shows no custom tab bar.
- The Clips page uses `rgba(12, 12, 16, 1)` across the complete screen and both safe areas with no background image, gradient, or blur. Status bar remains visible in white light-content style, Home Indicator remains white, and neither system element scrolls with content.
- All Clips-page typography uses confirmed fixed point sizes and weights. Dynamic Type and system Bold Text do not alter typography or layout, and this batch adds no VoiceOver-specific semantics.
- On first entry after a new non-empty analysis, the earliest effective clip is selected, sought exactly to its start, shown at clip-relative 00:00 and paused at 1x with controls visible, its row selected, and ScrollView at the top. Entry never autoplays.
- Reopening an existing Session restores its still-effective selected clip and exact saved position clamped to that clip, paused at 1x with controls visible and ScrollView at the top. It does not auto-scroll to selection. If the saved clip no longer exists, it selects the earliest effective clip at its start.
- Missing or corrupt row thumbnails retain the 62 x 46pt rounded area as solid black while regeneration runs in the background using the approved midpoint rule. No spinner, icon, or copy is shown. Success replaces the image immediately without fade; failure leaves black but never blocks row selection or playback.
- During clip switching, selection styling and information update immediately while the player temporarily displays the target clip's full thumbnail using Aspect Fit over black. No old frame, spinner, or loading copy appears. Exact seek completion replaces the thumbnail with AVPlayer pixels without crossfade and then starts playback.
- The complete player card uses one 12pt outer corner radius and unified clip. Video and footer have no gap: only the video's top and footer's bottom retain the outer rounding, while their shared internal edge remains square with no double radius or seam.

### Multi-Select Mode

- The three referenced selection designs are three states of one Clips multi-select mode, not separate pages or navigation destinations: no clips selected, some clips selected, and all clips selected.
- Multi-select mode replaces the normal single-clip playback presentation with a selection-summary presentation and adds selection controls to the list rows. The normal player and selection summary are not shown concurrently.
- The no-selection design is the empty selection-summary state. The partial-selection design shows selected-clip previews and aggregate selection information. The all-selection design uses that same selected-content structure while reflecting that every remaining clip is selected.
- `Select all` and `Deselect all` are state-dependent commands within the same selection mode. `Cancel` exits that mode; its exact restoration behavior remains to be confirmed separately.
- Tapping the normal-mode `Select` button immediately pauses the current clip and records the current clip ID, exact playback position, playback rate, and in-player control visibility for possible restoration when selection mode exits.
- Every new entry into multi-select mode starts with an empty temporary selection set. The clip that was selected or playing in normal mode is not implicitly selected.
- Entering multi-select mode replaces the normal main player with the selection-summary card and permits no video playback while that mode remains active.
- Entering multi-select mode closes an open speed menu immediately without changing the recorded rate or playback position.
- Entering multi-select mode preserves the ScrollView's current content offset; it does not scroll the selection summary, All clips header, or any row into a different position.
- Tapping `Cancel` discards the complete temporary selection set and returns to normal mode with the exact clip ID, playback position, playback rate, and in-player control visibility recorded on entry.
- Returning through `Cancel` always leaves that restored clip paused, even when it was playing before multi-select entry. Playback resumes only through a subsequent explicit play action.
- In multi-select mode, every complete 72pt clip row is one selection toggle, including its selector, ordinal, thumbnail, copy, timestamp, and duration regions.
- Tapping any part of a selection-mode row only adds or removes that clip from the temporary selection set. It never changes the normal-mode current clip, seeks, or starts video playback.
- The play-shaped overlay rendered on a selection-mode row thumbnail is a noninteractive visual marker, not an independent preview or playback button.
- While at least one remaining Session clip is unselected, the selection header command reads `Select all`. Tapping it immediately places every remaining clip in the temporary selection set.
- When every remaining Session clip is selected, that same command reads `Deselect all`. Tapping it immediately clears the complete temporary selection set.
- `Select all` and `Deselect all` do not start playback, seek, change the normal-mode current clip, or alter the ScrollView content offset.
- Selected previews and every later bulk-operation input are ordered by each clip's source-time position, never by the order in which rows were tapped.
- Adding or removing a clip inserts or removes it at its source-order position. Multi-select mode does not introduce a focused/current clip within the temporary selection set.
- The selection summary's top copy is always `<N> selected`, including `0 selected`.
- When `N > 0`, the summary footer title is also `<N> selected` and its subtitle is `<duration> total`. The duration is computed by summing the selected clips' exact effective ranges first, flooring the aggregate once to whole seconds, and formatting it with the shared `m:ss` / `h:mm:ss` formatter.
- When `N = 0`, the summary footer instead uses title `Select clips` and subtitle `Tap clips below`; it does not show `0:00 total`.
- Selected previews remain in one horizontal row. Overflow scrolls horizontally without wrapping, a visible scroll indicator, or page snapping.
- Selected previews are informational only. Tapping does not play, preview, deselect, or focus a clip, and previews cannot be reordered by dragging.
- Exiting through `Cancel` preserves the selection mode's current vertical ScrollView offset rather than restoring the entry offset or scrolling to the player or prior current row. The offset is adjusted only when necessary to remain within the normal mode's legal content bounds.
- With zero selected clips, bulk download, stitch, and delete remain visible but are all disabled and noninteractive. With one selected clip, download and delete are enabled while stitch remains disabled. With two or more selected clips, all three operations are enabled.
- Bulk download exports every selected clip as a separate video and creates one independent Photos asset per selected clip. It never combines clips; combination belongs only to the stitch action.
- Bulk-download inputs are processed in source-time order. Every output uses its clip's exact effective range at normal 1x duration, preserves source orientation and audio, and contains no application UI overlays.
- Completing bulk download does not modify the Session source, clip records, or temporary selection set.
- Bulk download explicitly permits partial success. It is not an all-or-nothing export or Photos transaction, and clips already saved successfully are not removed merely because another selected clip fails.
- Bulk download processes selected clips sequentially in source-time order. A clip export or Photos-save failure is recorded and does not prevent later selected clips from being attempted.
- Cancelling bulk download stops the current operation and every not-yet-started item while retaining all Photos assets that completed successfully before cancellation. Failure and cancellation do not alter the temporary selection set.
- When every selected clip is saved successfully, the blocking progress HUD dismisses before the existing `Saved to Photos` toast appears. No system Alert is shown, and multi-select mode, its temporary selection set, and the current vertical scroll offset remain unchanged.
- When at least one but not every originally selected clip is saved, the HUD dismisses and a system Alert appears with title `Some Clips Weren't Saved`, message `<savedCount> of <originalSelectedCount> clips were saved to Photos.`, and actions `Done` and `Retry Failed`.
- `Retry Failed` retries only failed items and never duplicates a clip that already saved successfully. The partial-success Alert is not accompanied by a `Saved to Photos` toast, and dismissing or retrying preserves selection mode and the temporary selection set.
- When no selected clip saves successfully, the HUD dismisses and a system Alert appears with title `Unable to Save Clips`, message `None of the selected clips could be saved to Photos. Please try again.`, and actions `Cancel` and `Try Again`.
- `Try Again` retries the complete originally selected set. Either Alert action preserves multi-select mode, its temporary selection set, and the current vertical scroll offset.
- User cancellation is always silent. After cancellation completes, the HUD dismisses without any toast or Alert whether zero, some, or all already-started items saved successfully.
- Clips already saved before cancellation remain in Photos, while multi-select mode, its temporary selection set, and the current vertical scroll offset remain unchanged.
- Bulk download reuses the single-clip Photos authorization flow without alternate copy or scope: it requests `PHAccessLevel.readWrite`; `.authorized` and `.limited` proceed; `.denied` and `.restricted` present `Photos Access Required` / `Allow photo library access in Settings to save clips.` with `Cancel` and `Open Settings`.
- Bulk-download progress is divided equally by selected-clip count rather than weighted by media duration. Each clip contributes exactly `1 / N` after its save succeeds or its failure is final for that attempt.
- Exporting or saving the current clip holds the progress at the previous completed-item boundary; no fabricated substage percentage is shown. A failed item still advances processed-item progress before the next item begins.
- While bulk download is active, a full-page blocking HUD disables back navigation, interactive-pop, vertical and horizontal scrolling, row toggles, select-all/deselect-all, selection-mode `Cancel`, and all bulk actions. The temporary selection snapshot is immutable for that attempt.
- Only the HUD's download-cancellation action remains interactive. All blocked interaction is restored only after the operation finishes or cancellation itself completes.
- `Retry Failed` creates a new attempt whose equal progress denominator includes only the items failed by the preceding attempt. Successful clip IDs accumulate across retries and are never exported or saved a second time.
- Final feedback remains relative to the original selected set: eventual complete success shows `Saved to Photos`; another partial result reports the updated cumulative `<savedCount> of <originalSelectedCount>` and permits retrying only the remaining failures.
- Stitch combines selected clips into one output in source-time order, using every exact effective range at normal 1x duration. Adjacent inputs meet directly with no transition, black frame, silent interval, or application UI overlay.
- The stitched output preserves the source video's orientation, resolution, and audio, creates exactly one new Photos video, and never creates a Session or clip row or modifies existing Session/clip data.
- Stitch reuses the single-clip `PHAccessLevel.readWrite` authorization path and exact permission Alert. Its full-page blocking progress HUD permits only task cancellation.
- Cancelling stitch removes temporary output and silently dismisses the HUD without a toast or Alert. Success shows the existing `Saved to Photos` toast. Failure reuses `Unable to Save Video` / `The clip couldn't be saved to Photos. Please try again.` with `Cancel` and `Try Again`.
- Stitch success, cancellation, and failure all preserve multi-select mode, its temporary selection set, and the current scroll position.
- Bulk delete starts immediately without a confirmation Alert. It deletes all selected persisted clip records and their derived thumbnails but never deletes the persisted original video source.
- Bulk delete explicitly permits partial success. Each selected clip is an independent persisted deletion, and a clip deleted successfully is not restored merely because another selected clip fails.
- While bulk deletion is pending, selection and navigation mutations are locked, but no HUD, spinner, or toast is displayed, matching single-clip deletion feedback semantics.
- Bulk delete attempts selected clips sequentially in source-time order. Each successful persisted deletion immediately runs that row's confirmed removal animation and synchronously refreshes statistics, the source distribution track, and selection-summary data.
- A failed deletion leaves its row and persisted record unchanged and does not prevent later selected clips from being attempted. Until every item in the current attempt resolves, all non-deletion UI interaction remains locked; the progressive row removals are the only processing feedback.
- If a bulk-delete attempt deletes at least one but not every originally selected clip, a system Alert appears after the attempt with title `Some Clips Weren't Deleted`, message `<deletedCount> of <originalSelectedCount> clips were deleted.`, and actions `Done` and `Retry Failed`.
- `Retry Failed` targets only the failed clip records still present. Successfully deleted clips remain deleted and are never retried or restored.
- If no selected clip is deleted successfully, a system Alert appears with title `Unable to Delete Clips`, message `None of the selected clips could be deleted. Please try again.`, and actions `Cancel` and `Try Again`.
- `Try Again` retries the complete original selection set. `Cancel` leaves multi-select mode active with every failed clip still selected.
- After bulk deletion, multi-select mode remains active whenever at least one Session clip remains. Successfully deleted clips leave the temporary selection set, failed clips remain selected, and complete success against the target set returns the summary to `0 selected` without a success toast.
- Only deletion of every remaining Session clip automatically exits multi-select mode and enters the separately confirmed Clips empty state.
- When selection mode later exits and its recorded normal-mode clip still exists, that clip restores at its exact recorded position and rate with recorded control visibility, but remains paused.
- If the recorded clip was deleted, normal mode selects the first surviving clip after its former source-time position, or the last surviving clip before it when no successor exists. That replacement starts at its clip start, paused at 1x with controls visible. No surviving clip enters the empty state.
- Each `Retry Failed` bulk-delete attempt targets only the clip records still failed from the preceding attempt. Newly successful rows are immediately removed and excluded from every later retry.
- Repeated partial-delete feedback reports the cumulative deleted count against the original selected count. Eventual deletion of the complete target set shows no Alert or toast and follows the confirmed `0 selected` or Session-empty transition.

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
