## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Strengthen Android source/API guardrails so raw transport implementation types are not accidentally exposed as public JVM API.

## Acceptance criteria

- [x] Source audits fail if a public constructor accepts raw `NetworkTransport`.
- [x] Source audits fail if `NetworkTransport` or `OkHttpNetworkTransport` become supported public app-facing APIs.
- [x] Supported `NetworkSessionOwner` reuse remains available without widening raw transport visibility.

## Completion notes

- Android contract now explicitly states Kotlin `internal` is not Java ABI hiding and raw transport classfile visibility is an unsupported artifact.
- `SourceContractAuditTest` locks the caveat and the internal source declarations.
- Verified with `:mavio-network:test --tests 'com.mavio.network.SourceContractAuditTest'`.
- This does not claim Java classfile visibility has been eliminated; doing that would require a broader `NetworkSessionOwner` Kotlin/factory refactor.

## Blocked by

None.
