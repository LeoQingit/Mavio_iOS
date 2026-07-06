# Multi-Agent Strict Network Review — 2026-06-30

> 2026-07-01 reconciliation note: this report is retained as the point-in-time
> strict review input. Several Medium findings below were subsequently fixed,
> contract-locked, accepted as explicit risk, or intentionally deferred. Treat
> the status table in this note and `docs/network-review/README.md` as the
> current routing layer before opening new work from the original findings list.

## 2026-07-01 Resolution Status

| ID | Current status | Source of truth |
|----|----------------|-----------------|
| F1 | Complete — HTTP `429`/`503` Retry-After/backoff implemented and fixture-locked on both platforms. | `docs/superpowers/issues/2026-06-30-network-http-status-retry-after-backoff.md` |
| SEC-F01 | Complete — production logging defaults are Noop/opt-in. | `docs/superpowers/issues/2026-06-30-network-production-logging-default-noop.md`, `docs/superpowers/issues/2026-06-30-network-app-logger-production-default.md` |
| F2 | Accepted risk — `.replaySafe` remains caller-owned and documented; no idempotency-key API added in this slice. | `docs/superpowers/issues/2026-06-30-network-replaysafe-auth-replay-accepted-risk.md` |
| T1 | Complete — iOS dedicated upload sessions inherit parent runtime/security configuration before applying upload timeouts. | `docs/superpowers/issues/2026-06-30-ios-upload-session-inherits-parent-configuration.md` |
| T2 | Complete — `NetworkClient.close()` now cancels active iOS dedicated upload timeout sessions; normal upload completion still unregisters and finish-invalidates. | `docs/superpowers/issues/2026-07-01-client-close-upload-session-cancellation.md` |
| FRM-1 | Complete as contract hardening — current HTML form-body semantics are preserved, shared-fixture locked, and documented separately from query encoding. | `docs/superpowers/issues/2026-06-30-network-form-encoding-contract-fixtures.md` |
| DEC-1 / ERR-1 | Complete as contract hardening — current JSON/error semantics are preserved, shared-fixture locked, and documented. | `docs/superpowers/issues/2026-06-30-network-decoder-error-contract-hardening.md` |
| M1 | Complete — Android production `close()` is non-blocking; explicit waiting semantics live in `closeAndDrain()`. | Android `mavio-network` commits `344b1fc` / `61719b5`; no `runBlocking` remains under Android production `src/main`. |
| M2 / M3 | Complete — cancellation and fatal JVM `Error` paths are covered by later Android hardening issues. | `docs/superpowers/issues/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`, `docs/superpowers/issues/2026-06-30-android-retry-after-fatal-error-escape.md` |
| M5 | Complete — Android endpoint pipeline helper allocation churn reduced. | `docs/superpowers/issues/2026-07-01-android-endpoint-pipeline-helper-reuse.md` |
| DR1-DR4 | Closed — review docs reconciled; DR4 corrected and the remaining port-check concern stays in the URL input-defense deferral backlog. | `docs/superpowers/issues/2026-06-30-network-review-docs-drift-dr1-dr4.md` |
| SEC-F02 / URL-host-path hardening | Deferred by user decision for this runtime/parity batch. | `docs/superpowers/issues/2026-06-28-network-deferred-url-input-defense-backlog.md` |

Remaining non-deferred code-level items from this report are Low/Info only unless a future
review reclassifies them with fresh evidence.

Scope: full rigorous audit of the cross-platform network framework — iOS `MavioNetwork`
(Swift Package, ~6.8k LOC src / ~16k LOC tests) and Android `mavio-network` (Kotlin,
~4.8k LOC), plus app-layer wiring on both sides. Conducted by six parallel review agents,
each owning one dimension with non-overlapping file scope, then cross-validated and
consolidated. Per-dimension working reports were produced for: (1) iOS transport/lifecycle,
(2) iOS pipeline/auth/retry concurrency, (3) iOS encoding/decoding/architecture,
(4) cross-platform security, (5) Android quality/resource/concurrency, (6) iOS↔Android parity.

