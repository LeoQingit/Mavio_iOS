# Android OkHttp Transport Ownership And Containment Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give pre-callback throwables one Mavio caller owner, return coalesced HTTP/2 `421` responses to Mavio without an OkHttp-internal retransmission, and perform the final owned HTTP/2 pool eviction after call allocations are released.

**Architecture:** Derive one effective OkHttp client for every transport construction. Put a private throwable normalizer first in the application-interceptor list, contain `421` with a paired first network interceptor and last application interceptor, and keep the derived client on the base client's Dispatcher, connection pool, and cache. Extend the existing one-shot owned Dispatcher-idle cleanup with the final pool sweep; borrowed transports still cancel only their own registered calls and never shut down or evict shared resources.

**Tech Stack:** Kotlin/JVM 17, kotlinx-coroutines 1.9.0, OkHttp/MockWebServer 4.12.0, test-only `okhttp-tls` 4.12.0, JUnit 5/kotlin.test, Gradle dependency locking and SHA-256 verification.

## Global Constraints

- Implement against `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` (`Status: Approved`).
- Fixed baselines: Android root `3df06eb34284edc5d7b960b012d6958cac7b67ba`; Android network repository `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`.
- The iOS root/package baselines and the 18 user-owned modified iOS issue/plan documents are out of this slice. Do not modify, stage, reformat, or revert them.
- Keep `OkHttpNetworkTransport`, its wrapper exception, interceptors, markers, and test hooks private/internal. Add no public or SPI interface.
- Existing `IOException` identity is unchanged. Only the new private wrapper is unwrapped by Mavio.
- Fatal `Error` and `CancellationException` identity must reach the caller exactly once. An ordinary pre-callback throwable becomes one `NetworkError.RequestFailed` whose `cause` is the original throwable.

**Integrated registry counts:** Task 1 runs after coordinator Task 1 and sets
the Android network exact count to `92`. In approved phase order, Tasks 2 and 3
run after public cancellation admission and set it to `106` and `108`.
- `421` containment must cover requests with and without bodies. Do not use `RequestBody.isOneShot()` as the fix, disable HTTP/2/coalescing, evict a borrowed pool, or widen Mavio's status retry policy.
- Keep the immediate owned-only pool eviction. Add a final owned-only eviction at Dispatcher idle; do not make `close()` blocking and do not change `NetworkClient.closeAndDrain()` semantics.
- A client derived from a borrowed client must keep the same Dispatcher, connection pool, and cache. Mavio never cancels all borrowed calls, shuts down its executor, evicts its pool, or closes its cache.
- Every regression uses an explicit latch/Dispatcher-idle handshake. No `Thread.sleep`, response delay, short negative timeout, or five-minute keep-alive wait may establish correctness.
- Update `requiredNetworkTests` and `NetworkGradleSmokeTest`'s exact mirror in the same task as each sentinel.
- Every behavior task records behavioral RED, GREEN, and REFACTOR-or-no-refactor,
  then reruns focused and neighboring commands.
- After every task: nested explicit-path commit -> independent nested review ->
  parent explicit gitlink/parent-owned-file commit -> independent parent review
  -> next same-write-set task. No gitlink advance is deferred or batched.
- Every review artifact path beginning `.superpowers/sdd/reviews/` is rooted at
  `/Users/leoqin/Developer/Mavio/mavio_ios`, never the active Android directory.

---

## Exact File Map

### Android network repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- Modify `src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`:
  - Current construction seam: lines 36-93 and `defaultClient` at 842-853.
  - Current owned close/idle cleanup: lines 115-168.
  - Current callback failure mapping: lines 464-472 and `mapTransportFailure` at 764-777.
  - Add effective-client derivation, the private throwable wrapper/interceptor, paired `421` interceptors, and the final owned idle-time pool eviction here only.
- Modify `src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`:
  - Strengthen/rename the current pre-callback upload fatal regression at lines 2995-3033.
  - Extend close coverage adjacent to lines 464-652.
  - Add TLS/SAN/DNS coalescing coverage adjacent to the existing `503` containment tests at lines 1050-1200.
  - Keep new H2 and uncaught-recording helpers private at the bottom of this file; do not create a production test seam or a new helper source file.
