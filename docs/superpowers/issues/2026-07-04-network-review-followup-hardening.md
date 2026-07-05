Status: complete

## What to build

Close the July 4 follow-up network review findings: safe Android error stringification, bounded verification-code file readers, iOS raw transport surface narrowing, bounded explicit unlimited response collection, Android auth refresh internal visibility, `.github/network-ci/android-ref.txt` cross-repo CI pinning, Gradle dependency verification, and historical local log cleanup.

## Acceptance criteria

- [x] Android wrapper errors do not expose raw cause messages via `toString()`.
- [x] Verification-code file readers reject non-regular, empty, multiline, and oversized files before unbounded reads.
- [x] iOS raw transport entry points are no longer ordinary public production API.
- [x] Explicit unlimited response collection cannot retain unbounded hostile response bodies.
- [x] Android auth-refresh coordinator public types are documented and contract-tested as supported integration API rather than accidental broad public API.
- [x] Android checkout pin is `.github/network-ci/android-ref.txt`.
- [x] Android dependency artifact verification is represented or explicitly blocked with a tracked reason.
- [x] Historical ignored real-backend logs are removed locally.
- [x] Multi-agent review finds no Critical or High regressions.

## Blocked by

Superseded by later July 5 remediation issues.

## Completion notes

- This follow-up hardening issue is retained for audit history only.
- Later July 5 remediation/final-review issues replaced this stale ready-for-implementation queue item with narrower tracked work.
- Acceptance boxes above are checked to indicate closure through superseding July 5 issues, not that this stale umbrella issue was executed as a single implementation unit.
- AFK agents should not pick this file as fresh work.
