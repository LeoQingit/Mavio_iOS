# Network Runtime Follow-Up Remediation Design

Status: approved by immediate execution request

## Context

The latest review batch found no Critical or High runtime defects, but identified several Medium/Low issues that can create drift between iOS and Android or weaken real-backend verification. This follow-up keeps the existing exclusions: URL, host, path, and baseURL input-defense work remains deferred.

## Decisions

1. Upload progress terminal `1.0` is a post-success event only. Queued terminal progress must still be suppressed if the request is cancelled before the queue executes.
2. Android terminal upload progress callbacks must preserve `CancellationException` instead of swallowing it as a best-effort observer failure.
3. OkHttp callback exceptional paths use the same guarded continuation resume funnel as success paths, so late close/cancel races cannot double-resume.
4. Android real-backend instrumentation must exercise the app-facing networking facade, not only the lower-level network core.
5. Real-backend verification secrets should live in app-private test storage for instrumentation runs.
6. Upload timeout profile semantics should be a structured shared fixture so platform connectivity differences are explicit and testable.
7. New Android app-facing instrumentation dependencies require lockfile refresh through Gradle, not hand-edited dependency pins.

## Architecture

Runtime fixes remain internal to existing seams: Swift `NetworkProgressRelay`, Swift endpoint pipeline ownership, Kotlin `EndpointPipeline`, Kotlin `OkHttpNetworkTransport`, Android app test host, and real-backend test support. No public network API is added.

Cross-platform contract data stays in `NetworkContractFixtures` and is mirrored into Android test resources. Documentation records intentional platform differences without expanding the deferred URL input-defense scope.

## Testing

Each behavioral fix has a focused regression:

- iOS queued terminal progress after pre-queue cancellation.
- Android terminal upload progress callback cancellation.
- Android OkHttp close/callback exceptional races through existing close tests.
- Android app test-host instrumentation compile with the app facade dependency.
- iOS and Android structured upload timeout profile fixture assertions.
- Script syntax, fixture mirror diff, and CI config validation.

## Out Of Scope

- URL, host, path, and baseURL input-defense hardening.
- AGP/KGP major-version migration beyond lockfile consistency needed by the new app-facing test dependency.
- Hardware/device HITL execution of real-backend instrumentation, unless a connected device is available.