- Modify `build.gradle.kts`:
  - Add test-only `com.squareup.okhttp3:okhttp-tls:4.12.0` beside MockWebServer at lines 205-212.
  - Add the seven exact display names below to the `com.mavio.network.OkHttpTransportTest` required group at lines 129-137.
- Modify `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`:
  - Mirror the seven names in `ExpectedRequiredTestGroups` at lines 511-521.
  - Follow the controller boundaries `92`, `106`, and `108` as Tasks 1, 2,
    and 3 land in approved phase order.
- Modify `gradle.lockfile`:
  - Lock `com.squareup.okhttp3:okhttp-tls:4.12.0` only on test configurations. Its existing transitive OkHttp/Okio/Kotlin versions must not move.
- Modify `gradle/verification-metadata.xml`:
  - Add only the SHA-256 entries generated for the pinned `okhttp-tls:4.12.0` module/POM/JAR artifacts.

### Android root repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android`

- Modify `gradle/verification-metadata.xml` only to add the same pinned `okhttp-tls:4.12.0` artifact checksums for parent-root builds.
- Advance only the `mavio-network` gitlink after each corresponding nested task
  commit has an independent clean review.
- Do not modify app modules, app tests, Android workflows, GitHub configuration, or `docs/android-network-contract.md`; the existing contract already says retry-disabled endpoints do not retry and borrowed sessions are not owned.

### Explicit non-files

Do not modify:

- `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`: unwrapping remains local to the transport's private wrapper.
- `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`, `EndpointReplayRules.kt`, or `TransportRetryPolicy.kt`: a caller-visible `421` remains a terminal status under the current policy; this slice only removes OkHttp's hidden follow-up.
- `mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`: body-only `isOneShot()` containment is incomplete.
- `mavio-app-networking/**`: the defect and fix are inside the shared transport module.

---

## Pinned OkHttp 4.12.0 Interfaces And Behavior

Treat these as version-pinned implementation facts, not general OkHttp assumptions.

### Throwable ownership

- `okhttp3/internal/connection/RealCall.kt:512-536`: `AsyncCall.run()` calls `onFailure(IOException)` and then rethrows a pre-callback non-`IOException` throwable. Making the outer chain throw an `IOException` is what selects the callback-only branch.
- Public interfaces used by production:
  - `Interceptor.intercept(chain)` and `Interceptor.Chain.proceed(request)`.
  - `OkHttpClient.newBuilder()`.
  - `OkHttpClient.Builder.interceptors(): MutableList<Interceptor>` with `add(0, interceptor)` to make the normalizer outermost.
- `OkHttpClient.Builder(existingClient)` in pinned source lines 502-512 copies references to the existing `dispatcher`, `connectionPool`, and `cache`; deriving is not acquiring ownership.

Use this private shape:

```kotlin
private class CallbackThrowableIOException(
    val throwable: Throwable
) : IOException("OkHttp interceptor chain failed.", throwable)

private object CallbackThrowableOwnershipInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        return try {
            chain.proceed(chain.request())
        } catch (error: IOException) {
            throw error
        } catch (error: Throwable) {
            throw CallbackThrowableIOException(error)
        }
    }
}
```

`mapTransportFailure` must first select
`(error as? CallbackThrowableIOException)?.throwable ?: error`, then apply the existing fatal, cancellation, `NetworkError`, `Error`, and ordinary mapping order. Do not unwrap arbitrary `IOException.cause` or `suppressed` values.

### HTTP/2 421 containment

