Status: ready-for-review

## What to build

Resolve the actionable findings from the latest multi-agent network review: submission boundary self-containment, real-backend diagnostic privacy, Android backend summary parity, upload progress cancellation, retry budget exhaustion, and final review.

## Acceptance criteria

- [x] Submodule staged trees are self-contained; no staged file depends on unstaged code.
- [ ] Real-backend test logs and failure descriptions do not print disposable emails.
- [ ] Android diagnostic-capped response collection can recover backend `code/msg` after the retained body cap with bounded scanning.
- [ ] Android upload progress callback cancellation is propagated.
- [ ] Retry/replay attempts do not start after logical budget exhaustion.
- [x] Full iOS/Android verification and read-only review complete.

## Blocked by

No implementation blocker remains for this review slice. The iOS network submodule is committed at `57e948e`; the Android network submodule is committed at `0985db8`; parent repos stage those gitlinks for clean-checkout CI. Android Gradle execution still requires a local JDK 17+.
