# MavioNetwork Final Review Remediation Design

## Goal

Close the remaining Medium/Low findings from the post-hardening review without preserving ambiguous legacy behavior. The network layer should keep one safety policy per concern, require explicit opt-in for insecure debugging behavior, expose reachable configuration on common constructors, and keep expensive compile probes out of the default test path.

## Decisions

- Path safety is centralized in one internal helper and reused by `MavioPath`, `ExternalDestination`, and `NetworkEnvironment`.
- Encoded forward slash and backslash are rejected in the raw path and in one decoded layer. Raw or percent-decoded `.` and `..` segments are rejected. Literal dotted segments such as `.refresh-token` remain valid.
- DEBUG proxy trust is explicit delegate injection only. `environment.isDebug` no longer wires an insecure trust delegate automatically.
- `ProxymanDelegate` creation is the explicit opt-in signal. It no longer carries an `isDebugMode` boolean.
- The common `NetworkClient` initializer accepts `SessionConfiguration`, defaulting to `.default`.
- Compile-time API probes are gated behind `RUN_COMPILE_PROBES=1` so normal XCTest runs stay deterministic.
- Client lifetime guidance is documented in public API comments and app wiring notes: long-lived clients should be reused to preserve refresh single-flight behavior.
- A real `URLSession` refresh retry regression test verifies 401 -> refresh -> retry header replacement through `URLProtocol`.

## Non-goals

- No compatibility shim for `makeCustomSession(isDebugMode:)`.
- No external host-policy type system in this pass.
- No large pipeline rewrite beyond low-risk cancellation/logging cleanup that is covered by existing tests.