- `okhttp3/internal/http/RetryAndFollowUpInterceptor.kt:270-284`: a coalesced `421` returns the same request as an internal follow-up even when `retryOnConnectionFailure(false)` is set.
- `RequestBody.isOneShot()` defaults to false and only blocks body retransmission; it cannot contain bodyless requests.
- Public interfaces used by production:
  - `Builder.networkInterceptors(): MutableList<Interceptor>` with `add(0, HideMisdirectedRequestInterceptor)`, so borrowed network interceptors still observe the real server `421`.
  - Append `RestoreMisdirectedRequestInterceptor` to `Builder.interceptors()`, after borrowed application interceptors, so those interceptors and Mavio observe restored `421`.
  - `Response.headers.newBuilder().removeAll(name)`, `Headers.Builder.add(name, value)`, and `Response.newBuilder().code(...).headers(...).build()`.
- Use internal status `418`: pinned `RetryAndFollowUpInterceptor` has no follow-up branch for it, and pinned `CacheStrategy.isCacheable` lines 290-328 does not cache it.
- Use private marker `X-Mavio-Original-Misdirected-Request` with one exact sentinel value. The network interceptor must remove every server-supplied copy before optionally adding its marker. The application interceptor must always remove the marker and restore `421` only when both the internal status and exact marker match.
- Do not close or replace the response body while translating status/headers; the same body must be collected and closed by the existing `ResponseBodyCollector` path.

Effective-client order must be exactly:

```text
application: CallbackThrowableOwnershipInterceptor, borrowed/default application interceptors..., RestoreMisdirectedRequestInterceptor
network:     HideMisdirectedRequestInterceptor, borrowed/default network interceptors...
```

The existing owned-client `503` hide/restore pair remains unchanged in its relative order.

### Final owned H2 eviction

- `ConnectionPool.evictAll()` removes only idle connections; pinned `RealConnectionPool.kt:119-135` skips an allocated connection.
- `Dispatcher.cancelAll()` is non-blocking, and `Dispatcher.idleCallback` runs after queued/running asynchronous calls reach zero.
- Public interfaces used by production:
  - `Dispatcher.queuedCallsCount()`, `runningCallsCount()`, `idleCallback`, and `executorService.shutdown()`.
  - `ConnectionPool.evictAll()`.
- Add the second `client.connectionPool.evictAll()` inside the existing `didCleanup.compareAndSet(false, true)` block, after idle is proven and before executor shutdown and prior-idle-callback notification.
- Keep the immediate `evictAll()` in `close()` for connections already idle at close entry.

### Test-only pinned interfaces

Add `testImplementation("com.squareup.okhttp3:okhttp-tls:4.12.0")`; it introduces no new production dependency and resolves against already pinned OkHttp/Okio/Kotlin artifacts.

- TLS coalescing: `HeldCertificate.Builder`, `HandshakeCertificates.Builder`, `MockWebServer.useHttps`, `MockWebServer.protocols`, `Dns`, `Protocol.HTTP_2`, `HttpUrl.newBuilder().host(...)`, and `RecordedRequest.sequenceNumber`.
- Cleartext close race: `Protocol.H2_PRIOR_KNOWLEDGE`, `ConnectionPool(maxIdleConnections, keepAliveDuration, unit)`, `connectionCount()`, and `idleConnectionCount()`.

---

## Private Test Helpers

Add only the helpers that remove repeated setup in `OkHttpTransportTest.kt`:

1. `PreCallbackThrowableExecution` data result: caller failure plus recorded uncaught failures. Its runner creates a one-worker Dispatcher, installs a per-thread uncaught handler, executes through owned or borrowed transport construction, closes/shuts down as appropriate, and awaits executor termination before returning. Executor termination is the negative-proof handshake; do not await a "no uncaught" timeout.
2. `withCoalescedHttp2Server { ... }`: creates a root CA, one server certificate with SANs `a.test` and `b.test`, client/server `HandshakeCertificates`, deterministic DNS mapping both names to MockWebServer's address, and an HTTP/2-capable client. It must close server/client resources in `finally`.
3. Reuse the existing `preparedRequest(...)` helper for warm-up, POST/upload, and bodyless GET requests. Use `RecordedRequest.sequenceNumber` plus final `server.requestCount`; do not infer coalescing from elapsed time.
4. `withBlockedHttp2Allocation(ownsClient, block)`: creates a long-keep-alive H2-prior-knowledge pool and a network interceptor with `entered`/`release` latches. The interceptor is the proof that connection allocation exists before `close()`.
5. Reuse the existing `awaitDispatcherDrain(...)` only as a bounded failure guard. Correctness assertions occur after the explicit prior `idleCallback` latch or executor termination.

