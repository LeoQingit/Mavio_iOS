# Network HTTP Status Retry-After Backoff Design

## Goal

Both network frameworks must honor bounded server-directed retry for HTTP `429 Too Many Requests` and `503 Service Unavailable` without adding public API or weakening replay-safety guarantees.

## Decisions

- Add no public endpoint policy. HTTP status retry is an internal extension of the existing retry model.
- Reuse the existing endpoint replay gate:
  - `.automatic` retries only GET/plain endpoints.
  - `.retryTransientFailures` retries only endpoints allowed by `EndpointReplayRules`.
  - `.disabled` disables both transient transport retry and HTTP status retry.
- Share the same total retry budget as transient transport retry. Attempts `1` and `2` may schedule a retry; attempt `3` is terminal.
- Retry only status `429` and `503` when the response status is not acceptable for the endpoint.
- Prefer `Retry-After` when present and valid. Parse both `delta-seconds` and RFC 1123 HTTP-date values.
- Clamp any server-provided delay to a maximum of 5 seconds. Negative dates, negative numbers, non-numeric delta values, malformed dates, and unsupported formats are invalid.
- If `Retry-After` is invalid or absent, fall back to the existing exponential transport backoff delay.
- If a valid `Retry-After` delay exceeds the remaining whole-request resource/call timeout budget, do not sleep or retry; surface the original HTTP error quickly.
- Retry sleeps must use the existing injected sleeper and remain cancellable.
- Android must keep the OkHttp `503 + Retry-After: 0` interceptor behavior that prevents hidden OkHttp retries. Application-level retry happens only in the pipeline.
- Large 429/503 bodies should not prevent retry. The pipeline should be able to inspect these status codes with a bounded retained body, then enforce terminal response limits only if retry is not taken.

## Timeout Budget

The retry budget uses a monotonic deadline created when a logical `send` begins. The deadline is based on the current session's whole-request resource timeout:

- iOS uses the managed URL session configuration's `timeoutIntervalForResource` when available; injected internal sessions fall back to the default 60 seconds.
- Android uses `NetworkSessionConfiguration.callTimeout` for public clients; injected internal transports fall back to the default 60 seconds.
- Upload timeout profiles already extend the transport-level timeout for upload calls. HTTP status retry remains governed by the logical send deadline available to the pipeline, with a 5 second maximum Retry-After cap as an additional hard stop.

If the computed remaining time is positive but shorter than the candidate delay, the framework does not sleep and surfaces the HTTP error. If no finite timeout is configured, the 5 second cap still applies.

## Non-Goals

- Do not add `EndpointHTTPRetryPolicy` or any new public API.
- Do not retry other status codes such as 408, 500, 502, 504, or 599 in this slice.
- Do not change URL, host, path, baseURL, TLS pinning, SSRF, query encoding, upload timeout profile selection, or auth refresh replay behavior.
- Do not permit non-replay-safe POST/body/upload retries.
- Do not remove Android's OkHttp hidden-retry prevention interceptors.

## Test Strategy

- Add a shared `retry-http-status.json` fixture that captures replay gates, retryable statuses, Retry-After parsing, clamping, invalid fallback, over-budget failure, and total attempt budget.
- Add iOS fixture tests and focused pipeline tests using `ScriptedNetworkSession` and `RecordingRetrySleeper`.
- Add Android fixture tests and focused pipeline tests using `ScriptedTransport` and injected `retrySleeper`.
- Keep or update existing tests that previously asserted 429/503 do not retry; 500 must still not retry.
- Run iOS package `NetworkPipelineTests` and Android `:mavio-network:test` focused and regression commands.
