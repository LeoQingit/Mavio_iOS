# iOS New Epoch Can Open Before Old Refresh Transport Is Prevented

Status: needs-triage

## Decision

Recorded on 2026-07-13 and explicitly deferred from the current implementation batch.

## Finding

iOS state and commit effects are epoch-fenced, but the transition can open a new epoch before an old refresh callback is synchronously prevented from beginning transport. Stale results cannot commit into the new session, yet obsolete network work can still start.

## Future acceptance criteria

- Epoch retirement closes old refresh admission before new-epoch admission opens.
- Already admitted old work is cancelled and stale results remain unable to commit.
- Transition ordering remains deadlock-free and does not make the auth state machine heavier than necessary.
