# Real Backend Test Plan (Coverage Design)

Status: implemented; CORE live-verified on Simulator, UI 401 checkpoint live-verified on Leo's iPhone; physical IV-1..5 matrix pending after backend 422 · Author: design pass 2026-07-21, implementation 2026-07-22, physical checkpoint 2026-07-24 · Backend: `https://testing.api.volosophy.ai` (OpenAPI 0.5.1)

This plan traverses every backend scenario the app exercises and designs test cases to cover
them against the **testing backend environment**, with an emphasis on the token/session
lifecycle: invalid-token → forced logout → re-login, and near-expiry / expired → auto-refresh.

It is written against the existing harness (`Scripts/run-real-backend-tests.sh`,
`Tools/MavioBackendSmoke`, `MavioTests/RealBackendLifecycleTests.swift`) and reuses their
env contract (`MAVIO_RUN_REAL_BACKEND_TESTS=1`, `MAVIO_TEST_BASE_URL`,
`MAVIO_TEST_VERIFICATION_CODE`, …). See `docs/network-real-backend-testing.md`.

---

## 1. Endpoint surface (18 operations / 15 paths)

| # | Op | Path | Method | Endpoint auth | App API |
|---|----|------|--------|---------------|---------|
| 1 | requestCode | `/verifications` | POST | none | `MavioVerificationAPI.requestCode` |
| 2 | signIn (register/password/apple) | `/sessions` | POST | none | `MavioAuthAPI.signIn` |
| 3 | listSessions | `/sessions` | GET | refreshable | `MavioAuthAPI.listSessions` |
| 4 | signOut | `/sessions/current` | DELETE | refreshable | `MavioAuthAPI.signOut` |
| 5 | refreshSession | `/sessions/current/refresh` | POST | noRefresh | `MavioAuthAPI.refreshSession` |
| 6 | revokeSession | `/sessions/{id}` | DELETE | refreshable | `MavioAuthAPI.revokeSession` |
| 7 | me | `/users/me` | GET | refreshable | `MavioUserAPI.me` |
| 8 | updateProfile | `/users/me` | PATCH | refreshable | `MavioUserAPI.updateProfile` |
| 9 | deleteAccount | `/users/me` | DELETE | refreshable | `MavioUserAPI.deleteAccount` |
| 10 | uploadAvatar | `/users/me/avatar` | PUT | refreshable | `MavioUserAPI.uploadAvatar` |
| 11 | listCredits | `/users/me/credits` | GET | refreshable | `MavioUserAPI.listCredits` |
| 12 | creditNotice | `/users/me/credits/notices` | GET | refreshable | `MavioUserAPI.creditNotice` |
| 13 | markCreditNoticeRead | `/users/me/credits/notices/read` | POST | refreshable | `MavioUserAPI.markCreditNoticeRead` |
| 14 | redeemInvite | `/users/me/invite/redeem` | POST | refreshable | `MavioUserAPI.redeemInvite` |
| 15 | changeEmail | `/users/me/email` | PUT | refreshable | `MavioUserAPI.changeEmail` |
| 16 | bindEmail | `/users/me/email/bind` | POST | refreshable | `MavioUserAPI.bindEmail` |
| 17 | changePassword | `/users/me/password` | PUT | refreshable | `MavioUserAPI.changePassword` |
| 18 | resetPassword | `/users/password/reset` | POST | none | `MavioUserAPI.resetPassword` |

Auth methods: `emailPassword`, `emailRegister`, `apple`. Code purposes: `register`,
`changeEmail`, `resetPassword`.

---

## 1a. Scope tiers — what the app *actually* exercises

The SDK defines all 18 endpoints, but the current app UI wires far fewer. "Cover all
existing scenarios in the app" means **Tier 1** first; Tiers 2–3 are surface/latent and
should be labeled as such, not tested as if they were live user flows. Verified by tracing
`.send` call sites and account UI (`Mavio/App` has only `ForgotPasswordView` /
`ResetPasswordView` for account management).

