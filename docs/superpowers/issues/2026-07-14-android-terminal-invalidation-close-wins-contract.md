# Android terminal invalidation close-wins contract

Status: complete
Priority: P2

## What to build

Lock the current internal teardown policy with a deterministic test: if direct coordinator close wins after terminal failure arbitration but before durable clear registration, close remains authoritative, current session state is preserved, the one-shot report remains consumed, and no new epoch lease can be acquired.

## Acceptance criteria

- [ ] A deterministic app-networking test controls the snapshot-to-registration window without production-only synchronization hooks.
- [ ] Close winning that window preserves the token and keeps `loginRequired == false`.
- [ ] The terminal failure gate cannot report twice and the consumed generation binding is not reused.
- [ ] Closed epoch admission rejects new leases.
- [ ] The Android contract documents that production shared access exposes no shutdown API and that direct-owner teardown is close-wins in this window.
- [ ] No production synchronization model is changed.

## Blocked by

None - can start immediately.

## Resolution

- Added a deterministic snapshot-to-registration race test using the existing test seam.
- The test now requires non-null transition admission before signaling the close boundary, preventing a false-positive not-admitted path.
- Locked token preservation, state neutrality, consumed one-shot authority, and closed epoch admission when direct-owner close wins.
- Documented the distinction between non-closeable shared production access and direct-owner teardown.
- No production synchronization source was changed.

## Verification

- Focused regression, full `AppAuthSessionCoordinatorTest`, and `requiredAppNetworkingTests` passed.
- Independent task review found no issues.
- Final adversarial review found and closed the admission-proof gap; focused test and `requiredAppNetworkingTests` passed again, and re-review was clean.