All findings were checked against the actual code with file:line evidence, and against the
"Intentional Deferrals" list in `docs/network-review/README.md` so known-deferred items are
not reported as fresh bugs.

---

## Overall verdict

**Production-grade and defensively engineered on both platforms. No Critical and no High
confirmed defects in any dimension.** The worst issues across the entire framework are
**Medium**. iOS↔Android replication fidelity is **~96%** with only two observable wire
divergences, both pre-documented as intentional.

The classes of bug that usually sink a hand-rolled network stack were specifically hunted and
found to be **handled correctly and test-covered**:

- `CheckedContinuation` resumed **exactly once** on every terminal path (single funnel under lock).
- `URLSession`↔delegate↔client **retain lifecycle** correct; owned sessions invalidated on deinit.
- **Single-flight token refresh** with no thundering-herd and no stale-token-after-refresh window (iOS actor; Android Mutex).
- OkHttp `Response`/`ResponseBody` **closed on every path**; coroutine cancellation cancels the in-flight `Call`.
- **Credential redaction** is structural (log event model never carries header values/bodies/tokens).
- **SSRF allowlist, path-traversal defense, redirect auth-stripping, and header-injection blocking** are all real runtime controls enforced symmetrically with shared contract fixtures.
- TLS note, reconciled 2026-07-05: this review used "TLS pinning" too broadly. Current production code enforces TLS 1.2/1.3 constraints and keeps DEBUG proxy trust out of release builds, but production certificate/SPKI pinning is not enabled and remains a HITL security decision.

---

## Consolidated findings (deduplicated, severity-ranked)

Severity: there are no Critical/High items. ID prefixes map to the owning dimension
(T=transport, F=pipeline/auth, FRM/QRY/DEC/ERR/PRP/ARCH=encoding/arch, M/L=Android, SEC=security, D/DR=parity).

### Medium — worth scheduling