The TLS helper may be a private function plus local data class in the existing test file. Do not add a reusable production certificate abstraction or a shared fixture file for two tests.

---

## Exact Required Test Identities

Add these seven JUnit display names to both `requiredNetworkTests` and `ExpectedRequiredTestGroups`:

```text
pre callback fatal throwable has one caller owner()
pre callback ordinary throwable has one caller owner()
pre callback cancellation preserves exact caller identity()
retry disabled non replayable endpoint returns coalesced HTTP 2 421 after one wire request()
coalesced HTTP 2 421 does not replay bodyless request()
owned transport close evicts HTTP 2 pool after allocation release()
borrowed transport close leaves HTTP 2 pool dispatcher and cache open()
```

`coalesced HTTP 2 421 does not replay request body()` remains an unregistered
lower-level transport regression. The endpoint-level policy sentinel replaces
it in the required inventory, so Task 2 still contributes exactly two required
identities and the controller ledger remains authoritative.

---

### Task 1: P1 Pre-Callback Throwable Single Ownership

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: injected/owned `OkHttpClient`, `Interceptor`, existing `mapTransportFailure`, and transport ownership flag.
- Produces: one effective derived client, one private callback-deliverable wrapper, exact caller ownership, and unchanged borrowed resources.

- [ ] **Step 1: Write the fatal RED regression**

Rename/strengthen `fatal throwable during async upload body write reaches caller` to `pre callback fatal throwable has one caller owner`.

Keep its real `UploadProgressRequestBody.writeTo` failure. Use a one-worker Dispatcher/executor whose thread records uncaught failures. Construct with `OkHttpNetworkTransport.testing(client, ownsClient = true)`. Assert `assertSame(fatal, callerFailure)`, close the owned transport, await executor termination, then assert the uncaught list is empty.

Current expected RED: the fatal reaches the caller and the uncaught list also
contains the exact same `AssertionError` after pinned `AsyncCall.run()` returns.

- [ ] **Step 2: Write ordinary and cancellation RED controls**

Add `pre callback ordinary throwable has one caller owner`: a borrowed client application interceptor throws one `IllegalStateException`; assert one `NetworkError.RequestFailed`, `assertSame(original, failure.cause)`, Dispatcher idle/termination, and zero uncaught failures.

Add `pre callback cancellation preserves exact caller identity`: a borrowed client application interceptor throws one named `CancellationException`; assert exact identity reaches the caller, then prove Dispatcher completion and zero uncaught failures.

Current expected RED: ordinary failure retains the synthetic OkHttp
`IOException` rather than the original cause, cancellation is classified as
`RequestFailed`, and each original throwable is independently recorded uncaught
by the Dispatcher thread. GREEN must correct both caller classification and the
second uncaught owner.

- [ ] **Step 3: Run Task 1 RED**

From `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback fatal throwable has one caller owner' \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback ordinary throwable has one caller owner' \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback cancellation preserves exact caller identity' \
  --rerun-tasks
```

Expected: fatal fails on the second uncaught owner; ordinary and cancellation
also expose the caller-classification defects described above. No test hangs.

- [ ] **Step 4: Implement the minimal effective-client ownership fix**

In `OkHttpNetworkTransport.kt`:

1. Change the private constructor parameter to a base client and assign `private val client = effectiveClient(baseClient)`.
2. Add `CallbackThrowableIOException` and `CallbackThrowableOwnershipInterceptor` exactly as specified above.
3. In `effectiveClient`, derive with `newBuilder()` and insert the normalizer at application interceptor index zero.
4. In `mapTransportFailure`, unwrap only `CallbackThrowableIOException.throwable` before the existing mapping order.
5. Leave `IOException` unchanged in the interceptor and leave `ownsClient` unchanged. The derived client's resource references are shared; ownership still comes only from `ownsClient`.

