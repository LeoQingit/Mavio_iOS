# Network Review P2 Follow-Up Design

## Goal

Resolve the latest multi-agent P2 findings without widening scope into deferred URL/host/path/baseURL input-defense work.

## Scope

Included:

- Android Gemini forwarded init 401 replay behavior.
- Cross-repo release-pair pin alignment.
- iOS app placeholder session-store visibility.
- Review README and local issue tracker drift.

Excluded:

- `UploadURLValidator` control-character, path, host, port, SSRF, path traversal, base URL, or adjacent URL input-defense hardening.
- Human-only GitHub ruleset enforcement, except for keeping operator docs accurate.

## Design

### Android Gemini forwarded init replay

`GeminiUploadEndpoints.forwardedInit(...)` builds a deterministic JSON `POST` body to the Mavio backend. It is safe to replay after a 401-triggered refresh because the body is buffered and contains only init metadata. The endpoint should opt in to `EndpointReplayPolicy.ReplaySafe`, matching the framework's explicit replay gate instead of weakening global POST replay rules.

### Cross-repo pins

The iOS and Android parent repos should pin the reviewed release pair. Since iOS HEAD `1b53a28132d204b7821491bd7e27ab638cf119a6` only adds pin/docs changes after `9f58895`, Android can safely update `.github/network-ci/ios-ref.txt` to the current iOS HEAD so its CI proves parity against the declared release pair.

### iOS UserCore visibility

`UserCore` is an app-side placeholder session store and should not be a public mutable API. The public app-facing auth seed remains `MavioAPIClient.commitAuthSession(...)`. `UserCore` should be internal to the app module unless compile checks reveal a real external consumer. `User` and `Token` can stay public if existing app interfaces or tests require those value types.

### Docs and issue governance

Current operator docs should not advertise removed workflow inputs or stale repo state. Active HITL indexes should link all still-active human setup tickets or mark superseded tickets explicitly. Duplicate TLS pinning decision tickets should have one canonical owner, with the other marked superseded/child to avoid split routing.

## Verification

- Android app-networking tests for Gemini endpoint request shape.
- Android network CI validator after pin update.
- iOS app tests or compile checks after narrowing `UserCore`.
- iOS CI validator after docs/pin updates.
- Targeted stale scans for removed workflow inputs, stale base URL workflow claims, duplicate current TLS routing, and old remote guidance.
- Read-only multi-agent review after all fixes.