| Endpoint | App UI wired? | CLI smoke? | Tier |
|----------|---------------|-----------|------|
| requestCode (register / resetPassword) | ✅ signup + forgot-password | ✅ | **1 — live app scenario** |
| signIn (emailRegister / emailPassword / apple) | ✅ signup / login / apple | ✅ (email only) | **1** |
| refreshSession (via coordinator) | ✅ automatic | 🟡 manual | **1** |
| me | ✅ profile load / admission / bg refresh | ✅ | **1** |
| listCredits | ✅ CreditsView (+ pagination) | ✅ | **1** |
| creditNotice / markCreditNoticeRead | ✅ credits notice banner | ❌ | **1** |
| resetPassword | ✅ forgot-password | ❌ | **1** |
| deleteAccount | ✅ delete-account | ✅ | **1** |
| signOut | ✅ logout (retirement path) | ❌ | **1** |
| updateProfile | ❌ no edit-profile UI | ✅ | 2 — SDK surface |
| changePassword | ❌ no change-password UI | ✅ | 2 — SDK surface |
| listSessions | ❌ no devices/sessions UI | ✅ | 2 — SDK surface |
| uploadAvatar | ❌ | ❌ | 2 — latent |
| redeemInvite | ❌ | ❌ | 2 — latent |
| changeEmail / bindEmail | ❌ | ❌ | 2 — latent |
| revokeSession | ❌ | ❌ | 2 — latent |

**Tier 3 — on-device only, no backend (out of scope for backend testing):** camera capture
(`Features/Recording`), tennis analysis compute (`Packages/MavioTennisAnalysis`, confirmed
zero `.send`/`URLSession`), clip export & playback (`Features/Clips`), thumbnail generation.
These are covered by their own unit tests and are intentionally excluded here.

### Media-upload surface (latent)

`Mavio/Requests/GCSRequests.swift` (resumable GCS range-check, `storage.googleapis.com`) and
`GeminiUploadRequests.swift` (Gemini file upload — `directInit`, `directFileUpload`, and a
backend-forwarded `forwardedInit` that is `.mavio` + **`.refreshable`**) define a real upload
network path, but **no app code calls them yet** (analysis currently runs fully on-device).
Status: defined + covered at the **contract-fixture** level
(`ExternalDestinationContractFixtureTests`, `HeaderPolicyContractFixtureTests`,
upload-timeout profiles, SSRF host allowlist + path-traversal safety in `UploadURLValidator`).

- Do **not** live-test third-party GCS/Gemini hosts (fragile, not the Mavio backend); keep
  them at the contract-fixture layer.
- **When `forwardedInit` gets wired into an analysis flow**, it inherits the `.refreshable`
  token machinery — add RF-*/IV-* equivalents for mid-upload-init token refresh and
  forced-logout at that time. Tracked as a latent Tier-2 item.

---

## 2. Current coverage (what already exists)

The harness now has a CORE lifecycle/coordinator layer, an opt-in EXTENDED layer, and the
existing deterministic fake/fixture layer.

**A. `Tools/MavioBackendSmoke` (CLI, 14 CORE steps + optional EXTENDED matrix)** — register → me → refresh → me →
listSessions → listCredits → updateProfile → changePassword → **old token 401** →
password login → deleteAccount → **deleted token 401**. Auth session: static-token stub
(`MutableBearerAuthSession`). With `MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1`, it also runs
the P3/P4 endpoint and negative matrix with per-account cleanup leases.

**B. app XCTest** (gated `MAVIO_RUN_REAL_BACKEND_TESTS=1`) —
`RealBackendLifecycleTests` keeps the static-token lifecycle; `RealBackendAutoRefreshTests`,
`RealBackendForcedLogoutReloginTests`, and `RealBackendSessionUITests` use the real
coordinator. The UI suite adds UI-1..3 when the EXTENDED flag is enabled. The original
lifecycle is:
register → me → listCredits → refreshSession → concurrent protected reads → listSessions →
delete. Plus
`RealBackendConfigurationTests` (config parsing only, no network).

