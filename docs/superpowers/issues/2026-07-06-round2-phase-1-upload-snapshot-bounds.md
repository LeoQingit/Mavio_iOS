Status: complete
Label: complete

## What to build

Bound replay-safe upload-file snapshots on iOS and Android so oversized files fail before upload, partial snapshot files are cleaned, and marker creation failure does not leave unmanaged temp directories.

## Acceptance criteria

- [x] iOS replay-safe `uploadFile` larger than the internal snapshot limit throws an invalid-request error before transport upload starts.
- [x] Android replay-safe `uploadFile` larger than the same internal snapshot limit throws an invalid-request error before transport upload starts.
- [x] iOS verifies snapshot marker creation before copying the upload body.
- [x] Partial snapshot directories are cleaned on snapshot failure.
- [x] Existing upload replay mutation tests still pass.

## Blocked by

None - can start immediately.
