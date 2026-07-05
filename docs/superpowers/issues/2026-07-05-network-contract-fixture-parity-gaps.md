Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Add shared contract fixture coverage for known redirect and upload-progress parity drift points.

## Acceptance criteria

- [ ] `redirect-policy.json` includes a multi-hop case documenting Android's 5-hop cap and iOS's system-managed cap as an intentional platform difference.
- [ ] iOS and Android redirect fixture tests consume the new case without overclaiming byte-for-byte parity where behavior is intentionally different.
- [ ] `upload-progress.json` includes a case where transport emits `1.0` before decode success.
- [ ] iOS and Android fixture tests prove terminal upload progress is not externally emitted before decode success.
- [ ] Android bundled fixture mirror hashes are regenerated and match iOS canonical fixtures.

## Blocked by

None - can start after or alongside runtime slices.
