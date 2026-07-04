Status: blocked-needs-human-api-decision

## What to build

Decide whether iOS `NetworkClient.close()` should own, close, or drain auth sessions the way Android `NetworkClient.closeAndDrain()` does for `DrainableCloseable` auth sessions.

## Acceptance criteria

- [ ] Decide whether to add public close/drain API to iOS auth sessions, keep auth lifecycle app-owned, or introduce an internal close gate only.
- [ ] Document close-during-refresh semantics for token commit after client close.
- [ ] Add iOS tests matching the chosen semantics.

## Blocked by

Human API/lifecycle ownership decision. A silent internal change could break app-owned auth sessions or commit semantics, so this should not be patched as a drive-by runtime fix.
