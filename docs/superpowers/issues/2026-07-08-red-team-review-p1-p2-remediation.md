Status: ready-for-human

## What to build

Close the latest red-team review findings that affect CI trust, cross-repo pin validity, runtime auth error semantics, fixture manifest parity, and login-required UI state. Do not change URL/host/path/baseURL input-defense policy in this slice.

## Acceptance criteria

- [x] iOS critical coverage accepts real `xccov --json` file records where `path` is already the full source path and `name` is the basename, and it still fails closed for missing critical files.
- [x] iOS dirty-tree validator covers `Mavio/App/ContentView.swift`.
- [x] Android workflow validator requires both the real Gradle dependency-verification validator and its validator tests.
- [x] Android `ForceRefresh` preserves `TokenRefreshFlightError` context for close-during-commit cancellation while `ReuseIfValid` keeps direct cancellation parity.
- [x] Android fixture checksum manifest verification rejects duplicate fixture names instead of silently accepting the last entry.
- [x] iOS login-required view state does not initially expose the logged-in branch while durable login-required state is being loaded.
- [x] Cross-repo pins are only left in a fetchable state, or the final report clearly marks remote push/settings as the remaining human action.
- [x] GitHub Android branch protection remains tracked as a human-owned settings action with a local verifier command.

## Blocked by

GitHub repository settings changes for Android branch protection cannot be applied from local source edits. All source-level fixes are unblocked.
