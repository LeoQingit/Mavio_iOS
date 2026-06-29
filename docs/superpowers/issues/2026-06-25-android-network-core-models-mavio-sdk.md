# Android Network Core Models And Mavio SDK

Status: superseded-by-implemented-port

## What to build

Port the core endpoint model layer and the Mavio backend SDK endpoint contract to Kotlin. This slice should establish the reusable model vocabulary, JSON decoder behavior, network error hierarchy, and Mavio auth/user/verification endpoint factories so later request preparation and transport work has stable types to build on.

## Acceptance criteria

- [ ] Endpoint, destination, task, body, status-code, response decoder, body limit, cache policy, replay policy, and network error models exist in the core module.
- [ ] JSON decoding uses kotlinx.serialization behind response decoder helpers.
- [ ] Empty decoder behavior matches iOS: empty, `null`, and `{}` are accepted; semantic non-empty payloads are rejected.
- [ ] JSON decoder rejects empty bodies, matching iOS current behavior.
- [ ] Mavio auth, user, and verification endpoint factories match current iOS paths, methods, auth policies, cache policy, and decoders.
- [ ] Mavio backend SDK models preserve current snake_case fields and external enum variant names.
- [ ] Focused core model and Mavio SDK tests pass.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-gradle-workspace.md`

## Superseded

This was an initial Android port slice. The Android core model and Mavio SDK surface have since been implemented and reviewed through later runtime parity, strict-review, and contract-hardening work. Retain this file as original slice history; verify against current Android source/tests before reopening any remaining gap.
