# Network Runtime Review Follow-up Design

## Scope

This batch closes the latest multi-agent review findings for the iOS and Android network frameworks. It only covers runtime behavior, parity, API-surface guardrails, and governance documentation. URL, host, path, and baseURL input-defense backlog items remain deferred unless a finding is directly about current runtime behavior.

## Decisions

1. Android `OkHttpNetworkTransport` must close every `Response` it receives, including the cancellation window after `onResponse` creates a body-collection coroutine but before that coroutine starts.
2. iOS refresh-failure cleanup must match Android session-generation semantics: a refresh failure can clear only the session generation it observed. If the user logs in again before cleanup runs, the old cleanup must not clear the new session or navigate to login.
3. Android `RetainedResponseBody` equality and hash semantics should align with iOS safe metadata semantics. Public value equality must not depend on retained raw bytes.
4. Android raw transport types remain implementation details. Source/ABI guard tests should prevent accidental public constructor or public transport interface exposure.
5. Required GitHub checks and production certificate/SPKI pinning remain HITL. The source tree may track them, but cannot claim enforcement or pinning without repository-admin/security input.
6. Auth refresh behavior must remain symmetric across iOS and Android. A proactive refresh failure followed by a fallback-token 401 is terminal unauthorized, and must run the refresh-failure cleanup path once.
7. Refresh coordination state must not become public API unless it is intentionally supported. Android generation mutation and destructive read APIs are implementation details.
8. Closing an owned auth/session coordinator must not invalidate a refresh that has already entered its non-cancellable commit phase. Plain close should not be weaker or more dangerous than close-and-drain for commit-begun work.
9. Waiters blocked behind refresh-failure cleanup must observe cancellation promptly. Cleanup may continue if it owns user-session side effects, but canceled callers must not remain parked on continuations.
10. Logging and stringification must not expose raw request/response metadata that can contain credentials, query secrets, or local secret-file/device identifiers.

## Architecture

Runtime fixes stay inside existing framework boundaries. Android response ownership remains in `OkHttpNetworkTransport`; `ResponseBodyCollector` remains the component that owns and closes a response once collection starts. iOS session generation remains in `UserCore`; `AppAuthSessionCoordinator` captures and uses that generation for conditional refresh-failure cleanup. Governance work only updates local markdown tracker state and review indexes.

## Testing

Each code fix starts with a focused regression test that fails on the reviewed behavior:

- Android transport cancellation before response collection starts closes the response.
- iOS refresh-failure cleanup does not clear a newer login session.
- Android retained body equality/hash ignores raw retained bytes when safe metadata matches.
- Android source/ABI audit rejects public raw transport exposure.
- iOS proactive refresh failure followed by fallback-token 401 reports terminal unauthorized and invokes cleanup instead of surfacing the proactive network error.
- Android public API/source audits reject public access to refresh generation mutation and destructive read APIs.
- Android plain close does not fail a commit that has already begun.
- iOS pending refresh-failure cleanup waiters can be canceled before cleanup completes.
- Android stringification tests prove endpoints, tasks, request bodies, and response metadata do not print raw sensitive fields.

Final verification must run focused tests first, then broader iOS/Android network test gates where feasible.
