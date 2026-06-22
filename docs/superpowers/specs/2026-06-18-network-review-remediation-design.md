> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-p2-p3-final-remediation-design.md`, `docs/superpowers/specs/2026-06-19-network-p2-p3-hardening-design.md`, `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Review Remediation Design

## Goal

Fix the issues confirmed from the Claude review while preserving the current `Endpoint<Response>` network architecture and avoiding a Moya migration.

## Decisions

- Treat external upload URLs as opaque signed URLs. Existing percent-encoded query bytes must not be decoded and re-encoded during request preparation.
- Keep cross-flight `onRefreshFailed()` semantics: one notification per failed refresh flight, not global once. This matches the previous decision that later independent refresh failures must not be swallowed.
- Make refresh single-flight sharing explicit in the package surface by exposing a shared coordinator dependency for clients that intentionally create multiple `NetworkClient` values.
- Replace public `ResponseDecoder` enum cases with constrained factories so common decoder misuse is rejected at compile time.
- Keep GCS/Gemini vendor-specific URL validation in app request modules, but keep the current package-level upload response policy for this pass. A more generic status-policy abstraction can follow once there is another non-GCS policy.
- Default generated URLSession delegate work away from the main queue. Progress callbacks remain serial and non-main by default, with an explicit callback queue option.
- Preserve integer precision in `JSONValue` for unsigned values that fit `UInt64`.

## Scope

This remediation covers:

- P0 signed external URL query preservation.
- Refresh/coordinator API and tests for proactive success, cross-flight notification, and external upload 401 behavior.
- `ResponseDecoder` compile-time factory constraints and call-site migration.
- Session/progress boundary fixes: non-main delegate queue, explicit progress callback queue.
- `JSONValue` large unsigned integer support.

This remediation does not publish OpenSpec changes or issue tracker tickets because this workspace has no `.openspec`, issue tracker config, or `.git` repository.

## Testing

Every production behavior change starts with a failing XCTest:

- Package tests under `Packages/MavioNetwork/Tests/MavioNetworkTests`.
- Host wiring tests under `MavioTests/NetworkWiringTests.swift`.

Final verification commands:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
xcodebuild test -project /Users/leoqin/Developer/Mavio/mavio_ios/Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
rg -n "print\\(|TODO|TBD|Authorization|x-goog-api-key" /Users/leoqin/Developer/Mavio/mavio_ios/Mavio /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_ios/MavioTests
```
