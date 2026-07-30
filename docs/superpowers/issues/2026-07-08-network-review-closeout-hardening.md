Status: ready-for-human
Labels: bug, hardening, tdd

## What to build

Close the latest multi-agent review findings around CI trust, auth close/invalidation, upload replay, and test-gate false greens.

## Acceptance criteria

- [x] Android CI validator rejects unexpected root checkout steps.
- [x] Android hardened Gradle paths clear `JAVA_OPTS`, `JDK_JAVA_OPTIONS`, and `_JAVA_OPTIONS`.
- [x] Android auth `closeAndDrain()` does not deadlock when close is already draining and commit/discard reenters.
- [x] iOS auth invalidation reaches app-visible login-required state.
- [x] Android production auth invalidation has a non-noop observable hook.
- [x] Gemini file-backed direct upload does not require replay snapshotting when retry is disabled.
- [x] Android upload snapshot cleanup cannot delete active snapshots.
- [x] iOS validator rejects Perl persistent env mutation.
- [x] Android runtime connectivity tests observe production OkHttp retry-on-connection setting.
- [x] Android close stress source audit rejects real wall-clock timeout primitives.
- [x] Focused tests and diff checks pass.

## Follow-up

- The iOS PR-triggered workflow still needs a repository/GitHub-level trusted-root decision: a PR can edit the workflow and its validator in the same clean checkout. Local validator hardening cannot self-bootstrap trust for malicious workflow changes; solve this with default-branch trusted workflow / branch protection configuration.

## Blocked by

None - can start immediately.

## References

- Spec: `docs/superpowers/specs/2026-07-08-network-review-closeout-hardening-design.md`
- Plan: `docs/superpowers/plans/2026-07-08-network-review-closeout-hardening.md`
