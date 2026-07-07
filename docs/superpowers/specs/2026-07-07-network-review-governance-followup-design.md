# Network Review Governance Follow-up Design

## Scope

This batch implements the approved non-decision follow-ups from the 2026-07-07 Claude review.

In scope:

- iOS contract fixture content governance.
- Replacement of brittle source-string assertions where behavior can be verified.
- Additional auth-401 replay fixture coverage shared by iOS and Android.
- HITL script encoding and redaction hardening.
- iOS `URLSessionNetworkSession` lifecycle guard tightening.
- Android coverage gate scope expansion for high-risk network classes.

Out of scope:

- REV2-02 refresh terminal behavior narrowing.
- Binary/reflection ABI commitment for Android.
- URL/host/path/baseURL input-defense work.

## Design

Fixture governance follows the existing Android pattern: a manifest of fixture file SHA-256 values is checked in and verified by iOS tests. This makes fixture edits intentional and visible.

Auth replay coverage remains fixture-driven. New cases are added to the shared `auth-401-replay.json` fixture and both platform tests consume the same file. The new cases lock retry interaction before auth replay (`503,503,401,200`) and `POST + never` no-replay behavior.

Script hardening is validator-driven. The Ruby validator must run under US-ASCII locale by forcing UTF-8 at process startup. Both runner scripts redact known verification-code file argument names, including camelCase and Gradle `-P` forms.

iOS session hardening removes the nullable owner fallback from delegate-backed task creation. Managed `URLSessionNetworkSession` instances are expected to have a `ManagedURLSession`; raw `URLSession` fallback must not silently bypass lifecycle checks.

Android coverage gate expansion keeps the current targeted critical-class approach, but includes missing error/classification/decoder/auth classes and adds a branch threshold. This improves signal without turning the gate into a whole-module coverage policy.

## Verification

- iOS fixture loader and auth replay contract tests.
- Android auth replay contract tests.
- `ruby Scripts/validate-network-ci-config.rb` under normal and `LC_ALL=C LANG=C` locales.
- iOS package tests for session lifecycle hardening.
- Android `:mavio-network:check` for Jacoco verification.
- `git diff --check` in touched repos.