| ID | Platform | File:line | Issue | Why it matters |
|----|----------|-----------|-------|----------------|
| **F1** | both | `Core/TransportRetryPolicy.swift` / `.kt` (whole pkg) | **No `Retry-After` / 429 / 503 handling anywhere.** 429/503 exist only as `HTTPStatusCode` enum cases; nothing keys retry/backoff on them. *Verified by grep.* Not in the deferrals list. | Client backoff ignores server throttle hints → can hammer a rate-limited/over-loaded backend. Real functional gap. |
| **SEC-F01** | both | iOS `AppNetworkLogger.swift:32`; Android `AppNetworkLogger.kt:7` | Network logging wired **ON in production**; Android default sink is `System.err.println`. *Verified.* | Events are metadata-only (no tokens), but emitting request metadata to release logs/stderr is recon-aiding and undesirable in a shipped app. Gate behind debug/flag; on Android use `android.util.Log` or default to Noop. |
| **F2** | both | `Core/EndpointReplayRules.swift:8`; `EndpointPipeline.swift:183` | `.replaySafe` makes **any** method (incl. POST/upload) eligible for 401→refresh→replay; body re-sent → possible **server-side double execution**. | Correct by design (opt-in; default `.automatic` = GET/no-body only) but has **no idempotency assertion/guardrail**. Add an explicit guard + doc. |
| **T1** | iOS | `Session/NetworkSession.swift:109` | `makeUploadSession` copies only `protocolClasses`; **drops parent TLS min/max, cookie policy, cache policy, cellular/expensive/constrained flags** and rebuilds from upload-preset defaults. | Upload-optimized requests silently run under preset policy, not the client's configured security/behavior policy. |
| **FRM-1** | iOS | `Core/FormURLEncoder.swift:29-34` | Form encoder uses `%20`→`+` and allows reserved `*` (`-._*`). *Verified.* Diverges from the RFC3986 query encoder. | Non-conformant `application/x-www-form-urlencoded`; two divergent percent-encoders coexist (see ARCH-1). |
| **DEC-1** | iOS | `Core/ResponseDecoder.swift:46` | `.json` decode ignores `HTTPURLResponse` content-type and has no empty/204 branch. | Empty/204 → opaque `.decodingFailed` instead of a clear empty-body signal. |
| **ERR-1** | iOS | `Core/NetworkError.swift:163,376` | Backend error bodies **>256 KB silently lose the `detail` field** (`detail: nil`, omitted on encode). | Undocumented lossy error contract; large structured backend errors become detail-less. |
| **QRY-1** | iOS | `Core/URLQueryEncoder.swift:43` | `encode(Encodable)` round-trips via `JSONSerialization` → Int64/UInt64 precision loss / exponential rendering beyond 2^53. | Latent (no in-package call site today) but a foot-gun if used. |
| **M1** | Android | `auth/TokenRefreshCoordinator.kt:118`; `AppAuthSessionCoordinator.kt:140` | Both `close()` use `runBlocking` to drain flights → blocks the calling thread, can stall on a constrained dispatcher / waits for in-flight commit. | Teardown can block or stall the caller. |
| **M2** | Android | `session/OkHttpNetworkTransport.kt:330-349` | Callback `catch (Exception)` wraps into `RequestFailed` **before** re-checking `CancellationException`. | Cancellation semantics masked inside the callback (mitigated only by outer `execute`/`mapTransportFailure` re-check). Rethrow `CancellationException` first. |
| **M3** | Android | `core/EndpointPipeline.kt:108-131` | `catch (Throwable)` treats JVM `Error` (OOM/StackOverflow) as a retryable `RequestFailed`. | Feeds fatal VM errors into the retry loop instead of failing fast. Catch `Exception`, not `Throwable`. |
| **M4** | Android | `session/OkHttpNetworkTransport.kt:284-339` | Full body buffering runs synchronously on the OkHttp dispatcher callback thread. | Safe (cancel still cuts it; capped 256 KiB) but unbounded-in-time on a pool thread; mitigated by `callTimeout`. |
| **M5** | Android | `core/EndpointPipeline.kt:31` | `eventRecorder`/`requestPreparer` are `get()` props re-allocating on every access → whole pipeline re-allocated per `send()`. | Avoidable per-request allocation churn. |
| **T2** | iOS | `Core/EndpointPipeline.swift:363` | Throwaway per-upload `ManagedURLSession` torn down with lenient `finishTasksAndInvalidate()`. | Relies on "one task per session"; a future second task would finish rather than cancel. Use `invalidateAndCancel()`. |

### Low — robustness / consistency

- **iOS pipeline:** F3 proactive `.reuseIfValid` refresh-fail hands back stale token for one (correctly-terminal) attempt; F4 no single global retry cap (relies on two independent guards staying in sync — add a backstop ceiling); F5 completed flight lingers in `inFlights` until async clear (benign).
- **iOS transport:** T3 byte-limit off-by-≤1 between delegate vs raw path; T4 exempt non-diagnostic statuses drain body to EOF (memory capped, time/bandwidth not); T5 dead raw-fallback path houses T3/T4; T6 collector keyed by reusable `task.taskIdentifier` (safe via register-before-resume).
- **iOS encoding/arch:** FRM-2 `addingPercentEncoding ?? value` can emit unencoded `&`/`=` on nil; QRY-2 `NSNull` silently dropped; DEC-2 `.empty` rejects any 2xx body (undocumented strictness); ERR-2 `NetworkError` not `Equatable`/`Sendable`-declared; ERR-3 `.unknown` case effectively dead; PRP-1 `.data` body sets no Content-Type while `.form` adds charset but `.json` doesn't; PRP-3 misleading "use queryItems" message for upload tasks; ARCH-1 two divergent percent-encoders; ARCH-2 public `URLQueryEncoder` unused in-package.
- **Android:** L1 `TransportRetryPolicy()`/`EndpointFailureClassifier()` instantiated twice per branch; L2 too-many-redirects branch doesn't `call.cancel()` (harmless asymmetry); L3 `ThreadLocal`-based flight identity (fragile if op hops threads); L4 `URI(value)` can throw bare `URISyntaxException` not mapped to `NetworkError.InvalidUrl`; L6 transient detection partly substring-matches `IOException.message` (version/locale fragile).
- **Security:** SEC-F02 iOS `UploadURLValidator.swift` enforces https + host pin + path restriction but **not** port==443 (Android `UploadURLValidator.kt` does) — already tracked/deferred in `2026-06-27-ios-upload-url-port-validation-parity.md`.

