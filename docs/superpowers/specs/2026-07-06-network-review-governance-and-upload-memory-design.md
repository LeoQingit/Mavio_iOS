# Network Review Governance And Upload Memory Design

## Context

The latest 12-agent read-only review found no P0 runtime failures. The remaining work is a small set of governance correctness fixes plus two Android memory/snapshot semantics issues:

- Current review docs point at older final verification evidence and omit open HITL/governance items.
- Completed issue metadata claims are stronger than the files support.
- Stale cross-repo pin variable wording is not fail-closed in review docs.
- A URL input-defense deferred issue says it can start immediately.
- Android endpoint models keep mutable `Map`/`List` references supplied by callers.
- Android `UploadData` protects callers with defensive copies but the OkHttp transport path pays an extra public getter copy.
- Gemini memory-backed upload overloads need to be documented and tested as small-payload APIs; large uploads should prefer file-backed overloads. No hard payload cap is added in this batch.

URL/host/path/baseURL runtime input-defense hardening remains explicitly out of scope.

## Decisions

### Governance Docs

`docs/network-review/README.md` will continue to be the current entry point. It must point at the newest Round 4 and P2 follow-up verification records, list all still-open human-owned GitHub/HITL setup items, and keep URL input-defense deferrals visibly deferred.

Historical review docs can remain historical, but current guidance must not present old `MAVIO_ANDROID_REF` / `MAVIO_IOS_REF` variables as the active cross-repo pin mechanism. The active mechanism is the checked-in pin files:

- iOS `.github/network-ci/android-ref.txt`
- Android `.github/network-ci/ios-ref.txt`

`Scripts/validate-network-ci-config.rb` should fail if current review docs reintroduce those stale mutable variable names outside explicitly historical/superseded context.

### Issue Metadata

Completed phase issues that are used by current trackers must have `Status: complete` and `Label: complete` near the top. Deferred URL input-defense issues must not say `Blocked by: None - can start immediately`; they should point at the explicit user deferral/backlog instead.

### Android Endpoint Snapshot Semantics

Android `Endpoint` should snapshot caller-provided collection inputs at construction time:

- `headers.toMap()`
- `queryItems.toList()`

`RequestBody.Form` should snapshot `fields.toMap()` at construction time. This preserves public read-only interfaces while matching iOS value semantics more closely and preventing async mutation races before request preparation.

### Android UploadData Transport Access

`NetworkTask.UploadData` keeps its public defensive-copy getter. Add an internal transport accessor that returns the stored array without another copy, and use that only inside the Android networking module transport/preparation internals. This reduces the extra transport copy while preserving caller isolation.

Tests must prove:

- Caller mutation after `UploadData` construction does not affect sent bytes.
- Public `task.data` still returns defensive copies.
- The transport path can use the internal accessor rather than the public copying getter.

### Gemini Memory-Backed Upload Semantics

No global `NetworkTask.UploadData` cap is added. No endpoint-level hard cap is added now.

Gemini `fileData` / `Data` overloads are documented and tested as memory-backed small-payload APIs. File-backed overloads are documented and tested as the preferred path for large uploads.

iOS does not need to mirror Android's internal accessor mechanism. It only needs the same API-level semantic documentation/tests: memory-backed overload for small payloads, file-backed overload preferred for large payloads.

## Testing

Use TDD in vertical slices:

1. Governance validator tests fail on stale current docs and pass after doc cleanup.
2. Android model tests fail when mutable endpoint/form collections are changed after construction, then pass after snapshots.
3. Android upload transport tests fail when the transport path touches the public copying getter, then pass after internal accessor use.
4. Gemini endpoint tests/source-shape tests fail without small-payload/file-backed wording, then pass after KDoc/doc comments/test assertions.

Final verification should rerun:

- iOS `ruby Scripts/validate-network-ci-config.rb`
- iOS `xcodebuild ... NetworkWiringTests`
- Android `:mavio-network:test :mavio-app-networking:test`
- Android network CI validator

Read-only review agents must report no unresolved P0/P1/P2 in the implemented scope.
