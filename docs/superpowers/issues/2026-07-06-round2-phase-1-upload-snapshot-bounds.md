## What to build

Bound replay-safe upload-file snapshots on iOS and Android so oversized files fail before upload, partial snapshot files are cleaned, and marker creation failure does not leave unmanaged temp directories.

## Acceptance criteria

- [ ] iOS replay-safe `uploadFile` larger than the internal snapshot limit throws an invalid-request error before transport upload starts.
- [ ] Android replay-safe `uploadFile` larger than the same internal snapshot limit throws an invalid-request error before transport upload starts.
- [ ] iOS verifies snapshot marker creation before copying the upload body.
- [ ] Partial snapshot directories are cleaned on snapshot failure.
- [ ] Existing upload replay mutation tests still pass.

## Blocked by

None - can start immediately.