**C. `Scripts/run-cross-platform-network-tests.sh`** — orchestrates A + B (+ Android) as a
manual `workflow_dispatch` release gate.

**D. App-target unit tests (fakes, not live backend)** — `TokenRefreshCoordinatorTests`,
`CoordinatedAuthSessionTests`, `CoordinatedAuthSessionPublicCloseTests`,
`NetworkRequestEpochLeaseTests`, `Auth401ReplayContractFixtureTests`,
`AppSessionViewStateTests`, `AuthenticationFlowModelTests`, `AuthenticationViewTests`,
`AccountLifecycleTests`, `AccountAdmissionTests`, `UserCoreAccountStateTests`. These prove
the single-flight refresh, epoch fencing, and login-required transitions **against mocked
transports**.

### The critical gap (implementation now present)

> The original live-backend suites (A, B) drove a **static-token stub** and called
> `refreshSession()` **manually**. They did not exercise the real
> `AppAuthSessionCoordinator` refresh/logout
> machinery against the live backend. So the app's actual behaviors —
> **proactive auto-refresh near expiry**, **reactive 401 → force-refresh → retry**, and
> **refresh-failure → `loginRequired` → re-login** — are verified only against fakes (layer
> D), never end-to-end against `testing.api.volosophy.ai`.

`RealBackendAutoRefreshTests`, `RealBackendForcedLogoutReloginTests`, and
`RealBackendSessionUITests` close this harness gap in code. The CORE set has a clean
live-backend Simulator pass. The user-visible 401 checkpoint also has a clean physical-device
pass; only the complete IV-1..5 matrix still lacks a clean physical-device run.

### 2026-07-24 Leo physical-device 401 checkpoint

The canonical local entry point is `Scripts/run-real-backend-401-device-test.sh`. It requires
an explicit connected-device identifier, builds a signed device test bundle, injects only the
real-backend gate and approved fixed-code opt-in into its temporary `.xctestrun`, selects the
single `RealBackendSessionUITests` checkpoint, and fails closed against structured `.xcresult`
output.

- Leo's iPhone 15 Pro Max, iOS 26.5.2: **1 passed, 0 skipped, 0 failed**, 3.587 seconds.
- Covered with the real testing backend: invalid bearer → backend 401 →
  `loginRequired` + expiry toast → real password re-login; the same test also verifies
  logout/re-login and delete-account cleanup (UI-4/5/6).
- This is an **app-hosted XCTest of the real SwiftUI state/model wiring**, not an
  `XCUIApplication` black-box UI test.
- A direct host-environment attempt correctly produced two skips and is not counted as a pass;
  physical XCTest configuration must be injected through the generated `.xctestrun`.
- The combined forced-invalidation run did not pass: its first attempt reached IV-4 recovery
  registration before a backend 422, and the isolated retry received 422 during initial
  registration. This is evidence of testing-backend registration/verification pressure, not
  evidence of a 401 product failure. IV-1..5 therefore remains pending as a complete physical
  matrix; do not report it as green.

Deterministic package coverage for 401 refresh/replay/terminal mapping remains green:
8 focused tests passed with no failure. The device checkpoint deliberately does not retry or
loop over disposable registrations.

---

## 3. New harness: exercise the *real* coordinator against the backend

The app wires the coordinator in `MavioAPIClient.Dependencies` →
`makeAppAuthSessionCoordinator` (`Mavio/Networking/NetworkClient.swift:106`): an
`AppAuthSessionCoordinator` whose `refreshTokenLoader` sends `MavioAuthAPI.refreshSession()`
over a borrowed refresh client, reading/writing token state through `UserCore`.

A live-backend test reproduces this with **test-owned instances** (never
`UserCore.shared` / `MavioAPIClient.shared`) and the same admission/commit path used by
`AuthenticationNetworkAdapter.live`:

