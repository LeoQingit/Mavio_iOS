Status: ready-for-agent

## What to build

Harden iOS network CI validation so workflow, job, or step env cannot lower iOS coverage thresholds or narrow critical coverage file patterns.

## Acceptance criteria

- [ ] The validator rejects CI env overrides for package coverage minimum, app target name, app coverage minimum, critical coverage minimum, and critical coverage patterns.
- [ ] Local manual overrides in `Scripts/run-network-coverage.sh` remain possible outside CI workflow validation.
- [ ] The current checked-in workflow passes with policy defaults.

## Blocked by

None - can start immediately.
