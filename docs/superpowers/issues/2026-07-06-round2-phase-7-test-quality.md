Status: complete
Label: complete

## What to build

Replace or supplement brittle source-string tests with behavior coverage where the review found weak regression signal.

## Acceptance criteria

- [x] iOS dedicated upload timeout session invalidation has behavior coverage.
- [x] Android response decoder streaming guard is stronger than an exact source-string check.
- [x] Backend smoke cleanup-after-failure behavior is tested with fake dependencies or clearly documented as a deliberate source audit.
- [x] Self-audits that only check test names are removed or converted to behavior checks.

## Blocked by

- `2026-07-06-round2-phase-1-upload-snapshot-bounds.md`
- `2026-07-06-round2-phase-2-ios-upload-snapshot-offload.md`
