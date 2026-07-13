# Clip Delete Confirmation Design

## Goal

Require explicit confirmation before deleting one clip or a multi-selection of clips. The confirmation UI must match the Lanhu design named `删除视频提示` and must preserve the existing deletion, retry, partial-success, and row-removal behavior after confirmation.

Lanhu source:
`https://lanhuapp.com/web/#/item/project/detailDetach?pid=08b10451-dcea-49e4-8a02-60fec2c17ffc&image_id=e0744198-16dd-4627-810d-a1ff2ad28bf9&tid=695062fd-1bdd-421f-a8bb-2815691ed410&project_id=08b10451-dcea-49e4-8a02-60fec2c17ffc&fromEditor=true&type=image`

## Scope

- Confirm deletion from the main clip player's delete button.
- Confirm deletion from the multi-select action area's delete button.
- Keep existing single-delete failure and retry behavior.
- Keep existing bulk deletion, partial-success, failure, and row-removal animation behavior.
- Do not alter download, stitching, playback, or other alerts.

## Copy

Single clip, including a multi-selection containing exactly one clip:

- Title: `Delete this clip?`
- Message: `This clip will be permanently removed from this session.`

Two or more selected clips:

- Title: `Delete selected clips?`
- Message: `These clips will be permanently removed from this session.`

Both variants use `Delete` and `Cancel` actions.

## Visual Specification

### Backdrop

- Blur the Clips page content by `8pt`.
- Place `rgba(0, 0, 0, 0.6)` above the blurred page.
- Place the confirmation card above both effects, with no blur or mask applied to the card.
- Tapping the backdrop does not dismiss the confirmation.

### Card

- Fixed size: `283 x 226pt`.
- Center horizontally and vertically in the screen.
- Corner radius: `24pt`.
- Fill: `rgba(18, 18, 24, 0.90)`.
- Border: `1pt`, `rgba(255, 255, 255, 0.05)`.
- No additional shadow.

### Text

- Horizontal content inset: `24pt`.
- Title top inset: `24pt`.
- Title: Inter Semi Bold, `16pt`, fixed `19pt` line height, `rgba(255, 255, 255, 1)`, centered.
- Gap from title to message: `12pt`.
- Message: Inter Regular, `12pt`, fixed `15pt` line height, `rgba(114, 114, 133, 1)`, centered on two lines.

### Delete Action

- Gap from message bottom: `24pt`.
- Width: `235pt`, matching the card's `24pt` horizontal insets.
- Height: `52pt`.
- Corner radius: `26pt`.
- Fill: `rgba(203, 255, 61, 1)`.
- Label: Inter Semi Bold, `16pt`, fixed `20pt` line height, `rgba(29, 29, 29, 1)`.

### Cancel Action

- Visual label top is `24pt` below the Delete button.
- Label: Inter Regular, `14pt`, fixed `17pt` line height, `rgba(114, 114, 133, 1)`.
- Label bottom is `24pt` above the card bottom.
- Center the label horizontally.
- Expand the transparent hit area by `12pt` on every side of the rendered label. Do not make the whole remaining card area interactive.

## Motion

- Duration: `0.2s`.
- Easing: ease in/out.
- Presentation: backdrop opacity and blur animate to their target values while the card fades in and scales from `0.96` to `1.0`.
- Dismissal: reverse the same opacity, blur, and scale animation.

## Interaction and State

- Opening a confirmation pauses the main player and shows its controls.
- Cancelling leaves playback paused with controls visible.
- Cancelling a bulk confirmation preserves multi-select mode and every selected clip.
- The backdrop consumes interaction but does not dismiss the card.
- Navigation, segment switching, playback, and list actions are blocked while the confirmation is visible.
- Confirming first starts the dismissal animation, then invokes the existing deletion path without showing loading inside the card.
- Single deletion targets the clip captured when the confirmation was presented, not a later selection.
- Bulk deletion targets the ordered selected clip IDs captured when the confirmation was presented.
- If bulk deletion leaves clips, remain in multi-select mode.
- If bulk deletion removes all clips, exit multi-select mode as the existing flow does.

## Architecture

`ClipsFeatureModel` owns an optional pending deletion request. The request carries either one clip ID or the captured ordered bulk IDs and exposes the correct copy variant. Delete button taps only create this request. Separate cancel and confirm methods clear the request; confirm dispatches to the existing single or bulk deletion methods after capturing the request.

`ClipsView` renders one custom SwiftUI confirmation overlay from that model state. A focused confirmation-card view owns the exact visual geometry and actions. Existing system alerts remain responsible only for permission, export, playback, and deletion failure states.

## Verification

- Unit test that a single delete tap creates a request and does not delete immediately.
- Unit test singular copy for one clip and plural copy for two or more clips.
- Unit test cancel clears the request while preserving clip and multi-select state.
- Unit test confirm dispatches the captured single or bulk target.
- Unit test the confirmed card, button, blur, mask, and animation constants.
- Run focused Clips tests and a signed physical-device build.
- Verify on device that the card is centered, the background is blurred and masked, backdrop taps do nothing, and both delete entry points require confirmation.
