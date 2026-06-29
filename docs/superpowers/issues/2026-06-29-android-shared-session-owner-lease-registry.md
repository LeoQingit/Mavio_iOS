# Android Shared Session Owner Lease Registry

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round verification of upload timeout profiles, C12 follow-up.

## What to build

Resolve Android app-glue shared owner over-close without changing the core `NetworkClient` / `NetworkSessionOwner` API. Multiple independently constructed app clients that share the same injected `NetworkSessionOwner` must not let an early client close tear down the shared owner for the remaining clients.

## Decision

User selected Option C: implement an app-layer reference-counted owner registry.

## Acceptance criteria

- [x] `MavioAPIClient.Dependencies.production(...)` wraps the supplied owner closer in an identity-based lease.
- [x] Independent app clients sharing the same `NetworkSessionOwner` call the underlying closer only when the final lease is released.
- [x] Default `AppAuthSessionCoordinator` close path and custom auth session close path both release the lease.
- [x] Repeated `NetworkClient.close()` remains idempotent.
- [x] Concurrent close of multiple clients sharing the same owner invokes the underlying closer once.
- [x] If the underlying closer throws, the failure is raised by the final close path rather than by earlier borrowers.
- [x] Once final close starts, creating another app client with the same `NetworkSessionOwner` is rejected instead of borrowing an owner that is being closed.

## Verification

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.*session owner*'
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-app-networking:test
```

## Completion notes

- Added `SessionOwnerLeaseRegistry` inside Android app glue so leases are keyed by `NetworkSessionOwner` identity and retained through closing/closed states with weak keys.
- Kept core networking ownership semantics unchanged: core clients that receive a `NetworkSessionOwner` still borrow its transport.
- The registry coordinates app-created dependencies. Manually closing the injected `NetworkSessionOwner` outside the app client lifecycle remains caller-owned behavior.
- Final close is a terminal lifecycle transition for that owner in app glue; callers must allocate a new `NetworkSessionOwner` rather than reusing one that is closing or closed.