- [ ] **Step 5: Register Task 1 sentinels and run GREEN**

Add all three Task 1 names to both registries and change the exact count to `92`.

Run the Task 1 command again. Expected: 3 tests pass, exact identities are preserved, no uncaught failure is recorded, and owned executor shutdown completes.

Then run neighboring ownership coverage:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.closing owned transport cancels active calls' \
  --tests 'com.mavio.network.OkHttpTransportTest.owned transport close drains deep canceled ready queue before executor shutdown' \
  --tests 'com.mavio.network.OkHttpTransportTest.closing transport with injected client does not shut down shared client' \
  --rerun-tasks
```

Expected: all neighboring close/borrow tests pass.

- [ ] **Step 6: Record the REFACTOR decision**

Refactor only if a private helper removes duplication without changing
interceptor order or ownership. Otherwise record `no refactor needed`. Rerun the
Task 1 RED/GREEN command and neighboring ownership command after the decision.

- [ ] **Step 7: Commit, review, advance the gitlink, and review the parent**

Stage explicit nested-repository files only:

```bash
git add \
  src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt \
  src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt \
  src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt \
  build.gradle.kts
git commit -m 'fix: give OkHttp throwables one owner'
```

Dispatch an independent reviewer against that nested SHA and Task 1; require
`CLEAN` in `.superpowers/sdd/reviews/android-okhttp-task-1-nested.md`. Then from
the Android root stage only `mavio-network`, commit
`chore: advance OkHttp throwable ownership`, and require a different reviewer to
record exact gitlink-SHA equality and a clean parent write set in
`.superpowers/sdd/reviews/android-okhttp-task-1-parent.md`. Do not start another
Android network task before both reviews are clean.

---

### Task 2: HTTP/2 421 Containment

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/gradle.lockfile`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/gradle/verification-metadata.xml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/gradle/verification-metadata.xml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: Task 1 `effectiveClient`, pinned interceptor ordering, existing response collection, and existing endpoint-owned replay/status handling.
- Produces: real coalesced `421` reaches Mavio once with its body and headers, while OkHttp sees internal non-special `418` and starts no hidden follow-up.

- [ ] **Step 1: Pin the test-only TLS helper without changing production resolution**

Add:

```kotlin
testImplementation("com.squareup.okhttp3:okhttp-tls:4.12.0")
```

Generate/check nested standalone metadata and locks from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification off \
  --write-verification-metadata sha256 --write-locks testClasses
```

Generate/check parent metadata from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification off \
  --write-verification-metadata sha256 --write-locks :mavio-network:testClasses
```

Review the diffs before proceeding. Expected: only `okhttp-tls:4.12.0` entries/checksums and its test-configuration lock are added; no version moves, trusted-artifact rules, MD5/SHA-1, or production configuration entries appear.

- [ ] **Step 2: Add the real coalescing test helper**

In `OkHttpTransportTest.kt`, use `HeldCertificate`/`HandshakeCertificates` to create one cert valid for `a.test` and `b.test`; map both through `Dns` to MockWebServer; use TLS with `Protocol.HTTP_2` enabled. Warm host A and assert the warm request has `sequenceNumber == 0` before sending host B. Clean up server, Dispatcher executor, pool, and any cache in `finally`.

- [ ] **Step 3: Write the body RED regression**

Add `coalesced HTTP 2 421 does not replay request body`:

1. Queue warm `200`, then `421` with a known body and a server-supplied collision copy of the private marker, then a `200` that would satisfy OkHttp's hidden retry.
2. Warm `a.test`.
3. Execute one POST/upload request to `b.test` through `OkHttpNetworkTransport`.
4. Assert caller-visible status `421`, exact `421` body, no private marker in collected headers, `server.requestCount == 2`, and B's `sequenceNumber == 1`.

Current expected RED: OkHttp sends a third wire request on a fresh connection and Mavio receives the queued `200`, not `421`.

- [ ] **Step 4: Write the bodyless RED control**