```
let env = try NetworkEnvironment(baseURL: testingBaseURL, isDebug: true)
let userCore = UserCore()                     // in-memory credential store
let deps = MavioAPIClient.Dependencies(
    environmentProvider: RealBackendEnvironmentProvider(environment: env),
    authSession: nil,                          // ← nil ⇒ builds the REAL coordinator + refresh loop
    userCore: userCore,
    managedSession: MavioAPIClient.createCustomSession(...)
)
let client = MavioAPIClient.makeClient(dependencies: deps)
let coordinator = deps.authSession as! AppAuthSessionCoordinator

let generation = try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
let jwt = try await unauthenticatedClient.send(MavioAuthAPI.signIn(...))
guard await MavioAPIClient.commitAuthSession(
    jwt,
    expectedSessionGeneration: generation,
    using: coordinator
) else { throw TestFailure.staleLoginCommit }
```

After the real commit has made the credential durable, replace only its local expiry metadata
with the generation-checked `UserCore.updateTokenIfSessionGenerationReturningCurrentGeneration`
helper. Do **not** seed with `userCore.update(token:)`: that bypasses login admission/commit and
marks the credential non-durable. The JWT string remains server-valid while the controlled
`Token.expiresAt` deterministically drives `nearlyExpired(threshold: 300s)`.

Observability seams already present:
- `UserCore.loginRequiredNotification` (+ `sessionChangeReasonNotificationValueKey`) — assert
  forced-logout transitions and reason (`terminalInvalidation`, `logout`, `deletion`).
- `userCore.currentTokenSnapshot()` / `loginRequired()` — assert generation, expiry commit,
  token reuse, and sign-out. Do not require the refreshed JWT string to differ unless the backend
  contract explicitly guarantees rotation.
- A test `NetworkLogging` recorder, reset immediately before the action window — count request
  events matching `POST` + three path segments. During RF tests the only business call is
  `GET /users/me`, so this sanitized signature uniquely identifies
  `POST /sessions/current/refresh` without exposing paths or tokens. Session-list size is **not**
  a refresh counter.
- `AppAuthSessionCoordinator` `*ForTesting` hooks — order concurrent refreshes if needed.

Proposed location: `MavioTests/RealBackend/` (same gate + config loader as suite B), split by
theme (see §7). Extract configuration and account creation helpers from suite B; use the
stronger cleanup contract in §6 rather than copying its current token-only fallback.

---

## 4. Flagship scenarios (the two named asks)

### S-AUTH-REFRESH — near-expiry / expired → automatic refresh

| ID | Scenario | Setup | Expected |
|----|----------|-------|----------|
| RF-1 | Proactive refresh when nearly expired | Commit a real session, then set local `expiresAt = now+60s` (< 300 threshold) with the generation-checked helper | First `.refreshable` call (`me`) records one refresh request; `UserCore` commits the backend JWT/expiry and advances generation; `me` succeeds |
| RF-2 | Proactive refresh when already expired | Seed `expiresAt = now-10s` | Same as RF-1 (refresh path taken; request succeeds) |
| RF-3 | No refresh when token is fresh | Set local `expiresAt = now+3600s` | `me` succeeds; token/generation unchanged; recorder sees zero refresh requests |
| RF-4 | Single-flight under concurrency | Seed near-expiry; fire N concurrent `.refreshable` reads | Recorder sees exactly **one** refresh request; all N succeed with the committed result |
| RF-5 | Refreshed token is reused by next call | After RF-1, reset the recorder and issue a second `.refreshable` call | Uses the committed token and records no second refresh |

### S-AUTH-INVALID — invalid token → forced logout → re-login

For each invalidation vector, drive a `.refreshable` request through the real coordinator and
assert the terminal transition, then re-authenticate and confirm recovery.