### Info / verified positives

- **Parity ~96%.** Every iOS component has a behavioral Android counterpart; **no missing components**; all six shared contract fixtures consumed by both test trees against the same physical files. Only two divergences remain, both **documented-intentional**: **D1** `X-App-Time` precision (iOS whole-second `.iso8601` vs Android `Instant.toString()` with millis) and **D2** redirect hop cap (iOS uncapped/~16 platform vs Android `MaxRedirectCount=5`).
- Security posture LOW: structural token redaction, redirect auth-stripping (same-origin + replay-safe gate on both sides), runtime SSRF allowlist with full private/loopback/link-local/CGNAT/NAT64 blocklist, 3-layer path-traversal defense, RFC header name/value validation, Proxyman MITM `#if DEBUG`-only, TLS 1.2/1.3 constraints, memory-only caches, cookies disabled, `urlCredentialStorage=nil`, cleartext gated to a debug test host. Reconciled 2026-07-05: this is not production certificate/SPKI pinning.
- iOS positives: header sink strips `Authorization`/`Host`/`X-Forwarded-*`; `JSONValue` decodes Bool-before-Int avoiding the NSNumber boolean trap (uses Codable, not JSONSerialization); status categorization by range so unknown 2xx still succeeds; GET/DELETE-with-body rejected up front.

---

## Docs drift to reconcile (in `docs/network-review/README.md` & the three-round review)

The prior review docs are now **stale in the conservative direction** — several "open divergences"
have since been aligned in code:

- **DR1 (High):** Query **raw-byte parity is now ALIGNED**, not deferred. iOS uses a custom unreserved-only byte encoder (`EndpointRequestPreparer.swift:363`); both contract tests hard-assert cross-platform byte equality. README/README-cited deferral is out of date.
- **DR3 (High):** Upload **long-timeout profiles are now production-wired** to GCS/Gemini on both sides (not test-only). The P0 upload-timeout concern is closed.
- **DR2 (Med):** iOS upload progress mid-stream `1.0` is **fixed** (capped at `Double(1.0).nextDown`, matching Android).
- **DR4 (corrected):** The parity agent claimed `UploadURLValidator.swift` "no longer exists" — **this is wrong.** It exists at `mavio_ios/Mavio/Requests/UploadURLValidator.swift` (verified) and is live code referenced by `GCSRequests.swift`/`GeminiUploadRequests.swift`. SEC-F02 (missing port check) therefore stands.
- DR5/DR6: `X-App-Time` and redirect-cap doc claims remain accurate (= D1/D2).

---

## Historical Recommended Action Order

This action list is preserved as the original 2026-06-30 review output. Use the
resolution table at the top of this document and `docs/network-review/README.md`
for current routing; many items below were later closed, accepted, or deferred.

1. **F1** — add `Retry-After` / 429 / 503 backoff (true functional gap, not deferred).
2. **SEC-F01** — gate production network logging; replace Android `System.err` default sink.
3. **F2** — add an idempotency guardrail/assertion for `.replaySafe` non-idempotent replay.
4. **T1** — propagate the parent session's security-relevant config into the upload session.
5. **M2 / M3 / M1** — rethrow `CancellationException` first; catch `Exception` not `Throwable`; reconsider `runBlocking` in `close()`.
6. **FRM-1 / DEC-1 / ERR-1** — form-encoder conformance; `.json` empty/content-type handling; large-error `detail` truncation contract.
7. Reconcile docs drift **DR1–DR4** in the review README so audit history matches current code.
