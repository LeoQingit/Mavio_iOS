# Provider-Bound Epoch Context And Post-Await Delivery

Status: complete
Type: AFK

## What to build

Make ambient request epoch inheritance provider-aware on iOS and Android, and ensure iOS parent tasks revalidate the lease after child task completion before returning success or ordinary errors.

## Acceptance criteria

- [x] Same-provider nested work still inherits the original epoch lease.
- [x] Foreign-provider nested work acquires and installs its own lease, then restores the caller context.
- [x] Retiring client B cancels a B request nested under client A.
- [x] iOS retirement between child completion and parent resumption suppresses both success and ordinary-error delivery.
- [x] Focused tests pass on both platforms.

## Blocked by

None - can start immediately.
