# Android Upload Terminal Progress Parity Design

## Goal

Align Android upload progress terminal semantics with iOS: exact upload progress `1.0` means the endpoint send completed successfully, including acceptable HTTP status, body-limit enforcement, and response decoding.

## Background

The iOS pipeline emits terminal upload progress after response decoding succeeds. Intermediate upload byte progress is capped below exact `1.0`, and decode failure tests assert `1.0` is not emitted.

Android currently emits exact `1.0` inside `OkHttpNetworkTransport` after the HTTP response body is collected. `EndpointPipeline` decodes the response after transport returns. This creates a visible drift: Android can report upload completion before endpoint decoding fails.

This work does not change URL, host, path, baseURL, port, protocol-header typed policy, or CI/GitHub configuration behavior.

## Design

Move Android terminal upload progress ownership from the transport layer to the pipeline layer.

`UploadProgressRequestBody` continues reporting only intermediate byte progress and continues to cap regular progress below exact `1.0`. Transport cancellation and failure paths continue to call `cancel()` so failed writes, failed response collection, cancellation, and redirect handoff do not emit terminal completion.

`EndpointPipeline` receives the same `progress` callback already passed to transport. After an acceptable response passes body-limit enforcement and `endpoint.responseDecoder.decode(...)` returns successfully, the pipeline emits exact `1.0` for upload tasks only. Plain and body requests never emit upload completion.

The Android behavior should match iOS:

- Successful upload endpoint send: intermediate progress values may be emitted, then exact `1.0`.
- HTTP failure, response collection failure, cancellation, response body limit failure, or decoder failure: exact `1.0` is not emitted.
- Redirect follow: terminal progress is not emitted for the pre-redirect attempt.
- Progress callback failures remain best-effort observer failures and must not fail the network request.

## Implementation Shape

Add an internal helper near `EndpointPipeline` request completion:

```kotlin
private fun emitUploadCompletionIfNeeded(task: NetworkTask, progress: ((Double) -> Unit)?) {
    when (task) {
        is NetworkTask.UploadData,
        is NetworkTask.UploadFile -> progress?.invoke(1.0)
        NetworkTask.Plain,
        is NetworkTask.Body -> Unit
    }
}
```

Call it only after successful decode:

```kotlin
val decoded = endpoint.responseDecoder.decode(metadata, body)
emitUploadCompletionIfNeeded(endpoint.task, progress)
return decoded
```

Remove transport-side terminal `finish()` emission. Keep `UploadProgressRequestBody.finish()` only if existing transport tests or future internal callers still need the method; otherwise remove it if no production/test callers remain. The minimal preferred path is to stop calling `finish()` from `OkHttpNetworkTransport` and let pipeline own terminal completion.

## Tests

Use TDD in Android `mavio-network`.

Add or update tests for:

- Pipeline upload success emits exact terminal `1.0` after decode.
- Pipeline upload decoder failure does not emit exact `1.0`.
- Transport upload success no longer emits exact `1.0` by itself; it emits only intermediate progress below `1.0`.
- Existing transport cancellation/failure tests still assert no exact `1.0`.

Run at minimum:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*NetworkPipelineTest*upload*progress*' --tests '*OkHttpTransportTest*upload*progress*'
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

## Acceptance Criteria

- Android does not emit exact upload progress `1.0` before endpoint decode succeeds.
- Android emits exact upload progress `1.0` for successful upload endpoint sends.
- Android decoder failure after upload response collection does not emit exact `1.0`.
- Existing cancellation, response failure, and redirect progress guarantees remain intact.
- iOS runtime behavior remains unchanged.
- The fix is covered by focused Android tests and `:mavio-network:test` passes.