Add `coalesced HTTP 2 421 does not replay bodyless request` with the same fresh fixture, but send a plain GET to `b.test`. Assert visible `421` and exactly two total wire requests.

Current expected RED: bodyless OkHttp follow-up also sends the third request, proving `isOneShot()` is not a sufficient fix.

- [ ] **Step 5: Write the endpoint-policy RED sentinel**

Add `retry disabled non replayable endpoint returns coalesced HTTP 2 421 after one wire request` in `OkHttpTransportTest.kt` using the same real TLS/coalescing fixture:

1. Warm `a.test`, then send host B through `EndpointPipeline`, backed by the
   real `OkHttpNetworkTransport`.
2. Configure the B endpoint with `EndpointReplayPolicy.Never` and
   `EndpointTransportRetryPolicy.Disabled`; use a request body and a
   `retrySleeper` that fails if called.
3. Queue B's `421` with known body/header followed by a `200` trap response.
4. Assert the pipeline throws the exact terminal HTTP `421` failure with the
   known body, performs one Mavio transport attempt, invokes no sleeper, and B
   appears exactly once on the wire (`server.requestCount == 2` including warmup
   and `sequenceNumber == 1`).

Current expected RED: OkHttp consumes the `421`, emits a hidden second B wire
request, and the endpoint receives the trap `200`; the failure is behavioral,
not compilation or discovery.

- [ ] **Step 6: Run Task 2 RED**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.coalesced HTTP 2 421 does not replay request body' \
  --tests 'com.mavio.network.OkHttpTransportTest.coalesced HTTP 2 421 does not replay bodyless request' \
  --tests 'com.mavio.network.OkHttpTransportTest.retry disabled non replayable endpoint returns coalesced HTTP 2 421 after one wire request' \
  --rerun-tasks
```

Expected: 3 behavioral failures showing a returned `200` and/or a second B wire
request. Compile/discovery failure is invalid RED evidence.

- [ ] **Step 7: Implement paired containment in the effective client**

Add the private marker/constants and the two interceptors described in the pinned API section.

In `effectiveClient`:

1. Keep Task 1 normalizer at application index zero.
2. Append `RestoreMisdirectedRequestInterceptor` after all base application interceptors.
3. Insert `HideMisdirectedRequestInterceptor` at network index zero.

The network interceptor strips a server collision header, translates only real `421` to internal `418`, and adds one private sentinel. The application interceptor removes the marker from every response and restores only the marked internal `418` to `421`. Do not alter bodies, close responses, or add a retry.

- [ ] **Step 8: Register Task 2 sentinels and run GREEN**

Add the endpoint-level and bodyless names to both registries, keep the direct
body transport test as unregistered lower-level coverage, and change the exact
count from `104` to `106`.

Run the Task 2 command again. Expected: both tests pass with caller-visible `421`, original body, no leaked marker, and exactly one B transmission.

Run neighboring containment/redirect coverage:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.default transport preserves all 503 retry after values without retry or uncaught failure' \
  --tests 'com.mavio.network.OkHttpTransportTest.default transport preserves ordered duplicate retry after values for 503' \
  --tests 'com.mavio.network.OkHttpTransportTest.server supplied preservation marker cannot fabricate or replace retry after' \
  --tests 'com.mavio.network.OkHttpTransportTest.non 503 response keeps retry after values and strips preservation marker' \
  --rerun-tasks
```

Expected: all four exact neighboring identities pass. These commands are the
required evidence; no wildcard substitution is accepted.

- [ ] **Step 9: Record the REFACTOR decision**

Refactor only private marker/interceptor code when it reduces duplication while
preserving the exact application/network ordering and response body lifetime.
Otherwise record `no refactor needed`. Rerun all three Task 2 tests and the four
exact neighbors.

- [ ] **Step 10: Verify dependency governance, commit, and review both repositories**

From Android root:

```bash
./Scripts/validate-gradle-dependency-verification.sh
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:dependencyInsight \
  --dependency com.squareup.okhttp3:okhttp-tls \
  --configuration testRuntimeClasspath
```

