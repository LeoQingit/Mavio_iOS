Status: complete
Label: complete

## What to build

Make iOS network CI reject an Android pin that does not resolve when a sibling Android checkout is available, then replace the current invalid Android pin with the correct commit.

## Acceptance criteria

- [x] `ruby Scripts/validate-network-ci-config.rb` fails on an invalid Android pin when `../mavio_android` exists.
- [x] `.github/network-ci/android-ref.txt` resolves in the sibling Android checkout.
- [x] Missing sibling Android checkout is a warning/skip, not a single-repo hard failure.

## Verification

- `ruby Scripts/validate-network-ci-config.rb` fails with the deliberately invalid Android pin.
- `ruby Scripts/validate-network-ci-config.rb` passes after replacing the pin with a resolvable commit.
- Temporary single-repo copy without `mavio_android` sibling exits 0 with warning-only Android checks.

## Blocked by

None - can start immediately.
