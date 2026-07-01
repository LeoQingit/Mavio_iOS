# Contract Fixture Loader Smoke Coverage Design

## Context

Both iOS and Android consume shared network contract fixtures from `NetworkContractFixtures`. The specialized contract tests exercise fixture behavior, but the generic loader smoke tests are uneven:

- iOS enumerates all fixtures but only checks that `cases` exists, so an empty fixture can still pass the smoke test.
- Android checks minimum case counts for only five fixtures and omits retry/idempotency, retry HTTP status, and decoder/error mapping fixtures.

## Decision

Strengthen loader smoke tests only. Both platforms should assert every shared fixture can be loaded, has `version == 1`, and has at least the current minimum number of cases.

This is a test-system hardening change. Runtime networking behavior, fixture schema, URL/host/path/baseURL validation, CI configuration, and protocol header policy remain unchanged.

## Acceptance Criteria

- iOS loader smoke covers all eight shared fixture files.
- iOS loader smoke asserts minimum case counts for all eight fixture files.
- Android loader smoke covers all eight shared fixture files.
- Android loader smoke asserts minimum case counts for all eight fixture files.
- Focused iOS and Android loader tests pass.
- No production source files are changed.
