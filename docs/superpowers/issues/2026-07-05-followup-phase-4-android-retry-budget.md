Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Prevent Android retry handling from sleeping when the retry delay consumes the remaining logical request budget and no retry attempt can start.

## Acceptance criteria

- [x] A failing Android test proves HTTP status retry does not currently fail fast when `Retry-After` equals the remaining budget.
- [x] `TransportRetryPolicy` rejects retry delays that consume the full remaining logical budget before callers sleep.
- [x] Existing retry behavior still passes for delays within budget.
- [x] Focused Android retry tests pass.

## Completion notes

- Android network commit: `b611fa8` `fix: reject retry delays that exhaust budget`.
- Android root pin commit: `ef39486` `chore: pin retry budget network module`.
- Verified focused retry tests including Retry-After equality, exceeding-budget, RFC1123 date within-budget, transport beyond-budget, and source guard for both retry branches.

## Blocked by

None - can start immediately.