| ID | Invalidation vector | Expected terminal behavior | Recovery |
|----|--------------------|-----------------------------|----------|
| IV-1 | Password changed on another session (old access token) | Refresh (or 401→force-refresh) returns 401 → `handleRefreshFailure` → `UserCore.clearSessionAndRequireLogin` → `loginRequired` notification (reason `terminalInvalidation`); request throws unauthorized | Password login → new session → `me` succeeds |
| IV-2 | Current session signed out (`DELETE /sessions/current`) | Same terminal transition | Re-login recovers |
| IV-3 | This session revoked by id from another session (`DELETE /sessions/{id}`) | Same terminal transition | Re-login recovers |
| IV-4 | Account deleted (`DELETE /users/me`) | Same, reason maps to terminal invalidation; token 401 | Register a **new disposable account** and prove the coordinator recovers; same-email re-registration remains DL-3 MANUAL |
| IV-5 | Garbage / truncated token | 401 on first protected call → terminal | Re-login recovers |
| IV-6 | UI wiring: `AppSessionViewState` observes `loginRequired` | `displayState → .loginRequired`, toast "Your session has expired. Please log in again.", `authenticationResetGeneration` bumps | `AuthenticationFlowModel.submitLogin` returns to `.networkWiring` |

IV-6 is the "退出重新进入登录" flow at the UI layer: assert `AppSessionViewState` reacts to the
notification produced by a **real** backend 401, then a real re-login restores the
authenticated route.

> Constraint (single-token model): `refreshSession` is `.noRefresh` and sends the **current**
> bearer, so there is no separate long-lived refresh token. A server-invalid access token
> therefore also fails refresh — which is exactly why invalidation surfaces as forced logout
> (IV-*), not silent recovery. Clean "expired-but-refreshable" only exists as the local-clock
> near-expiry case (RF-*).

---

## 5. Full scenario catalog (happy + error paths)

Coverage key: ✅ live-backend verified · 🧪 automated and build-verified, but without a clean
live pass yet · 🟡 partial/raw-API only · ❌ gap.

Execution modes are separate from current coverage:

| Mode | Runs where | Purpose |
|------|------------|---------|
| **CORE** | default manual release gate | Existing lifecycle plus RF-*, IV-*, and UI-4/5/6; must fail closed if any required test is absent or skipped |
| **EXTENDED** | `MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1` | Stateful endpoint breadth, negative cases, multiple accounts/sessions, and rate-limit-sensitive work |
| **FIXTURE** | normal local unit/contract suites | Deterministic transport failures, request/header inspection, oversized bodies, and other cases that the public backend cannot safely seed |
| **MANUAL** | documented operator run | Apple identity-token cases and backend-policy discovery; never reported as automated coverage |

Automation ownership for the newly added and remaining rows:

| Mode | IDs |
|------|-----|
| CORE | RF-1..5, IV-1..6, XC-2, UI-4..6 |
| EXTENDED | VC-2..5, RG-2/3/5/6, SS-2..5, PR-3/4, AV-1/3, CR-3/6, IN-1/2, EM-1/2/4, PW-2/4/5, UI-1..3 |
| FIXTURE | PR-5, AV-2, XC-3/4/6 |
| MANUAL until an exact backend policy/credential/seed exists | RG-7, SS-6, CR-2/4/5, EM-3, DL-3 |

An EXTENDED test may run only when its state can be created through public APIs in the same run:

- **Two-session cases:** log the same disposable account in twice, retain both JWTs, identify
  each session by switching the static cleanup client token and reading `current`.
- **Invite / credit notice:** create accounts A and B, redeem A's invite with B, then query A's
  credits/notice. Promote CR-4/5 from MANUAL to EXTENDED only after this state transition is
  confirmed as a backend contract; never pass conditionally when no notice appears.
- **Email/password mutation:** track the current email and password hash after every successful
  mutation so recovery and cleanup use the latest credentials.
- **Credits pagination:** do not create dozens of accounts to manufacture 51 rows. CR-2 stays
  manual until the testing backend provides a supported seed/fixture mechanism.
- **Fault cases:** PR-5/XC-6 use the existing local transport fixtures (or a bounded local proxy),
  not production-like requests whose failure timing cannot be controlled.

No test may turn a missing prerequisite into a passing assertion. CORE skips fail the runner;
EXTENDED prerequisites fail extended preflight; MANUAL cases are omitted from automated totals.

