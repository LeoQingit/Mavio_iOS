# iOS Managed Session Collector Publication Design

Date: 2026-07-11

## Goal

Guarantee that delegate-backed iOS data and upload requests always observe one terminal result when managed-session invalidation races request setup.

## Problem

The current setup has two independent publication gaps:

1. `ResponseBodyLimitCollector.collect` registers the task before publishing its continuation. If the task completes in that interval, `complete` sees no continuation and discards the only terminal result.
2. `ManagedURLSession` protects task creation with `invalidationLock`, but `URLSessionDelegateRouter.register` runs after that lock is released. `invalidateAndCancel` can therefore complete the suspended task before the router knows its collector.

Either gap can leave the awaiting request suspended until an unrelated deadline, or indefinitely when no finite deadline exists. The stale setup can also retain the continuation, task, collector, router entry, upload body, and request snapshot.

## Accepted Design

### Collector terminal state

`ResponseBodyLimitCollector` will treat terminal delivery as a single-assignment state machine.

- The first terminal event wins under `collector.lock`, even when the continuation has not been published yet.
- An early terminal result is stored until setup publishes the continuation.
- Continuation publication atomically consumes any stored result.
- Exactly one path captures the continuation, task, and unregister closure for cleanup and delivery.
- Unregistering, cancelling the task, and resuming the continuation occur after releasing `collector.lock`.
- Registration failure, caller cancellation, body-limit termination, invalid response, and delegate completion all use the same terminal arbitration.

The collector will not publish success or failure before setup has either registered the task or established that registration failed. This keeps router cleanup and continuation delivery ordered without adding a second setup barrier.

### Managed task admission

`ManagedURLSession` will expose internal data-task and upload-task creation methods that accept a registration closure. While holding `invalidationLock`, each method will:

1. reject a non-active session;
2. create the suspended URLSession task;
3. publish the task-to-collector mapping through the registration closure;
4. return the registered task.

`invalidateAndCancel` already uses the same lock. Therefore either invalidation wins and no task is created, or task creation and router registration both finish before invalidation begins.

The existing task creation methods remain available only where needed by current internal tests or call sites; delegate-backed collection must use the atomic create-and-register form.

### Lock order

The allowed nested lock order is:

`ManagedURLSession.invalidationLock -> URLSessionDelegateRouter.lock`

No router or collector callback may acquire `invalidationLock`. No delegate callback may invoke collector completion while holding `router.lock`. Collector cleanup must continue to call router unregister only after releasing `collector.lock`.

### Router behavior

`URLSessionDelegateRouter` remains a task-to-collector registry. It will not gain completion tombstones. Registration and removal remain idempotent, and delegate callbacks continue to fetch/remove the collector under the router lock before invoking it outside the lock.

## Runtime Outcomes

- Invalidation before admission: task creation fails immediately with the existing invalid-session error.
- Invalidation after atomic registration but before `resume`: the router observes the cancellation completion and the collector delivers cancellation exactly once.
- Completion before continuation publication: the collector stores the result and delivers it as soon as setup publishes the continuation.
- Caller cancellation during setup: cancellation wins or loses through the same terminal gate; any created task is unregistered and cancelled before the continuation is resumed.
- A later duplicate completion is ignored after the first terminal result wins.

## Testing

Tests must be deterministic and avoid request-timeout sleeps.

1. A direct collector test forces completion from inside the registration closure, before continuation publication, and asserts prompt delivery of the original terminal error exactly once.
2. A managed-session test blocks inside the atomic registration closure, starts `invalidateAndCancel` concurrently, and proves invalidation cannot reach the underlying URLSession until registration is released.
3. Data and upload integration tests exercise managed-session invalidation immediately after atomic registration and assert cancellation without a hung task.
4. Cleanup assertions prove the collector is removed from the router and released after terminal delivery.
5. Existing body-limit, upload progress, explicit cancellation, session ownership, and invalidation serialization tests remain green.
6. The focused suite runs normally and with Thread Sanitizer where the local toolchain supports it.

## Non-Goals

- Android changes; this defect is specific to the iOS URLSession delegate publication path.
- URL, host, path, or baseURL input-defense changes.
- Public API changes.
- Router tombstones or task-identifier lifecycle tracking.
- Changes to timeout values, upload progress policy, TLS policy, or retained HTTP error bodies.

## Acceptance Criteria

- No URLSession terminal callback can be lost because the continuation or router mapping is not yet published.
- Data and upload task admission is linearizable with managed-session invalidation.
- Every collector continuation is resumed at most once and every admitted request reaches one terminal outcome.
- Terminal cleanup leaves no stale router mapping or retained collector/task graph.
- Existing public behavior and API surface remain unchanged.
