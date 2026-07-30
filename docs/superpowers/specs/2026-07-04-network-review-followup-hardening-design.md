# Network Review Follow-up Hardening Design

## Scope

Fix the actionable findings from the July 4 multi-agent network review while keeping the existing two-platform architecture and shared fixture strategy intact. This slice does not address deferred URL/host/path/baseURL input-defense parity.

## Decisions

1. Keep production traffic behind endpoint-based clients. iOS raw URLSession transport entry points must no longer be ordinary public API. Android already keeps raw transport internal.
2. Public error stringification must be safe by default. Android wrapper errors must not include raw exception messages, file paths, response bodies, tokens, or backend-provided text in `toString()`.
3. Real-backend verification-code files must be bounded inputs. Runners and smoke helpers must reject non-regular files, empty files, multi-line files, and oversized files before reading unbounded content.
4. Cross-repo CI pins must be source controlled. Workflows may not rely on mutable GitHub variables as the only source of the sibling commit under test.
5. Android dependency integrity must be represented in source. Gradle wrapper verification stays in place; dependency artifact verification is added where the environment can generate metadata.
6. Unlimited response collection must not be a silent production OOM path. Existing default 10 MiB behavior stays; explicit unlimited is either removed from public use or made bounded by a hard global ceiling.
7. Android auth-refresh internals should not become a broad public API. Types equivalent to Swift SPI should be `internal` unless public app integration needs them.
8. Historical local real-backend logs containing old raw base URLs or verification codes should be removed from the workspace.

## Architecture

The fix remains conservative. It narrows public surfaces, adds bounded readers and safe stringification, and moves mutable CI inputs into source-controlled files. Shared behavior still flows through `NetworkContractFixtures`; platform-local tests cover platform-specific runtime and script behavior.

## Testing Strategy

Use TDD per vertical slice:

- Android error redaction: add tests that `String(error)` omits raw cause messages.
- Secret file readers: add shell/Swift/Kotlin tests for FIFO/non-regular, oversized, empty, and multiline files.
- iOS raw transport: add source/API surface tests proving raw transport methods are not ordinary public API.
- Unlimited response limit: add tests that hostile large streams fail boundedly instead of retaining unbounded data.
- Android auth refresh API: add source/API tests proving internal-only surface.
- CI pins: add validator tests requiring source-controlled pin files and workflow usage.
- Gradle verification: add validator coverage for dependency verification metadata when present, or a tracked issue if generation is blocked by missing JDK.
- Historical logs: remove ignored local artifacts; no code test required.

## Non-goals

- Do not change URL, host, path, or baseURL input validation.
- Do not redesign streaming response APIs.
- Do not add new public retry/auth/session policy types.
- Do not force-push or alter remote branch topology as part of implementation.
