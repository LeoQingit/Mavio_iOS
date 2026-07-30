Status: blocked-needs-design

## What to build

Preserve backend `code` and `msg` when a truncated response body contains a huge earlier field before `msg`.

## Acceptance criteria

- [ ] Decide whether response collectors should stream a small top-level backend summary side-channel while reading.
- [ ] Keep retained raw body bounded at 256 KiB.
- [ ] Ensure malformed/truncated non-envelope bodies do not become backend errors merely because they contain `code` and `msg` strings.
- [ ] Add shared fixtures where the large `detail` field appears before `msg`.

## Blocked by

Requires a collector-level design. Once `msg` is beyond the retained prefix, endpoint classifiers cannot recover it from retained bytes alone.