Tier mapping (see §1a): **Tier 1 (live app scenarios)** = C1(VC-1/3), C2, C6, C9(PW-4/5 reset),
C10, and the session sign-out parts of C3, plus the flagship C-AUTH/§4 and app flows C12.
**Tier 2 (SDK surface — target the CLI smoke tool, label as surface not app scenario)** =
C4 (profile edit), C5 (avatar), C7 (invite), C8 (email change/bind), C9 PW-1/2 (change
password), C3 SS-2/3/6 (multi-session/revoke). Keep Tier-2 rows so coverage is complete, but
do not present them as user-facing app flows until a feature wires them.

### C1 — Verification codes (`/verifications`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| VC-1 | request `register` code | 2xx empty | ✅ |
| VC-2 | request `changeEmail` code (endpoint auth is `.none`; account setup is needed only for the later change flow) | 2xx | 🧪 |
| VC-3 | request `resetPassword` code | 2xx | 🧪 |
| VC-4 | malformed email | 4xx mapped to backend error | 🧪 |
| VC-5 | resend throttle / rate limit | 429/4xx surfaced (align to UI resend timer) | 🧪 |

### C2 — Registration & sign-in (`POST /sessions`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| RG-1 | emailRegister happy path | bearer JWT, `expires_at` future | ✅ |
| RG-2 | duplicate email register | 4xx conflict | 🧪 |
| RG-3 | wrong/expired verification code | 4xx | 🧪 |
| RG-4 | emailPassword login happy | bearer JWT | ✅ (A) |
| RG-5 | login wrong password | 401/4xx | 🧪 |
| RG-6 | login unknown email | 4xx | 🧪 |
| RG-7 | apple sign-in | bearer JWT (needs valid identity token — likely un-runnable in CI, document as manual) | ❌ |
| RG-8 | JWT shape: `token_type == bearer`, non-empty, future expiry | validated | ✅ |

### C3 — Session list & multi-session (`GET /sessions`, `DELETE /sessions/{id}`, `/current`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| SS-1 | list sessions includes `current` | true | ✅ |
| SS-2 | second login creates 2nd session | list has 2, one current | 🧪 |
| SS-3 | revoke other session by id | list shrinks; other token 401 | 🧪 |
| SS-4 | revoke current session id == signOut semantics | current invalid | 🧪 |
| SS-5 | signOut then reuse token | 401 | 🧪 |
| SS-6 | revoke already-revoked id | manual discovery records the exact status/error code; automate only after policy is approved | ❌ |

### C4 — Profile (`GET/PATCH /users/me`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| PR-1 | me returns identity (email/username/inviteCode) | matches account | ✅ |
| PR-2 | update username | echoed | ✅ (A) |
| PR-3 | update full profile (birthday/gender/hand/height/weight/ntrp) | echoed, unit strings correct | 🧪 |
| PR-4 | update invalid username (empty/too long/dupe) | 4xx | 🧪 |
| PR-5 | PATCH transient retry (`retryTransientFailures`) is safe/idempotent | single logical effect | ❌ |

### C5 — Avatar (`PUT /users/me/avatar`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| AV-1 | upload PNG bytes (octet-stream) | UserView with avatar url | 🧪 |
| AV-2 | upload empty / oversized body | 4xx | ❌ |
| AV-3 | me reflects new avatar | avatar non-nil | 🧪 |

### C6 — Credits & notices (`/users/me/credits`, `/notices`, `/notices/read`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| CR-1 | list credits | array (empty ok) | ✅ |
| CR-2 | credits pagination (`last`,`limit`) | page window honored | ❌ |
| CR-3 | creditNotice decodes JSON `null` | `nil` handled | 🧪 |
| CR-4 | creditNotice present | CreditNoticeView | ❌ |
| CR-5 | markCreditNoticeRead posts `{id}` → empty | 2xx; subsequent notice cleared | ❌ |
| CR-6 | mark unknown notice id | 4xx | 🧪 |

### C7 — Invite (`/users/me/invite/redeem`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| IN-1 | redeem valid invite | UserView `inviteRedeemed=true`, balance delta | 🧪 |
| IN-2 | redeem own/invalid/second time | 4xx | 🧪 |

