Status: ready-for-implementation

## What to build

Close the July 4 follow-up network review findings: safe Android error stringification, bounded verification-code file readers, iOS raw transport surface narrowing, bounded explicit unlimited response collection, Android auth refresh internal visibility, `.github/network-ci/android-ref.txt` cross-repo CI pinning, Gradle dependency verification, and historical local log cleanup.

## Acceptance criteria

- [ ] Android wrapper errors do not expose raw cause messages via `toString()`.
- [ ] Verification-code file readers reject non-regular, empty, multiline, and oversized files before unbounded reads.
- [ ] iOS raw transport entry points are no longer ordinary public production API.
- [ ] Explicit unlimited response collection cannot retain unbounded hostile response bodies.
- [x] Android auth-refresh coordinator public types are documented and contract-tested as supported integration API rather than accidental broad public API.
- [x] Android checkout pin is `.github/network-ci/android-ref.txt`.
- [ ] Android dependency artifact verification is represented or explicitly blocked with a tracked reason.
- [ ] Historical ignored real-backend logs are removed locally.
- [ ] Multi-agent review finds no Critical or High regressions.

## Blocked by

Android Gradle test execution requires a local JDK 17+.
