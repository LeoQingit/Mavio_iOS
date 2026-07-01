# iOS Transient Retry Budget Pre-Sleep Design

## Context

The iOS endpoint pipeline already applies remaining resource-budget checks before retrying HTTP `429` and `503` responses. Transient transport retries still calculate a retry delay and enter the retry sleeper before checking whether another attempt may start.

This creates an observable semantic gap: a request with no remaining resource budget can still wait in a retry backoff before failing. Android's logical retry budget rejects over-budget waits before delaying.

## Decision

Keep the existing public retry API and retry eligibility rules unchanged. Before sleeping for a transient transport retry, iOS must reject the retry when the selected backoff delay does not fit within the remaining resource budget.

The implementation should reuse the existing retry-budget math used by HTTP status retry. It should not add public API, alter URL/host/path/baseURL validation, change retry attempt counts, or modify auth replay semantics.

## Acceptance Criteria

- Transient transport retry does not call the retry sleeper when the backoff delay exceeds the remaining resource budget.
- The original request failure is surfaced when the retry is rejected for budget reasons.
- Existing successful transient transport retry behavior is preserved when the delay fits the remaining budget.
- HTTP status retry behavior remains unchanged.
- Focused iOS package tests pass.

## Non-Goals

- No URL, host, path, baseURL, or SSRF input-defense changes.
- No Android runtime changes.
- No public API changes.
- No retry attempt budget expansion.
