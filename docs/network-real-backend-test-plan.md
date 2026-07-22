# Real Backend Test Plan (Coverage Design)

Status: proposal · Author: design pass 2026-07-21 · Backend: `https://testing.api.volosophy.ai` (OpenAPI 0.5.1)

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

Three suites hit the real backend today; a fourth layer unit-tests the coordinator with fakes.

**A. `Tools/MavioBackendSmoke` (CLI, 14 steps)** — register → me → refresh → me →
listSessions → listCredits → updateProfile → changePassword → **old token 401** →
password login → deleteAccount → **deleted token 401**. Auth session: static-token stub
(`MutableBearerAuthSession`).

**B. `MavioTests/RealBackendLifecycleTests`** (gated `MAVIO_RUN_REAL_BACKEND_TESTS=1`) —
register → me → listCredits → refreshSession → concurrent protected reads → listSessions →
delete. Auth session: static-token stub (`RealBackendAuthSession`). Plus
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

### The critical gap

> Both live-backend suites (A, B) drive a **static-token stub** and call `refreshSession()`
> **manually**. Neither exercises the real `AppAuthSessionCoordinator` refresh/logout
> machinery against the live backend. So the app's actual behaviors —
> **proactive auto-refresh near expiry**, **reactive 401 → force-refresh → retry**, and
> **refresh-failure → `loginRequired` → re-login** — are verified only against fakes (layer
> D), never end-to-end against `testing.api.volosophy.ai`.

The two scenarios called out in the request live exactly in this gap.

---

## 3. New harness: exercise the *real* coordinator against the backend

The app wires the coordinator in `MavioAPIClient.Dependencies` →
`makeAppAuthSessionCoordinator` (`Mavio/Networking/NetworkClient.swift:106`): an
`AppAuthSessionCoordinator` whose `refreshTokenLoader` sends `MavioAuthAPI.refreshSession()`
over a borrowed refresh client, reading/writing token state through `UserCore`.

