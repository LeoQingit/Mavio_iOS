# Auth Fail-Fast and External Authorization Stripping

Status: ready-for-agent

## What to build

Prevent authenticated first-party requests from silently becoming anonymous requests, and prevent external destinations from receiving first-party bearer credentials through explicit headers.

## Acceptance criteria

- [ ] Authenticated Mavio endpoints fail before network execution when no auth session is available.
- [ ] Authenticated Mavio endpoints fail before network execution when the available token is empty.
- [ ] `.auth: .none` endpoints keep current behavior.
- [ ] External prepared requests strip explicit `Authorization`.
- [ ] External prepared requests keep explicit `x-goog-api-key`.
- [ ] Existing app upload endpoints still build correctly.

## Blocked by

None - can start immediately.