Expected: validator passes and dependency insight selects exactly `okhttp-tls:4.12.0` on test runtime only.

Commit the nested source/test/build/lock/standalone-metadata files first with
message `fix: contain HTTP 2 421 within Mavio policy`. Obtain independent nested
review at `.superpowers/sdd/reviews/android-okhttp-task-2-nested.md`. Only after
it is `CLEAN`, stage exactly parent `gradle/verification-metadata.xml` and
`mavio-network`, commit `chore: advance HTTP 2 containment`, and obtain a
different parent review at
`.superpowers/sdd/reviews/android-okhttp-task-2-parent.md`. The parent review
must prove the gitlink equals the reviewed nested SHA and metadata adds only
`okhttp-tls:4.12.0` SHA-256 entries.

---

### Task 3: Final Owned HTTP/2 Pool Eviction And Borrowed Control

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: existing one-shot `installDispatcherIdleCleanup`, immediate owned pool eviction, and Task 1's derived-client resource sharing.
- Produces: final owned pool sweep after allocation release and an explicit borrowed pool/Dispatcher/cache preservation guard.

- [ ] **Step 1: Write the owned H2 RED regression**

Add `owned transport close evicts HTTP 2 pool after allocation release`:

1. Configure MockWebServer and client with `Protocol.H2_PRIOR_KNOWLEDGE` and a `ConnectionPool(5, 30, TimeUnit.MINUTES)`.
2. Install a network interceptor that signals `entered` after connection allocation, waits on `release`, then proceeds.
3. Start transport execution and await `entered`.
4. Call `transport.close()` while `release` is still closed.
5. Before release, assert `connectionCount() == 1` and `idleConnectionCount() == 0`; this proves the immediate sweep encountered an allocated connection.
6. Release the interceptor, await caller cancellation, the prior Dispatcher-idle latch, and executor termination.
7. Assert `connectionCount() == 0` and `idleConnectionCount() == 0` before any test cleanup eviction.

Current expected RED: final counts are deterministically `1/1` because only the pre-release sweep ran.

- [ ] **Step 2: Write the borrowed H2 ownership control**

Add `borrowed transport close leaves HTTP 2 pool dispatcher and cache open` with a shared custom Dispatcher, long-lived H2 pool, and temporary `Cache`:

1. Establish one H2 connection through the borrowed transport.
2. Close the transport.
3. Await Dispatcher idle and assert the shared executor is not shut down and the pool still has the idle connection.
4. Execute a request through the original client after transport close, proving the shared Dispatcher/cache remain usable.
5. Only the test owner then shuts the executor, evicts the pool, closes the cache, and removes its temp directory.

This control is expected GREEN before the production edit and must remain GREEN. It guards Task 1's derived-client construction and Task 3's owned-only cleanup condition.

- [ ] **Step 3: Run Task 3 RED/control**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.owned transport close evicts HTTP 2 pool after allocation release' \
  --tests 'com.mavio.network.OkHttpTransportTest.borrowed transport close leaves HTTP 2 pool dispatcher and cache open' \
  --rerun-tasks
```

Expected: owned regression fails at `1/1`; borrowed control passes.

- [ ] **Step 4: Add the final owned-only idle sweep**

Inside the existing successful one-shot branch in `installDispatcherIdleCleanup()`:

```kotlin
if (isIdle && didCleanup.compareAndSet(false, true)) {
    // existing idle callback restoration
    client.connectionPool.evictAll()
    dispatcher.executorService.shutdown()
    // existing prior callback notification
}
```

Place the eviction after zero queued/running calls is established and before shutdown/prior callback notification. Do not move/remove the immediate `close()` eviction, do not call it outside `ownsClient`, and do not wait synchronously in `close()`.

- [ ] **Step 5: Register Task 3 sentinels and run GREEN**

Add both names to both registries and change the exact count from `106` to `108`.

Run the Task 3 command again. Expected: owned final counts `0/0`; borrowed executor/pool/cache remain usable and owned by the test.

Run all close neighbors:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.closing owned transport cancels active calls' \
  --tests 'com.mavio.network.OkHttpTransportTest.owned transport close drains deep canceled ready queue before executor shutdown' \
  --tests 'com.mavio.network.OkHttpTransportTest.closing empty owned transport is idempotent and preserves prior idle callback' \
  --tests 'com.mavio.network.OkHttpTransportTest.closing transport with injected client does not shut down shared client' \
  --rerun-tasks
```