### C8 — Email change / bind (`PUT /users/me/email`, `POST /users/me/email/bind`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| EM-1 | changeEmail with `changeEmail` code | UserView new email | 🧪 |
| EM-2 | changeEmail wrong code | 4xx | 🧪 |
| EM-3 | bindEmail on apple-only account | UserView `hasPassword=true` | ❌ (needs apple acct) |
| EM-4 | login with new email after change | succeeds | 🧪 |

### C9 — Password change / reset (`PUT /users/me/password`, `POST /users/password/reset`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| PW-1 | changePassword happy | 2xx; **old token → 401** | ✅ (A step 9–10) |
| PW-2 | changePassword wrong old hash | 4xx | 🧪 |
| PW-3 | login with new password | succeeds | ✅ (A) |
| PW-4 | resetPassword with `resetPassword` code | 2xx; old password rejected; new works | 🧪 |
| PW-5 | resetPassword wrong code | 4xx | 🧪 |

### C10 — Account deletion & re-registration
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| DL-1 | delete account | 2xx; **deleted token → 401** | ✅ (A/B) |
| DL-2 | me after delete | 401 | ✅ (A) |
| DL-3 | re-register same email post-delete | manual discovery records the exact allowed/error contract; automate only after policy is approved | ❌ |

### C11 — Cross-cutting (transport / contract / security)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| XC-1 | concurrent protected reads share one token | all succeed | ✅ (B) |
| XC-2 | 401 body maps to `NetworkError.unauthorized` (backend code preserved) | typed error | ✅ CORE |
| XC-3 | non-401 backend error maps to `.backend(status)` | typed error | 🟡 (fixtures) |
| XC-4 | device headers (appCode/version/platform) sent | present | 🟡 (fixtures) |
| XC-5 | no raw JWT in logs/diagnostics | redacted | ✅ (policy) |
| XC-6 | request timeout / offline → transient, not forced logout | no `loginRequired` | ❌ |

### C12 — App-layer flows (`AuthenticationFlowModel`, `AppSessionViewState`)
Drive the SwiftUI models with the **real** client to cover user-visible flows end-to-end.
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| UI-1 | register → verification → success → networkWiring | authenticated route | ✅ EXTENDED |
| UI-2 | login → networkWiring | authenticated route | ✅ EXTENDED |
| UI-3 | forgot password → reset → login | recovers | ✅ EXTENDED |
| UI-4 | backend 401 → `.loginRequired` + expiry toast (IV-6) | transition + toast | ✅ CORE + Leo physical |
| UI-5 | logout button → retire + `.loginRequired`, then re-login | round-trips | ✅ CORE + Leo physical |
| UI-6 | delete account → `.loginRequired` + data cleanup | exits | ✅ CORE + Leo physical |

---

## 6. Constraints & non-runnables (call out explicitly)

- **Apple sign-in (RG-7, EM-3):** needs a real Apple identity token; mark as manual/skipped
  with a documented reason rather than faking against the live backend.
- **Rate limits (VC-5):** the resend throttle may make back-to-back code requests flaky;
  gate behind an opt-in flag and keep disposable emails unique per run.
- **Verification code:** a single shared test code is used for all `Register`/`ChangeEmail`/
  `ResetPassword` flows via `MAVIO_TEST_VERIFICATION_CODE`; error-code tests (RG-3, PW-5)
  must use a *deliberately wrong* code, not the real one.
- **Cleanup is part of pass/fail:** every case creates disposable accounts and must delete them
  after verifying identity. A per-account lease tracks current email, current/previous password
  hashes, known live JWTs, and whether deletion already succeeded; diagnostics expose only the
  existing redacted account identifier.
- **Cleanup order:** try a known live JWT with a static-bearer cleanup client; if the test
  intentionally invalidated it, sign in with the latest credentials and retry; then try the one
  previous credential variant when a password/email mutation may have failed between server
  success and local bookkeeping. Deleting the account retires all its sessions, so no separate
  session sweep is needed after a verified delete.