A live-backend test can reproduce this exactly with **test-owned instances** (never
`UserCore.shared` / `MavioAPIClient.shared`):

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
```

Seed the session by logging in with a `.none` client, then
`await userCore.update(token: Token(token: jwt.token, expiresAt: <controlled>))`. Because
`Token.expiresAt` is controlled locally, we can **deterministically** drive the refresh
policy (`nearlyExpired(threshold: 300s)`) while the JWT string stays server-valid.

Observability seams already present:
- `UserCore.loginRequiredNotification` (+ `sessionChangeReasonNotificationValueKey`) — assert
  forced-logout transitions and reason (`terminalInvalidation`, `logout`, `deletion`).
- `userCore.currentTokenSnapshot()` / `loginRequired()` — assert token rotation & sign-out.
- `AppAuthSessionCoordinator` `*ForTesting` hooks — order concurrent refreshes if needed.

Proposed location: `MavioTests/RealBackend/` (same gate + config loader as suite B), split by
theme (see §7). Keep disposable-account creation/cleanup helpers shared with suite B.

---

## 4. Flagship scenarios (the two named asks)

### S-AUTH-REFRESH — near-expiry / expired → automatic refresh

| ID | Scenario | Setup | Expected |
|----|----------|-------|----------|
| RF-1 | Proactive refresh when nearly expired | Seed token `expiresAt = now+60s` (< 300 threshold), real JWT | First `.refreshable` call (`me`) triggers `POST /sessions/current/refresh`; `UserCore` token rotates to a new JWT with later `expiresAt`; `me` succeeds |
| RF-2 | Proactive refresh when already expired | Seed `expiresAt = now-10s` | Same as RF-1 (refresh path taken; request succeeds) |
| RF-3 | No refresh when token is fresh | Seed `expiresAt = now+3600s` | `me` succeeds; token **unchanged**; no refresh call (assert via logger/session-list count) |
| RF-4 | Single-flight under concurrency | Seed near-expiry; fire N concurrent `.refreshable` reads | Exactly **one** refresh occurs; all N succeed on the rotated token |
| RF-5 | Refreshed token is durable for next call | After RF-1, issue a second `.refreshable` call | Uses rotated token, no second refresh |

### S-AUTH-INVALID — invalid token → forced logout → re-login

For each invalidation vector, drive a `.refreshable` request through the real coordinator and
assert the terminal transition, then re-authenticate and confirm recovery.

| ID | Invalidation vector | Expected terminal behavior | Recovery |
|----|--------------------|-----------------------------|----------|
| IV-1 | Password changed on another session (old access token) | Refresh (or 401→force-refresh) returns 401 → `handleRefreshFailure` → `UserCore.clearSessionAndRequireLogin` → `loginRequired` notification (reason `terminalInvalidation`); request throws unauthorized | Password login → new session → `me` succeeds |
| IV-2 | Current session signed out (`DELETE /sessions/current`) | Same terminal transition | Re-login recovers |
| IV-3 | This session revoked by id from another session (`DELETE /sessions/{id}`) | Same terminal transition | Re-login recovers |
| IV-4 | Account deleted (`DELETE /users/me`) | Same, reason maps to terminal invalidation; token 401 | Re-**register** (account gone) |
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

Coverage key: ✅ live-covered (A/B) · 🟡 partial/raw-API only · ❌ gap.

Tier mapping (see §1a): **Tier 1 (live app scenarios)** = C1(VC-1), C2, C6, C9(PW-4/5 reset),
C10, and the session sign-out parts of C3, plus the flagship C-AUTH/§4 and app flows C12.
**Tier 2 (SDK surface — target the CLI smoke tool, label as surface not app scenario)** =
C4 (profile edit), C5 (avatar), C7 (invite), C8 (email change/bind), C9 PW-1/2 (change
password), C3 SS-2/3/6 (multi-session/revoke). Keep Tier-2 rows so coverage is complete, but
do not present them as user-facing app flows until a feature wires them.

### C1 — Verification codes (`/verifications`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| VC-1 | request `register` code | 2xx empty | ✅ |
| VC-2 | request `changeEmail` code (authed) | 2xx | ❌ |
| VC-3 | request `resetPassword` code | 2xx | ❌ |
| VC-4 | malformed email | 4xx mapped to backend error | ❌ |
| VC-5 | resend throttle / rate limit | 429/4xx surfaced (align to UI resend timer) | ❌ |

### C2 — Registration & sign-in (`POST /sessions`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| RG-1 | emailRegister happy path | bearer JWT, `expires_at` future | ✅ |
| RG-2 | duplicate email register | 4xx conflict | ❌ |
| RG-3 | wrong/expired verification code | 4xx | ❌ |
| RG-4 | emailPassword login happy | bearer JWT | ✅ (A) |
| RG-5 | login wrong password | 401/4xx | ❌ |
| RG-6 | login unknown email | 4xx | ❌ |
| RG-7 | apple sign-in | bearer JWT (needs valid identity token — likely un-runnable in CI, document as manual) | ❌ |
| RG-8 | JWT shape: `token_type == bearer`, non-empty, future expiry | validated | ✅ |

### C3 — Session list & multi-session (`GET /sessions`, `DELETE /sessions/{id}`, `/current`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| SS-1 | list sessions includes `current` | true | ✅ |
| SS-2 | second login creates 2nd session | list has 2, one current | ❌ |
| SS-3 | revoke other session by id | list shrinks; other token 401 | ❌ |
| SS-4 | revoke current session id == signOut semantics | current invalid | ❌ |
| SS-5 | signOut then reuse token | 401 | 🟡 |
| SS-6 | revoke already-revoked id | idempotent/4xx | ❌ |

### C4 — Profile (`GET/PATCH /users/me`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| PR-1 | me returns identity (email/username/inviteCode) | matches account | ✅ |
| PR-2 | update username | echoed | ✅ (A) |
| PR-3 | update full profile (birthday/gender/hand/height/weight/ntrp) | echoed, unit strings correct | ❌ |
| PR-4 | update invalid username (empty/too long/dupe) | 4xx | ❌ |
| PR-5 | PATCH transient retry (`retryTransientFailures`) is safe/idempotent | single logical effect | ❌ |

### C5 — Avatar (`PUT /users/me/avatar`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| AV-1 | upload PNG bytes (octet-stream) | UserView with avatar url | ❌ |
| AV-2 | upload empty / oversized body | 4xx | ❌ |
| AV-3 | me reflects new avatar | avatar non-nil | ❌ |

### C6 — Credits & notices (`/users/me/credits`, `/notices`, `/notices/read`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| CR-1 | list credits | array (empty ok) | ✅ |
| CR-2 | credits pagination (`last`,`limit`) | page window honored | ❌ |
| CR-3 | creditNotice decodes JSON `null` | `nil` handled | ❌ |
| CR-4 | creditNotice present | CreditNoticeView | ❌ |
| CR-5 | markCreditNoticeRead posts `{id}` → empty | 2xx; subsequent notice cleared | ❌ |
| CR-6 | mark unknown notice id | 4xx | ❌ |

### C7 — Invite (`/users/me/invite/redeem`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| IN-1 | redeem valid invite | UserView `inviteRedeemed=true`, balance delta | ❌ |
| IN-2 | redeem own/invalid/second time | 4xx | ❌ |

### C8 — Email change / bind (`PUT /users/me/email`, `POST /users/me/email/bind`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| EM-1 | changeEmail with `changeEmail` code | UserView new email | ❌ |
| EM-2 | changeEmail wrong code | 4xx | ❌ |
| EM-3 | bindEmail on apple-only account | UserView `hasPassword=true` | ❌ (needs apple acct) |
| EM-4 | login with new email after change | succeeds | ❌ |

### C9 — Password change / reset (`PUT /users/me/password`, `POST /users/password/reset`)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| PW-1 | changePassword happy | 2xx; **old token → 401** | ✅ (A step 9–10) |
| PW-2 | changePassword wrong old hash | 4xx | ❌ |
| PW-3 | login with new password | succeeds | ✅ (A) |
| PW-4 | resetPassword with `resetPassword` code | 2xx; old password rejected; new works | ❌ |
| PW-5 | resetPassword wrong code | 4xx | ❌ |

### C10 — Account deletion & re-registration
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| DL-1 | delete account | 2xx; **deleted token → 401** | ✅ (A/B) |
| DL-2 | me after delete | 401 | ✅ (A) |
| DL-3 | re-register same email post-delete | allowed or 4xx (document backend policy) | ❌ |

### C11 — Cross-cutting (transport / contract / security)
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| XC-1 | concurrent protected reads share one token | all succeed | ✅ (B) |
| XC-2 | 401 body maps to `NetworkError.unauthorized` (backend code preserved) | typed error | 🟡 |
| XC-3 | non-401 backend error maps to `.backend(status)` | typed error | 🟡 (fixtures) |
| XC-4 | device headers (appCode/version/platform) sent | present | 🟡 (fixtures) |
| XC-5 | no raw JWT in logs/diagnostics | redacted | ✅ (policy) |
| XC-6 | request timeout / offline → transient, not forced logout | no `loginRequired` | ❌ |

### C12 — App-layer flows (`AuthenticationFlowModel`, `AppSessionViewState`)
Drive the SwiftUI models with the **real** client to cover user-visible flows end-to-end.
| ID | Case | Expect | Cov |
|----|------|--------|-----|
| UI-1 | register → verification → success → networkWiring | authenticated route | 🟡 (fakes) |
| UI-2 | login → networkWiring | authenticated route | 🟡 (fakes) |
| UI-3 | forgot password → reset → login | recovers | 🟡 (fakes) |
| UI-4 | backend 401 → `.loginRequired` + expiry toast (IV-6) | transition + toast | ❌ live |
| UI-5 | logout button → retire + `.loginRequired`, then re-login | round-trips | 🟡 (fakes) |
| UI-6 | delete account → `.loginRequired` + data cleanup | exits | 🟡 (fakes) |

---

## 6. Constraints & non-runnables (call out explicitly)

- **Apple sign-in (RG-7, EM-3):** needs a real Apple identity token; mark as manual/skipped
  with a documented reason rather than faking against the live backend.
- **Rate limits (VC-5):** the resend throttle may make back-to-back code requests flaky;
  gate behind an opt-in flag and keep disposable emails unique per run.
- **Verification code:** a single shared test code is used for all `Register`/`ChangeEmail`/
  `ResetPassword` flows via `MAVIO_TEST_VERIFICATION_CODE`; error-code tests (RG-3, PW-5)
  must use a *deliberately wrong* code, not the real one.
- **Cleanup:** every case creates a disposable account and must delete it (verify identity
  before delete, as suites A/B already do). Add best-effort teardown for multi-session and
  email-change cases.
- **Secrets:** never log raw JWTs, password hashes, or the verification code (existing policy).

---

## 7. Proposed implementation increments

1. **P1 — Flagship auth (this request's core).** New `MavioTests/RealBackend/` files:
   `RealBackendAutoRefreshTests` (RF-1..5) and `RealBackendForcedLogoutReloginTests`
   (IV-1..5), both on the **real coordinator + test `UserCore`** harness (§3). Highest value.
2. **P2 — UI round-trip.** `RealBackendSessionUITests` (UI-4, UI-5, IV-6) wiring
   `AppSessionViewState` + `AuthenticationFlowModel` to the real client.
3. **P3 — Endpoint breadth (happy paths).** **Decided:** land this by extending the
   `Tools/MavioBackendSmoke` CLI lifecycle (no simulator, fastest) for C4–C10 happy paths
   (profile, avatar, credits/notices, invite, email, reset) — additive to the existing
   static-token flow, which needs no real coordinator.
4. **P4 — Error & multi-session matrix.** RG-2/3/5, SS-2/3/4, CR-5/6, PW-2/4, EM-1/2 — the
   4xx assertions and 2-session revocation flows.
5. **P5 — Runner + CI.** Extend `run-real-backend-tests.sh` counts/labels; keep the manual
   `workflow_dispatch` release-gate policy (no auto-trigger).

Each increment is independently runnable via the existing `MAVIO_RUN_REAL_BACKEND_TESTS=1`
gate and env contract, so nothing new is required to execute them locally.

---

## 8. Decisions & open items

- **Status (2026-07-21): design only.** Plan approved as a design; no test code to be written
  yet, pending review.
- **Test home (decided):** P1/P2 (flagship auth + UI round-trip) → **app XCTest target** (real
  coordinator); P3/P4 (endpoint breadth + error/multi-session matrix) → **`Tools/MavioBackendSmoke`
  CLI** (fast, no simulator, no coordinator needed).
- **Open:** whether to run error-path cases (C11/4xx) on every gate run or behind a second
  opt-in flag to keep the core gate fast and rate-limit-safe.
