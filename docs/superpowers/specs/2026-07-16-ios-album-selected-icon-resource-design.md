# iOS Album Selected Icon Resource Design

## Problem

The current `icon_album_selected` PNGs contain a transparent checkmark cutout.
Because `AlbumVideoCell` renders the asset in original mode, the thumbnail shows
through the checkmark instead of displaying the solid black checkmark from the
Lanhu design.

## Decision

Replace the three existing `icon_album_selected` bitmap files with the supplied
Lanhu exports without changing SwiftUI rendering code:

- `Frame 195.png` (24×24) → `icon_album_selected.png`
- `Frame 195@2x.png` (48×48) → `icon_album_selected@2x.png`
- `Frame 195@3x.png` (72×72) → `icon_album_selected@3x.png`

The asset catalog names and `Contents.json` remain unchanged. Selection frame,
animation, hit target, and Cell layout remain unchanged.

## Verification

- A regression test must fail against the current resource and pass after the
  replacement by verifying opaque black checkmark pixels in every scale.
- The replacement files must retain alpha outside the green circle while the
  checkmark itself has no transparent cutout.
- `AlbumVideoCellTests` and the focused UI asset tests must pass.
- The rendered selection indicator remains 24×24 at the existing Cell-relative
  position.

## Scope

Only the three PNG files, their focused regression test, and this design/plan
documentation may change. No SwiftUI production behavior is modified.
