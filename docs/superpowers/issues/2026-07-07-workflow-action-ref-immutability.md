Status: ready-for-agent

## What to build

Make local workflow validators reject mutable GitHub Action refs.

## Acceptance criteria

- [ ] iOS validator scans every workflow `uses:` value and requires a 40-character SHA ref.
- [ ] Android validator scans every workflow `uses:` value and requires a 40-character SHA ref.
- [ ] Temporary mutable-ref probes fail validation.

## Blocked by

None - can start immediately.
