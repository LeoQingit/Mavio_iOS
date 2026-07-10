Status: ready-for-agent
Labels: test-hardening, android, network

# Kotlin Source Audit Parser Hardening

## What to build

Harden Android `SourceContractAuditTest` parser helpers so braces and parentheses inside Kotlin strings/comments cannot confuse source-shape audits.

## Acceptance criteria

- [ ] Parser regression fixture includes braces and parentheses inside line comments, block comments, raw strings, and escaped strings.
- [ ] Constructor/type body matching ignores delimiters inside those non-code regions.
- [ ] Existing public API/source-shape audits still pass.
- [ ] Focused `SourceContractAuditTest` run passes in `mavio-network`.

## Blocked by

None. Deferred from batch 4 because runtime auth and CI fail-closed fixes were higher priority.
