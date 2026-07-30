Status: superseded

## What to build

Resolve the actionable findings from the latest multi-agent network review: submission boundary self-containment, real-backend diagnostic privacy, Android backend summary parity, upload progress cancellation, retry budget exhaustion, and final review.

## Acceptance criteria

- [x] Submodule staged trees are self-contained; no staged file depends on unstaged code.
- [ ] Real-backend test logs and failure descriptions do not print disposable emails.
- [ ] Android diagnostic-capped response collection can recover backend `code/msg` after the retained body cap with bounded scanning.
- [ ] Android upload progress callback cancellation is propagated.
- [ ] Retry/replay attempts do not start after logical budget exhaustion.
- [x] Full iOS/Android verification and read-only review complete.

## Superseded by

This aggregate review slice has been superseded by the later July 4 and July 5 focused remediation issues and the Android pin in `.github/network-ci/android-ref.txt`. Do not use the historical submodule SHA notes from this issue as current checkout guidance.
