# Android Positive Call Timeout Design

## Context

Android network calls now default to a finite whole-call timeout, but `NetworkSessionConfiguration(callTimeout = Duration.ZERO)` still explicitly preserves OkHttp's no-call-timeout behavior. That creates a production footgun: callers can accidentally disable the request lifetime bound while the framework otherwise presents bounded call timeout as the Android equivalent of the iOS resource timeout contract.

## Decision

Require Android session timeout values to be finite, strictly positive, and within the millisecond range OkHttp accepts for timeout configuration. `Duration.ZERO` is no longer accepted for `callTimeout`, `connectTimeout`, `readTimeout`, or `writeTimeout`.

The validation belongs in `NetworkSessionConfiguration`, so invalid configurations fail before constructing an `OkHttpClient` or `NetworkClient`. This is an intentional breaking tightening of a previously supported no-timeout opt-out.

## Acceptance Criteria

- `NetworkSessionConfiguration(callTimeout = Duration.ZERO)` throws `IllegalArgumentException`.
- Negative, infinite, and over-OkHttp-limit timeout durations throw `IllegalArgumentException`.
- Default, upload-optimized, and large-file upload profiles remain finite and positive.
- OkHttp timeout conversion no longer needs to preserve zero as a no-timeout opt-out.
- Existing timeout override behavior for upload profiles remains unchanged.
- No iOS code, URL/host/path/baseURL validation, CI, or protocol header typed-policy behavior changes.

## Non-Goals

- No public replacement API for intentionally disabling whole-call timeouts.
- No change to retry policy, cancellation classification, or upload profile durations.
- No Android app API changes beyond the existing core configuration validation.