Expected: all pass; prior idle callback remains exactly once and no executor rejection/uncaught failure appears.

- [ ] **Step 6: Record the REFACTOR decision**

Refactor only inside the existing one-shot owned cleanup when it reduces
duplication without changing callback order. Otherwise record
`no refactor needed`. Rerun the Task 3 and exact close-neighbor commands.

- [ ] **Step 7: Commit Task 3 and complete both reviews**

Commit nested production/test/registry files with message
`fix: evict owned HTTP 2 connections after drain`. Require `CLEAN` independent
nested review at `.superpowers/sdd/reviews/android-okhttp-task-3-nested.md`.
Then commit only the parent `mavio-network` gitlink with message
`chore: advance owned HTTP 2 cleanup` and require a different parent review at
`.superpowers/sdd/reviews/android-okhttp-task-3-parent.md` before any next
Android network task.

---

## Focused And Final Verification

- [ ] **Focused combined transport regressions**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback fatal throwable has one caller owner' \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback ordinary throwable has one caller owner' \
  --tests 'com.mavio.network.OkHttpTransportTest.pre callback cancellation preserves exact caller identity' \
  --tests 'com.mavio.network.OkHttpTransportTest.coalesced HTTP 2 421 does not replay request body' \
  --tests 'com.mavio.network.OkHttpTransportTest.coalesced HTTP 2 421 does not replay bodyless request' \
  --tests 'com.mavio.network.OkHttpTransportTest.retry disabled non replayable endpoint returns coalesced HTTP 2 421 after one wire request' \
  --tests 'com.mavio.network.OkHttpTransportTest.owned transport close evicts HTTP 2 pool after allocation release' \
  --tests 'com.mavio.network.OkHttpTransportTest.borrowed transport close leaves HTTP 2 pool dispatcher and cache open' \
  --rerun-tasks
```

Expected: 8 tests, 0 failures/errors/skips; no `OkHttp Dispatcher` uncaught output.

- [ ] **Whole transport class**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest' --rerun-tasks
```

Expected: all `OkHttpTransportTest` cases pass.

- [ ] **Smoke registry mirror**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```

Expected: the smoke identity passes and reports exact registry/mirror equality at
`108`.

- [ ] **Required registry execution**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:requiredNetworkTests --rerun-tasks
```

Expected: all `108` exact identities execute; no `NO-SOURCE`, missing identity,
skip, or mirror mismatch.

- [ ] **Standalone and parent gates**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict check

cd /Users/leoqin/Developer/Mavio/mavio_android
./Scripts/validate-gradle-dependency-verification.sh
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:check :mavio-app-networking:check
```

Expected: all gates pass. Report any unavailable Android SDK/environment gate explicitly instead of representing it as passing.

- [ ] **Ownership and diff audit**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
```

Expected: nested changes are limited to the mapped transport/test/build/lock/metadata files; parent changes are limited to parent verification metadata and the `mavio-network` gitlink; the pre-existing iOS dirty documents are byte-for-byte untouched.

## Independent Review Gates

After each task, request two independent reviews against that task's commit:

1. Spec compliance: exact throwable identity/one owner, both body and bodyless `421` containment, final post-allocation owned eviction, and borrowed ownership preservation.
2. Code quality: interceptor order, collision-safe marker removal, response-body lifetime, deterministic test handshakes, resource cleanup, strict dependency pinning, and exact required-test mirror.

Final review must explicitly reject these tempting but incomplete alternatives: arbitrary cause unwrapping, body-only `isOneShot`, disabling H2/coalescing, global/borrowed `evictAll`, synchronous close drain, a new public test hook, or widening `421` into Mavio's retryable statuses.
