# Provider-Bound Epoch Context And Post-Await Delivery

Status: ready-for-agent
Type: AFK

## What to build

Make ambient request epoch inheritance provider-aware on iOS and Android, and ensure iOS parent tasks revalidate the lease after child task completion before returning success or ordinary errors.

## Acceptance criteria

- [ ] Same-provider nested work still inherits the original epoch lease.
- [ ] Foreign-provider nested work acquires and installs its own lease, then restores the caller context.
- [ ] Retiring client B cancels a B request nested under client A.
- [ ] iOS retirement between child completion and parent resumption suppresses both success and ordinary-error delivery.
- [ ] Focused tests pass on both platforms.

## Blocked by

None - can start immediately.
