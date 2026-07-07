Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-review-p1-remediation.md`

## What to build

Tighten iOS app coverage enforcement so critical app networking/request files cannot lose coverage while the aggregate `Mavio.app` target coverage remains green.

## Acceptance criteria

- [ ] `Scripts/run-network-coverage.sh` parses the app `xccov --json` report at file granularity.
- [ ] Critical files under `Mavio/Networking` and `Mavio/Requests` must appear with executable lines.
- [ ] Each critical file must meet the agreed minimum file coverage threshold, separate from aggregate target coverage.
- [ ] A deterministic validator test or sample report proves a missing/low critical file fails the gate.

## Blocked by

None - can start immediately.