- **Failure behavior:** expected account deletion (IV-4/UI-6) marks the lease complete. Any other
  cleanup failure fails the test/runner rather than being logged as best effort. Reuse the CLI
  smoke fallback-cleaner pattern; do not copy suite B's current token-only cleanup.
- **Secrets:** never log raw JWTs, password hashes, or the verification code (existing policy).

---

## 7. Proposed implementation increments

1. ✅ **P1 — Flagship auth + fail-closed gate.** Extract shared configuration/account helpers;
   add the test-owned real coordinator, sanitized request recorder, and cleanup lease. Add
   `RealBackendAutoRefreshTests` (RF-1..5) and
   `RealBackendForcedLogoutReloginTests` (IV-1..5). In the **same change**, update
   `run-real-backend-tests.sh` `-only-testing` selections, its xcresult required-suite/test
   manifest, and `validate-network-ci-config.rb`. The gate must prove all old and new CORE tests
   passed; selecting only `RealBackendLifecycleTests` is a false green.
2. ✅ **P2 — UI round-trip.** Add `RealBackendSessionUITests`, wiring test-owned
   `AppSessionViewState` + `AuthenticationFlowModel` adapters to the same client/coordinator.
   CORE covers UI-4..6/IV-6; UI-1..3 run only in EXTENDED mode. Extend runner selection and
   structured-result validation in this same change.
3. ✅ **P3 — Deterministic endpoint breadth.** Extend `Tools/MavioBackendSmoke` for automatable
   EXTENDED happy paths and their public-API setup: VC-2/3, SS-2/3, PR-3, AV-1/3, CR-3,
   IN-1, EM-1/4, and PW-4. Do not add CR-2/4/5 until their seed contract exists.
4. ✅ **P4 — Deterministic negative matrix.** Extend the CLI for VC-4/5, RG-2/3/5/6, SS-4/5,
   PR-4, CR-6, IN-2, EM-2, and PW-2/5. Keep PR-5/AV-2/XC-3/4/6 in fixture suites and the
   MANUAL IDs out of automated totals.
5. ✅ **P5 — Closeout.** Verify every unfinished catalog ID still has exactly one execution mode
   and owner; update the human-readable gate summary with CORE/EXTENDED pass/fail/skip counts.
   Keep the manual `workflow_dispatch` release-gate policy; no automatic trigger is introduced.

The CORE gate continues to use `MAVIO_RUN_REAL_BACKEND_TESTS=1`. Every EXTENDED row, including
UI-1..3, additionally requires `MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1`; absence means those
tests are explicitly out of the run, not silently counted as coverage. Every increment that adds
a CORE test also updates runner selection and xcresult validation, so it is independently
fail-closed when merged.

---

## 8. Decisions & open items

- **Status (2026-07-22): implemented; CORE live-verified.** The iOS 26.5 Simulator CORE run
  passed all four required suites/methods (five tests executed, one expected EXTENDED skip,
  zero failures). Optional EXTENDED XCTest, the EXTENDED CLI matrix, fail-closed xcresult
  manifests, runner propagation, and the manual workflow input are present. Package tests pass
  (`MavioNetwork` 673/673, smoke tool 27/27). UI-1/2/3 also pass against the live backend on a
  signed iPhone test run (one test, 8.67 s, zero failures, including account cleanup). The
  remaining EXTENDED endpoint rows stay 🧪 until the CLI matrix completes in one clean live run.
- **Test home (decided):** P1/P2 (flagship auth + UI round-trip) → **app XCTest target** (real
  coordinator); P3/P4 (endpoint breadth + error/multi-session matrix) → **`Tools/MavioBackendSmoke`
  CLI** (fast, no simulator, no coordinator needed).
- **Gate split (decided):** auth lifecycle and UI terminal transitions are CORE; endpoint breadth,
  multi-account state, and 4xx/rate-limit cases are EXTENDED; controlled faults remain fixtures.
- **Open backend contracts:** exact repeated-revoke behavior (SS-6), same-email re-registration
  after deletion (DL-3), and a supported credit-history/notice seed. These remain MANUAL and
  cannot block or inflate automated coverage until their expected results are exact.
