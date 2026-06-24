# Upload File Consistency Check

Status: ready-for-agent

## What to build

Ensure file-backed uploads whose request headers are derived from a local file snapshot still upload the same regular file size at send time. This prevents a stale `Content-Length` from being paired with a changed file.

## Acceptance criteria

- [ ] File-backed direct upload records expected size when building the endpoint.
- [ ] Sending fails fast if the file is missing.
- [ ] Sending fails fast if the file is no longer a regular file.
- [ ] Sending fails fast if the file size changed after endpoint creation.
- [ ] `.uploadData` behavior is unchanged.
- [ ] Successful unchanged file upload still works.

## Blocked by

None - can start immediately.
