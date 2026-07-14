# Preserve successful iOS login commit result across close

Status: complete
Priority: P2

## What to build

When a login commit enters its authorized write boundary and successfully updates `UserCore`, a following coordinator close must not make the operation report `false`. A newer login must continue to supersede the old commit.

## Acceptance criteria

- [x] Close after a successful `UserCore` write yields `commitAuthSession == true`.
- [x] The committed token, generation, and login-required state agree with the returned result.
- [x] Close before write-boundary entry still yields `false` and performs no token write.
- [x] A newer login after the old write still supersedes the old commit and yields `false`.
- [x] Focused and full iOS app/network tests pass.

## Blocked by

None functionally; execute after `2026-07-13-ios-pre-cancel-request-admission.md` to avoid overlapping test-file edits.

## Resolution

Close-specific cleanup preserves a pending login commit only after its exact authorization crosses the write boundary. The post-write close, pre-write close, and newer-login supersession regressions passed; the exact post-write regression is registered in the unit, coverage, and validator manifests. A separate full-target race found during final review was reproduced, corrected with a pre-write test gate, and approved after 20/20 focused and 182/182 complete `NetworkWiringTests` runs.
