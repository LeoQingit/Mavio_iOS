# iOS Account Session, Authentication, Profile, and Credits Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Keep the tasks sequential where they share `UserCore`, `AppSessionViewState`, or `MainTabView`; use parallel workers only for disjoint test/asset work. Track progress with the checkbox steps below.

**Goal:** Replace the design-only account surfaces with secure session restore, real authentication, shared profile/credit state, foreground Credits Notices, and safe logout/account deletion while preserving the approved UI geometry.

**Architecture:** Deepen `UserCore` as the authoritative account Module. Put the JWT behind one synchronous credential-store seam, keep the real current-user snapshot in memory, expose it through the `AppSessionViewState` UI Adapter, and retain generation checks at every publication boundary. Add focused auth, Credits, notice, and cleanup Modules only where each hides a meaningful concurrency or platform seam; do not introduce a repository layer, general polling framework, or second session owner.

**Tech Stack:** Swift 5 language mode with strict concurrency checks where already enabled, SwiftUI/Observation, Security, CryptoKit, AuthenticationServices, MavioNetwork, XCTest, and the existing Xcode project/scheme.

**Approved design:** `docs/superpowers/specs/2026-07-18-ios-account-session-auth-profile-credits-design.md`

**Implementation baseline:** `9b7b69d` (`docs: add iOS account session design`)

**Date:** 2026-07-19

**Status:** planning only; this document does not authorize product-code changes until implementation begins.

## Global Constraints

- The approved design is authoritative. If an implementation detail below conflicts with it, preserve the design and amend this plan before coding.
- Persist only the JWT token record. Do not persist email, username, profile, Credits history, notices, password material, Apple identity tokens, or placeholder values.
- Use the existing `UserCore` and `AppAuthSessionCoordinator` Modules. Do not add an `AccountSession`, account repository, generic request state machine, generic poller, or third-party dependency.
- A placeholder is presentation only. It must never create a `UserSessionIdentity`, select an account-owned directory, or admit recording/import/analysis work.
- All account publications are checked against the captured session generation and, after `/users/me`, the captured user ID.
- Keep Login's layout unchanged. The initial choice page owns `Continue with Apple`; Sign Up owns no Apple control.
- Authentication, profile-refresh, admission, and Credits-history failures use the existing bottom `MavioToast`; Credits Notices use the new top in-app Banner. Never expose `BackendError.msg`, raw `detail`, retained response bodies, JWTs, hashes, or Apple tokens.
- `UserNotifications`, notification permissions, local notifications, APNs, `BGTaskScheduler`, and background polling remain absent.
- Request-code, sign-in, reset-password, delete-account, and mark-read calls remain user/lifecycle driven with no added automatic transport retry.
- Preserve unrelated user changes in the worktree. New Swift files are included through the project's filesystem-synchronized groups; edit `project.pbxproj` only for the Apple entitlement build setting/capability.
- Every production task follows RED, GREEN, and an explicit refactor/no-refactor decision. Commit only the paths listed for that task.

## File Map

### Create

- `Mavio/Domain/AccountCredentialStore.swift` — credential-store Interface plus Keychain and in-memory Adapters.
- `Mavio/Domain/CurrentUserSnapshot.swift` — real in-memory user value and placeholder/display projection.
- `Mavio/App/AuthenticationFlowModel.swift` — auth navigation, form values, resend deadlines, task identity, and request admission.
- `Mavio/App/AuthenticationSupport.swift` — minimal validation, SHA-256, stable error copy, and narrow live-network closure Adapter.
- `Mavio/App/VerificationCodeView.swift` — six-box one-time-code control and registration verification page.
- `Mavio/App/ResetPasswordView.swift` — code/new-password/confirmation reset page.
- `Mavio/App/AppleAuthorizationAdapter.swift` — AuthenticationServices Adapter behind the existing custom button.
- `Mavio/Features/Credits/CreditsNoticeCoordinator.swift` — account-scoped foreground poll lifecycle and acknowledgement state.
- `Mavio/Features/Credits/CreditsNoticeBanner.swift` — top safe-area overlay presentation.
- `Mavio/App/AccountCleanupJournal.swift` — opaque partial-cleanup markers and launch retry.
- `Mavio/Mavio.entitlements` — Sign in with Apple entitlement only.
- `Mavio/Assets.xcassets/avatar_default.imageset/Contents.json` and its 1x/2x/3x PNGs — supplied default avatar.
- Focused tests: `AccountCredentialStoreTests.swift`, `UserCoreAccountStateTests.swift`, `AppSessionViewStateTests.swift`, `AuthenticationFlowModelTests.swift`, `AuthenticationViewTests.swift`, `CurrentUserPresentationTests.swift`, `AccountAdmissionTests.swift`, `CreditsNoticeCoordinatorTests.swift`, `CreditsNoticeBannerTests.swift`, and `AccountLifecycleTests.swift` under `MavioTests/`.

### Modify

- `Mavio/Domain/UserCore.swift`
- `Mavio/Networking/AppAuthSessionCoordinator.swift`
- `Mavio/Networking/NetworkClient.swift`
- `Mavio/App/AppSessionViewState.swift`
- `Mavio/App/ContentView.swift`
- `Mavio/App/MavioApp.swift`
- `Mavio/App/LoginRegistrationView.swift`
- `Mavio/App/LoginView.swift`
- `Mavio/App/SignUpView.swift`
- `Mavio/App/ForgotPasswordView.swift`
- `Mavio/App/SignUpSuccessView.swift`
- `Mavio/App/HomeView.swift`
- `Mavio/App/MainTabView.swift`
- `Mavio/Design/MavioUI.swift`
- `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- `Mavio/Features/Recording/RecordingFlow.swift`
- `Mavio/Features/Clips/ClipsView.swift`
- `Mavio/Features/Credits/CreditsDataSource.swift`
- `Mavio/Features/Credits/CreditsFeatureModel.swift`
- `Mavio/Features/Credits/CreditsModels.swift`
- `Mavio/Features/Credits/CreditsView.swift`
- `MavioTests/NetworkWiringTests.swift`
- `MavioTests/AnalysisSessionCoordinatorTests.swift`
- `MavioTests/AnalysisSessionStoreTests.swift`
- `MavioTests/CreditsFeatureModelTests.swift`
- `MavioTests/CreditsPaginationTests.swift`
- `MavioTests/CreditsViewTests.swift`
- `MavioTests/MavioUITests.swift`
- `MavioTests/RecordingIntegrationTests.swift`
- `Mavio.xcodeproj/project.pbxproj`

### Delete

- `Mavio/Features/Analysis/DebugUserBootstrap.swift`
- `MavioTests/DebugUserBootstrapTests.swift`

## Canonical Test Command

Use this shape for app tests, replacing the class after `MavioTests/`:

```bash
xcodebuild test -quiet \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/<TestClass>
```

## Task 1: Put Durable JWT State Behind `UserCore`

**Files:**

- Create: `Mavio/Domain/AccountCredentialStore.swift`
- Create: `MavioTests/AccountCredentialStoreTests.swift`
- Create: `MavioTests/UserCoreAccountStateTests.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

**Interface:**

```swift
protocol AccountCredentialStore: Sendable {
    func load() throws -> Token?
    func save(_ token: Token) throws
    func delete() throws
}
```

`UserCore.shared` uses `KeychainAccountCredentialStore`; isolated `UserCore()` tests use an injected `InMemoryAccountCredentialStore`. The Keychain Adapter stores one generic-password item under a fixed service/account, with no synchronization or access group and with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.

Keep two generations distinct:

- the existing token/store generation may change on JWT refresh and remains private to auth commit fencing;
- a stable account-lifecycle generation changes only on credential restore/new login replacement/logout/successful deletion/terminal invalidation and fences `/me`, snapshot, notice, admission, and deletion work. `UserSessionIdentity.generation` carries this stable value; the token/store generation never escapes into account-owned UI or work. A token refresh inside one account lifecycle must not stale those operations.

- [ ] **Step 1: Write credential and ordering RED tests.** Cover Keychain add/read/update/delete, `errSecItemNotFound`, device-only accessibility, synchronizable false, no access group, save-before-memory-publication, failed login save publishing no token, stale login commit after logout/new login writing nothing, credential deletion during terminal retirement, and refresh save failure retaining the prior memory and Keychain token without invoking terminal refresh cleanup. Inject a raw `SecItemDelete` failure and prove the Adapter makes the one existing item non-restorable through a same-item overwrite/invalidation fallback before retirement completes. Use a unique Keychain service per test and remove it in teardown.

- [ ] **Step 2: Run the focused tests and confirm RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AccountCredentialStoreTests \
  -only-testing:MavioTests/UserCoreAccountStateTests \
  -only-testing:MavioTests/NetworkWiringTests
```

Expected RED: no credential-store Interface exists and token mutation is memory-only.

- [ ] **Step 3: Implement the credential seam and deepen `UserCore`.**

  - Encode/decode only `Token(token:expiresAt:)`; never log its contents.
  - Implement Keychain replacement with `SecItemUpdate` for an existing item, falling back to `SecItemAdd` only for not-found. A failed update must leave the old item intact.
  - Treat deleting a missing item as success. On retirement, require the single item to be either removed or overwritten into a canonical non-restorable state before memory/UI retirement completes; a raw delete failure must not leave the old JWT decodable on next restore. Keep this fallback inside the same item—do not add UserDefaults, a second Keychain marker, or another persistence seam. If Security rejects both removal and same-item invalidation, surface an integrity failure rather than claiming successful durable retirement; this exceptional platform fault must be documented because the approved single-item persistence contract leaves no third recovery store.
  - Make restore, login commit, refresh replacement, logout/terminal deletion, and memory publication actor-isolated `UserCore` operations. Once the actor validates generation/authorization, the synchronous store call and matching memory change must not suspend.
  - Save before publishing a login or refresh token. On login save failure return commit failure without publishing. On refresh save failure throw a distinct non-`NetworkError` credential-storage error while preserving the old token and generation; the existing commit-stage classifier must propagate it to the initiating request without invoking terminal refresh cleanup.
  - Delete the credential before completing logout, successful deletion, or terminal-invalid memory retirement; clear snapshot/user state in the same actor turn.
  - Extend the existing session-change notification with a nonsecret reason (`logout`, `deletion`, `terminalInvalidation`, `superseded`) so the UI can keep manual logout silent. Do not publish tokens in notifications.
  - Pass `.superseded` when `beginAuthSessionCommit()` retires an old session, `.logout` from `retireSessionForSignOut()`, `.deletion` from successful account deletion, and `.terminalInvalidation` only from confirmed terminal refresh handling.
  - Add the stable account-lifecycle generation beside the existing token/store generation. Never increment it for proactive/reactive JWT replacement; do increment it for restore/new-login admission and every terminal session boundary.
  - Keep the existing generation/epoch authorization seam in `AppAuthSessionCoordinator`; do not add another lock or session owner. Adapt its login and refresh commit paths to the throwing store operation and finish/revoke the exact pending authorization on storage failure.
  - Add a narrow `MavioAPIClient.sendUncommittedSessionRevoke(jwt:)` helper that constructs a one-use `RetiredSessionAuthorization` and calls the existing captured-token, no-refresh sign-out path. This is used only after a remote login succeeded but durable local commit failed.

- [ ] **Step 4: Run GREEN and the existing coordinator regression slice.** All focused tests above must pass, including the existing cancellation/admission tests in `NetworkWiringTests`.

- [ ] **Step 5: Refactor decision.** Keep only the three-method store Interface and the two approved Adapters. Do not extract a Keychain framework or a generalized secure-storage abstraction.

- [ ] **Step 6: Commit.**

```bash
git add Mavio/Domain/AccountCredentialStore.swift Mavio/Domain/UserCore.swift \
  Mavio/Networking/AppAuthSessionCoordinator.swift Mavio/Networking/NetworkClient.swift \
  MavioTests/AccountCredentialStoreTests.swift MavioTests/UserCoreAccountStateTests.swift \
  MavioTests/NetworkWiringTests.swift
git commit -m "feat: persist account session token securely"
```

## Task 2: Restore Optimistically and Publish One Current-User Snapshot

**Files:**

- Create: `Mavio/Domain/CurrentUserSnapshot.swift`
- Create: `MavioTests/AppSessionViewStateTests.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Delete: `Mavio/Features/Analysis/DebugUserBootstrap.swift`
- Delete: `MavioTests/DebugUserBootstrapTests.swift`

**Interface and ownership:**

- `UserCore` stores `CurrentUserSnapshot?` and derives `UserSessionIdentity` only from a real snapshot/user ID.
- `AppSessionViewState` exposes a placeholder display projection, one shared `/users/me` flight, the rendered auth/main route, and app-level Toast state. It never owns another JWT or an independently mutable balance.
- A `/me` result publishes with the captured generation. A later failure cannot replace a real snapshot with placeholder values.

- [ ] **Step 1: Write bootstrap/snapshot RED tests.** Cover no-token auth launch; restored-token immediate main route before `/me`; exact placeholder values; successful real snapshot publication; stale response discard; concurrent refresh callers sharing one request; an intervening JWT refresh preserving the stable account-lifecycle generation and allowing the valid `/me` result to publish; transient failure retaining JWT/real snapshot and showing `Unable to refresh profile`; terminal invalidation returning to auth with `Your session has expired. Please log in again.`; and manual/superseded retirement producing no expiry Toast. With an injected sleeper, also prove a Toast clears after the existing two-second visible interval, a newer Toast replaces/cancels the old one, and terminal/account exit clears pending Toast work.

- [ ] **Step 2: Add a regression test proving placeholder has no identity.** Assert that restored JWT plus unresolved `/me` returns `nil` from `currentIdentity()` and cannot make `AnalysisSessionCoordinator.reload()` select any user directory.

- [ ] **Step 3: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AppSessionViewStateTests \
  -only-testing:MavioTests/UserCoreAccountStateTests \
  -only-testing:MavioTests/NetworkWiringTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests
```

- [ ] **Step 4: Implement optimistic bootstrap.**

  - Add `CurrentUserSnapshot.init(_ view: UserView)` with ID, username, email, avatar URL, Apple/password flags, credit balance, and invite code.
  - Add a separate `CurrentUserPresentation.placeholder` with the supplied-avatar asset name, `@Volosophy`, blank invite code, zero balance, and zero local metrics. It contains no user ID.
  - On launch, await only credential load. Missing token selects auth. A restored token selects main immediately and starts one background `NetworkClient.send(MavioUserAPI.me())` flight.
  - Let all callers join the same generation-bound refresh task. On success publish through `UserCore`; on transient error preserve state and apply caller-appropriate feedback; let the existing terminal refresh handling drive terminal invalidation.
  - Replace `ContentView`'s independent debug/app-phase decision with the Adapter's route plus explicit auth-flow completion. Registration success may remain on `SignUpSuccessView` even though a token is committed; relaunch with that token enters main.
  - Host one app-level `MavioToastOverlay` in `ContentView`; route warning/success copy through `AppSessionViewState` and preserve the existing recording Toast host.
  - Give the app-level Toast a cancellable presentation task: fade in, remain visible for the existing two-second convention, then clear/fade out. A newer Toast cancels/replaces the old task; logout, deletion, and terminal invalidation clear it. Inject the sleeper/clock in `AppSessionViewStateTests`.
  - Remove `MAVIO_DEBUG_SHOW_MAIN`, `MainTabDebugStartup`, the implicit `mavio-debug-user`, and their test. Explicit recording-guide UI fixtures remain allowed because they do not manufacture account identity.
  - Preserve the existing internal `User`/`update(user:)` fixture Interface for the large legacy test suite during this slice, but remove every production caller that treats it as an independent authority. Production `currentUser()` is derived from the real snapshot; placeholder never populates it. A later cleanup may migrate test fixtures separately.

- [ ] **Step 5: Run GREEN and verify the deleted fallback is gone.**

```bash
rg -n 'mavio-debug-user|MAVIO_DEBUG_USER_ID|MAVIO_DEBUG_SHOW_MAIN|DebugUserBootstrap' Mavio MavioTests
```

Expected: no matches.

- [ ] **Step 6: Refactor decision.** Keep refresh single-flight inside `AppSessionViewState` as the UI/network orchestration seam while `UserCore` remains state authority. Do not add a current-user repository.

- [ ] **Step 7: Commit.**

```bash
git add Mavio/Domain/CurrentUserSnapshot.swift Mavio/Domain/UserCore.swift \
  Mavio/App/AppSessionViewState.swift Mavio/App/ContentView.swift Mavio/App/MainTabView.swift \
  Mavio/Features/Analysis/DebugUserBootstrap.swift MavioTests/DebugUserBootstrapTests.swift \
  MavioTests/AppSessionViewStateTests.swift MavioTests/UserCoreAccountStateTests.swift \
  MavioTests/NetworkWiringTests.swift MavioTests/AnalysisSessionCoordinatorTests.swift
git commit -m "feat: restore authenticated account state optimistically"
```

## Task 3: Wire Shared Authentication Behavior and Email Login

**Files:**

- Create: `Mavio/App/AuthenticationFlowModel.swift`
- Create: `Mavio/App/AuthenticationSupport.swift`
- Create: `MavioTests/AuthenticationFlowModelTests.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/LoginRegistrationView.swift`
- Modify: `Mavio/App/LoginView.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`

**Narrow Adapter:** Use a closure-backed `AuthenticationNetworkAdapter` value for `beginAuthSessionCommit`, `signIn`, `requestCode`, `resetPassword`, durable JWT commit, and uncommitted-session revoke. Production closures call existing MavioNetwork endpoints; tests inject deterministic closures. Do not define a one-implementation protocol.

```swift
let beginAuthSessionCommit: @Sendable () async throws -> UInt64
```

Production uses the throwing admission facade so credential-retirement integrity failures remain distinguishable from cancellation. Keep reserved generation `0` as the nonthrowing cancellation value for injected tests and legacy callers; tests inject this closure to verify admission-before-request ordering.

- [ ] **Step 1: Write auth-support RED tests.** Cover required/email validation only, lowercase 64-character SHA-256 output, no hashing before submit, stable mapping of the backend codes/statuses actually exercised by the contract, offline copy, 429 detail parsing, and the exact unknown fallback `Something went wrong. Please try again.`. Assert no result uses backend `msg` or raw `detail` as user-visible text.

- [ ] **Step 2: Write email-login RED tests.** Cover one admitted submit, second tap ignored while pending, `.emailPassword` payload with just-in-time hash, page disappearance cancellation, stale task/generation completion ignored, remote success plus durable commit entering main, remote success plus failed durable commit remaining in auth and invoking one best-effort revoke, and request failure showing one warning Toast.

- [ ] **Step 3: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests \
  -only-testing:MavioTests/AppSessionViewStateTests
```

- [ ] **Step 4: Implement the enclosing auth flow and Login binding.**

  - Own navigation path, Login/Sign Up/Forgot form values, deadlines, and page task IDs in one `@MainActor` `AuthenticationFlowModel` created at the auth root.
  - Store plaintext passwords only in transient SwiftUI/model memory. Hash with CryptoKit immediately before building `AuthPayload`; never persist or log plaintext/hash.
  - Apply minimal local validation and route all validation/request failures to the warning Toast. Add no inline error label.
  - Disable only the active submit action while its task is in flight. Cancel it when its page leaves and require matching task ID plus session generation before any completion mutates route or Toast.
  - Bind the existing Login fields/button to the model without changing its geometry, button layout, or adding Apple UI.
  - Begin the existing coordinator login admission before the auth request, then commit the returned JWT. Enter main and start background `/me` only after commit returns true.
  - If the request succeeded but commit failed, invoke the captured-JWT no-refresh revoke helper best-effort, remain on Login, and show a warning Toast. A stale/cancelled page does not show feedback.
  - Clear Login plaintext password immediately after successful durable commit and whenever the auth flow is reset; do not retain it behind the main UI.

- [ ] **Step 5: Run GREEN and inspect password secrecy.**

```bash
rg -n 'print\(|debugPrint\(|Logger|os_log' Mavio/App/AuthenticationFlowModel.swift Mavio/App/AuthenticationSupport.swift
```

Expected: no credential-bearing log path.

- [ ] **Step 6: Refactor decision.** Keep one model and one narrow closure Adapter; do not split each form into a separate coordinator.

- [ ] **Step 7: Commit.**

```bash
git add Mavio/App/AuthenticationFlowModel.swift Mavio/App/AuthenticationSupport.swift \
  Mavio/App/ContentView.swift Mavio/App/LoginRegistrationView.swift Mavio/App/LoginView.swift \
  Mavio/App/AppSessionViewState.swift MavioTests/AuthenticationFlowModelTests.swift \
  MavioTests/AppSessionViewStateTests.swift
git commit -m "feat: connect email login to account session"
```

## Task 4: Add Email Registration Verification

**Files:**

- Create: `Mavio/App/VerificationCodeView.swift`
- Create: `MavioTests/AuthenticationViewTests.swift`
- Modify: `Mavio/App/AuthenticationFlowModel.swift`
- Modify: `Mavio/App/AuthenticationSupport.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/SignUpView.swift`
- Modify: `Mavio/App/SignUpSuccessView.swift`
- Modify: `MavioTests/AuthenticationFlowModelTests.swift`
- Modify: `MavioTests/AppSessionViewStateTests.swift`
- Modify: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Write registration RED tests.** Cover minimal Username/Email/Password validation; `requestCode(..., .register)`; deadline set to `now + 60s` only after a successful initial send/resend; failed send and 429 leaving the prior deadline unchanged; backend wait detail appearing only in mapped Toast copy; email change clearing code/deadline; state surviving back navigation/background; six-digit filtering/paste; no auto-submit on digit six; explicit submit using `.emailRegister`; duplicate/cancel/stale suppression; durable commit before success; background `/me` beginning while `SignUpSuccessView` remains visible; and remote registration success plus failed durable commit publishing no token, staying in the verification/auth flow, invoking one best-effort captured-JWT revoke, and showing a warning Toast.

- [ ] **Step 2: Write view-contract RED tests.** Assert six visual boxes, numeric keyboard, `.oneTimeCode`, focus progression/backspace, full-code paste, accessible combined label, an explicit submit button, and no Apple button/source reference in `SignUpView`.

- [ ] **Step 3: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests \
  -only-testing:MavioTests/AuthenticationViewTests
```

- [ ] **Step 4: Implement registration.**

  - Change `Create account` to request the Register code and push a dedicated verification route on success.
  - Implement one hidden/autofill-capable text field driving six presentation boxes. Normalize to ASCII digits and at most six characters; support paste and focus advance without sending a request.
  - Render countdown from an absolute injected `Date` deadline, not a decrementing counter. Background time therefore elapses naturally.
  - A failed send does not create or extend a lockout. For 429, decode only a known numeric wait field from `BackendError.detail` when available and include it in stable copy; otherwise use try-later copy. Do not set a new deadline and do not auto-retry.
  - On explicit submit, begin the auth-session admission, hash the password just in time, send username/email/code/hash, then durably commit. Push the existing success view and trigger shared `/me`; do not jump directly to main. If durable commit fails, reuse Login's captured-JWT revoke path, remain on verification/auth, and show warning feedback without publishing a token.
  - Clear the registration plaintext password immediately after either successful durable commit or final flow cancellation/reset; never retain it behind the success page or after entering main.
  - Remove the `or` separator and existing custom Apple control from Sign Up. Keep the existing referral modal visually present but do not wire invite redemption in this scope.

- [ ] **Step 5: Run GREEN.** Also manually resize the verification view with Dynamic Type in a simulator preview and confirm the explicit button remains reachable.

- [ ] **Step 6: Refactor decision.** Reuse the six-box input for reset-password in Task 5, but keep Register-specific routing/deadline state in the auth model.

- [ ] **Step 7: Commit.**

```bash
git add Mavio/App/VerificationCodeView.swift Mavio/App/AuthenticationFlowModel.swift \
  Mavio/App/SignUpView.swift Mavio/App/SignUpSuccessView.swift \
  MavioTests/AuthenticationFlowModelTests.swift MavioTests/AuthenticationViewTests.swift
git commit -m "feat: add verified email registration flow"
```

## Task 5: Complete Forgot and Reset Password

**Files:**

- Create: `Mavio/App/ResetPasswordView.swift`
- Modify: `Mavio/App/AuthenticationFlowModel.swift`
- Modify: `Mavio/App/AuthenticationSupport.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/ForgotPasswordView.swift`
- Modify: `Mavio/App/VerificationCodeView.swift`
- Modify: `MavioTests/AuthenticationFlowModelTests.swift`
- Modify: `MavioTests/AuthenticationViewTests.swift`

- [ ] **Step 1: Write reset-flow RED tests.** Cover the first page retaining button copy `Send Reset Link`; `requestCode(..., .resetPassword)`; the same absolute resend/email-change rules as registration; code/new-password/confirmation validation; explicit reset submit; just-in-time lowercase SHA-256; duplicate/cancel/stale suppression; reset success returning to Login with email prefilled and password blank; exact success-style Toast presentation; and no auth begin/commit call.

- [ ] **Step 2: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests \
  -only-testing:MavioTests/AuthenticationViewTests
```

- [ ] **Step 3: Implement the reset route.** Reuse the six-box input presentation, add New Password and Confirm Password fields, send `MavioUserAPI.resetPassword`, and return to Login only after success. Prefill the normalized email, clear all reset password/code fields immediately, cancel and clear them when the reset flow is abandoned, and use the existing success Toast style. Do not auto-login.

- [ ] **Step 4: Run GREEN.** Verify validation and network failures still have no inline labels and use the warning exclamation Toast.

- [ ] **Step 5: Refactor decision.** Share digit normalization and deadline calculation, not entire Register/Reset screen state machines.

- [ ] **Step 6: Commit.**

```bash
git add Mavio/App/ResetPasswordView.swift Mavio/App/AuthenticationFlowModel.swift \
  Mavio/App/AuthenticationSupport.swift Mavio/App/ContentView.swift \
  Mavio/App/ForgotPasswordView.swift Mavio/App/VerificationCodeView.swift \
  MavioTests/AuthenticationFlowModelTests.swift MavioTests/AuthenticationViewTests.swift
git commit -m "feat: add verification-based password reset"
```

## Task 6: Move the Custom Apple Flow to the Initial Choice Page

**Files:**

- Create: `Mavio/App/AppleAuthorizationAdapter.swift`
- Create: `Mavio/Mavio.entitlements`
- Modify: `Mavio/App/AuthenticationFlowModel.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/LoginRegistrationView.swift`
- Modify: `Mavio/App/AuthenticationSupport.swift`
- Modify: `MavioTests/AuthenticationFlowModelTests.swift`
- Modify: `MavioTests/AuthenticationViewTests.swift`
- Modify: `MavioTests/MavioUITests.swift`
- Modify: `Mavio.xcodeproj/project.pbxproj`

**Platform seam:** `AppleAuthorizationAdapter` owns `ASAuthorizationController`, its delegate, presentation anchor, one checked continuation, and cancellation cleanup. The SwiftUI Interface remains the current custom Apple visual; do not instantiate `ASAuthorizationAppleIDButton`.

- [ ] **Step 1: Write Apple-flow RED tests with an injected authorizer closure.** Cover existing-user JWT commit/main entry; `UsernameRequired`; and Apple-context `MissingRequiredSignUpItem` with Username, FirstName/Email, missing, or unavailable/truncated detail, all treated as the equivalent new-user/signup-required result. Also cover user cancellation with no Toast; missing/invalid identity-token data as a mapped warning; backend failure; duplicate tap suppression; stale page completion; and identity-token lifetime ending after the request payload is built.

- [ ] **Step 2: Write initial-page layout RED tests.** Assert the semantic order `Sign up`, `Log in`, `or`, `Continue with Apple`; custom `logo_apple` use; no system Apple button; no Apple control on Login or Sign Up; and no change to Login/forgot spacing metrics.

- [ ] **Step 3: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests \
  -only-testing:MavioTests/AuthenticationViewTests \
  -only-testing:MavioTests/MavioUITests
```

- [ ] **Step 4: Implement the AuthenticationServices Adapter.** Request `.fullName` and `.email` only if needed by the platform flow, convert `identityToken` data to UTF-8 for the immediate `.apple(identityToken:username:nil)` request, resume exactly once, and map `ASAuthorizationError.canceled` to silent cancellation. Do not retain the token or Apple credential after completion.

- [ ] **Step 5: Implement the approved Apple result behavior.** Existing users use the same durable commit/main path as email Login. For any decoded backend error, show its trimmed nonblank `msg`; the backend owns whether that field is safe for display. When `msg` is absent or blank, map `UsernameRequired`, `MissingRequiredSignUpItem` regardless of optional detail shape, and any other backend code explicitly documented by the current contract as signup-required to `This Apple account isn’t registered. Please sign up with email.` and remain on the initial page. Never display backend `detail` or retained response bytes. A durable-commit failure revokes the returned session best-effort and remains in auth.

- [ ] **Step 6: Add only the required capability.** Create `Mavio/Mavio.entitlements` with `com.apple.developer.applesignin = [Default]`; set `CODE_SIGN_ENTITLEMENTS = Mavio/Mavio.entitlements` for Debug and Release and add the Sign in with Apple target capability metadata. Do not add notification/background entitlements or permission descriptions.

- [ ] **Step 7: Run GREEN and compile both configurations.**

```bash
xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio \
  -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio \
  -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 8: Refactor decision.** Keep AuthenticationServices lifecycle details inside the Adapter; do not make the whole auth model an authorization delegate.

- [ ] **Step 9: Commit.**

```bash
git add Mavio/App/AppleAuthorizationAdapter.swift Mavio/Mavio.entitlements \
  Mavio/App/AuthenticationFlowModel.swift Mavio/App/AuthenticationSupport.swift \
  Mavio/App/ContentView.swift Mavio/App/LoginRegistrationView.swift \
  MavioTests/AuthenticationFlowModelTests.swift \
  MavioTests/AuthenticationViewTests.swift MavioTests/MavioUITests.swift \
  Mavio.xcodeproj/project.pbxproj
git commit -m "feat: add combined Apple account entry"
```

## Task 7: Project Real Account State into Home/Profile and Gate Owned Work

**Files:**

- Create: `Mavio/Assets.xcassets/avatar_default.imageset/Contents.json`
- Create: `Mavio/Assets.xcassets/avatar_default.imageset/avatar_default.png`
- Create: `Mavio/Assets.xcassets/avatar_default.imageset/avatar_default@2x.png`
- Create: `Mavio/Assets.xcassets/avatar_default.imageset/avatar_default@3x.png`
- Create: `MavioTests/CurrentUserPresentationTests.swift`
- Create: `MavioTests/AccountAdmissionTests.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/App/HomeView.swift`
- Modify: `Mavio/Domain/CurrentUserSnapshot.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `Mavio/Features/Recording/RecordingFlow.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`
- Modify: `MavioTests/AppSessionViewStateTests.swift`
- Modify: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Import the exact supplied avatar slices.** Copy, without resampling, the 48/96/144 pixel PNGs from `/Users/leoqin/Downloads/Component 21_slices/Component 21.png`, `Component 21@2x.png`, and `Component 21@3x.png` into one `avatar_default.imageset`; add a standard universal 1x/2x/3x `Contents.json` and `MavioUI.Assets.avatarDefault`.

- [ ] **Step 2: Write presentation RED tests.** Cover exact placeholder avatar, `@Volosophy`, blank invite, and all zeros; server snapshot replacement; exactly one leading `@` for both `alice` and `@alice`; server avatar preference and default fallback; Beta Member static copy; blank invite retaining its card but hiding Copy; real invite copy value; Home/Profile/Credits reading the same balance projection; and local stats derived only when a real identity exists.

- [ ] **Step 3: Define and test local-stat math.** Sessions is the current identity's loaded-session count, Clips is the sum of each session's real `clips.count`, and Review saved is the sum of `originalDuration.cmTime.seconds * reviewReductionFraction`, formatted compactly in hours with one decimal only when needed. Placeholder and no-identity always return zero values.

- [ ] **Step 4: Write admission RED tests.** Concurrent blocked Upload/Record/local-content requests must share one `/me`; success resumes each still-valid originating action once; navigation/tab change or cancellation suppresses continuation; a current-generation transient failure shows exactly `Still loading your account. Please try again.`; terminal invalidation instead uses only the session-expired route/Toast; and no placeholder path calls a store create/open/mutate function. Include Session-row entry and any debug/deep-link route so identity loss between rendering and navigation cannot open account-owned content.

- [ ] **Step 5: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/CurrentUserPresentationTests \
  -only-testing:MavioTests/AccountAdmissionTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/MavioUITests
```

- [ ] **Step 6: Implement read-only account projection.**

  - Pass the shared `AppSessionViewState` into `MainTabView`, Home, Profile, and later Credits rather than constructing local account state.
  - Replace Home's static `82` and Profile's static username/stats/`8512`/`K27P2M` with the shared projection and local metrics.
  - Render avatar with `AsyncImage`; absent URL, malformed URL, loading failure, and decode failure all resolve to `avatar_default`.
  - Normalize username display by trimming leading `@` characters and prepending exactly one. Leave invite blank in placeholder and hide only Copy; use `UIPasteboard` only for a nonempty current-user invite.
  - Do not add avatar tap/upload, profile editing, invite redemption, email/password settings, or session management UI.
  - Remove `RecordingFlow` and `MainTabView` production checks of the legacy `currentUser()` Interface; real `currentIdentity()` is the only account-work identity source.

- [ ] **Step 7: Implement identity admission at existing action entry points.** Change Home Upload to an injected callback like Record. Before Upload/Record/recording tips, Session-row navigation, or any direct/deep-link analysis/clips route, require the real identity; when it is missing, call the shared `/me` flight, capture a small action token tied to the current tab/route, and continue automatically only if that token remains current. Existing analysis/store generation checks remain the deeper guard.

- [ ] **Step 8: Reload local account data only after real identity publication.** Remove any reload on placeholder entry; observe identity generation in `MainTabView`, clear published account state on loss, and call `AnalysisSessionCoordinator.reload()` on a new real identity. Keep all store reads keyed by that identity.

- [ ] **Step 9: Run GREEN and verify source constants.**

```bash
sips -g pixelWidth -g pixelHeight \
  Mavio/Assets.xcassets/avatar_default.imageset/avatar_default.png \
  Mavio/Assets.xcassets/avatar_default.imageset/avatar_default@2x.png \
  Mavio/Assets.xcassets/avatar_default.imageset/avatar_default@3x.png
rg -n 'creditCount = "82"|sessionsValue = "18"|clipsValue = "642"|reviewValue = "11\.6h"|inviteCode = "K27P2M"' Mavio/App
```

Expected dimensions: 48x48, 96x96, 144x144. Expected static-account-value matches: none.

- [ ] **Step 10: Refactor decision.** Keep formatting as pure projection helpers next to `CurrentUserSnapshot`; do not create a profile repository or metrics persistence layer.

- [ ] **Step 11: Commit.**

```bash
git add Mavio/Assets.xcassets/avatar_default.imageset Mavio/Design/MavioUI.swift \
  Mavio/App/AppSessionViewState.swift Mavio/App/ContentView.swift \
  Mavio/App/MainTabView.swift Mavio/App/HomeView.swift Mavio/Domain/CurrentUserSnapshot.swift \
  Mavio/Features/Analysis/AnalysisSessionCoordinator.swift Mavio/Features/Recording/RecordingFlow.swift \
  MavioTests/CurrentUserPresentationTests.swift MavioTests/AccountAdmissionTests.swift \
  MavioTests/AnalysisSessionCoordinatorTests.swift MavioTests/AppSessionViewStateTests.swift \
  MavioTests/MavioUITests.swift
git commit -m "feat: show real account profile state"
```

## Task 8: Replace Mock Runtime Credits with Real Independent Loads

**Files:**

- Modify: `Mavio/Features/Credits/CreditsDataSource.swift`
- Modify: `Mavio/Features/Credits/CreditsFeatureModel.swift`
- Modify: `Mavio/Features/Credits/CreditsModels.swift`
- Modify: `Mavio/Features/Credits/CreditsView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `MavioTests/CreditsFeatureModelTests.swift`
- Modify: `MavioTests/CreditsPaginationTests.swift`
- Modify: `MavioTests/CreditsViewTests.swift`

**Interface change:**

```swift
protocol CreditsDataSource: Sendable {
    func fetchHistory(last: String?, limit: Int) async throws
        -> [CreditsHistoryRecord]
}
```

`CreditsHistoryRecord.id` and all pagination cursors become `String`. `MavioCreditsDataSource` maps `CreditChangeView`; `CreditsDesignMockDataSource` remains preview/test-only. Balance is removed from this seam and always comes from `CurrentUserSnapshot.creditBalance`.

- [ ] **Step 1: Rewrite Credits RED tests around the approved ownership.** Cover String IDs/cursors, limit 50, raw-final-record cursor, backend order, duplicate removal within/across pages while keeping the first visible row, fewer-than-50 exhaustion, full-page cursor-stall exhaustion, cancellation/stale publication suppression, and real DTO/date mapping.

- [ ] **Step 2: Add independent-load/failure RED tests.** On entry and pull refresh, `/me` and first history must begin in parallel and publish independently. Profile failure preserves balance and applies profile feedback; history failure preserves list and shows `Unable to load credit history.`. Pagination failure preserves rows/cursor, removes the spinner, shows `Unable to load more credit history.`, and makes `canLoadMore == false` until pull refresh/re-entry. True empty remains blank with no error/retry copy.

- [ ] **Step 3: Update the pagination view contract RED test.** Replace the historical assertion that Credits excludes refresh with an assertion that `CreditsView` installs `.refreshable` while `PaginatedScrollView` still renders only its loading spinner and no Retry/error footer.

- [ ] **Step 4: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  -only-testing:MavioTests/CreditsViewTests
```

- [ ] **Step 5: Implement the real Adapter and model lifecycle.**

  - Send `MavioUserAPI.listCredits(last:limit:)`; parse the backend timestamp with an ISO-8601 formatter that accepts fractional and nonfractional seconds; preserve raw String IDs.
  - Make first-page reload replace history only after success. Preserve prior records while refresh is in flight or fails.
  - Make `.failed(cursor:)` non-loadable. Only explicit first-page refresh/re-entry re-arms pagination; scrolling must never retry it.
  - Treat cancellation as silent, distinct from failure Toasts.
  - Keep the current date grouping and immutable benefit copy.

- [ ] **Step 6: Wire `CreditsView` to shared state.** Construct the production history Adapter, display `sessionState.currentUser.creditBalance`, start shared `/me` refresh and first history fetch concurrently, and repeat both via pull-to-refresh. Pass the global Toast callback into the model. Add no static loading-error, empty-error, or Retry UI.

- [ ] **Step 7: Run GREEN and verify forbidden Credits UI.**

```bash
rg -n 'Retry|Unable to load credit history|Unable to load more credit history' \
  Mavio/Features/Credits/CreditsView.swift Mavio/Design/PaginatedScrollView.swift
```

Expected: no visible static error or Retry control; Toast copy may exist only in the model/presentation callback path.

- [ ] **Step 8: Refactor decision.** Keep balance out of `CreditsDataSource`; do not restore atomic balance/history publication or add a Credits repository.

- [ ] **Step 9: Commit.**

```bash
git add Mavio/Features/Credits/CreditsDataSource.swift \
  Mavio/Features/Credits/CreditsFeatureModel.swift Mavio/Features/Credits/CreditsModels.swift \
  Mavio/Features/Credits/CreditsView.swift Mavio/App/MainTabView.swift \
  MavioTests/CreditsFeatureModelTests.swift MavioTests/CreditsPaginationTests.swift \
  MavioTests/CreditsViewTests.swift
git commit -m "feat: load real credit balance and history"
```

## Task 9: Poll and Present Credits Notices In-App

**Files:**

- Create: `Mavio/Features/Credits/CreditsNoticeCoordinator.swift`
- Create: `Mavio/Features/Credits/CreditsNoticeBanner.swift`
- Create: `MavioTests/CreditsNoticeCoordinatorTests.swift`
- Create: `MavioTests/CreditsNoticeBannerTests.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Modify: `MavioTests/AppSessionViewStateTests.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Module boundary:** A focused, account-scoped `CreditsNoticeCoordinator` owns the active timer, one fetch task, pending Banner, seen IDs, and pending read acknowledgements. Inject fetch/mark-read/refresh/sleep closures and a clock for deterministic tests. It is not a reusable poller.

- [ ] **Step 1: Write poll-lifecycle RED tests with a manual clock.** Cover immediate fetch after real identity; immediate fetch on active resume; a fresh 60-second deadline after that fetch; repeated 60-second foreground ticks; no timer before identity; pause/cancel in inactive/background; stop/clear on logout, deletion success, or invalidation; one shared fetch when immediate/timer triggers overlap; a JWT refresh during fetch not invalidating the stable account-lifecycle generation; a true account-lifecycle change discarding stale work; and silent fetch failure followed only by the next normal trigger.

- [ ] **Step 2: Write notice-state RED tests.** Cover same-session ID suppression, delayed presentation while recording/full-screen blocking sources are present, pending discard on account change, mark-read only after the Banner reports fully visible, silent mark failure retained for the next foreground acknowledgement attempt, no re-presentation after mark failure, and silent `/me` refresh after presentation.

- [ ] **Step 3: Write Banner RED tests.** Assert top overlay geometry uses safe-area inset without changing content size; server detail is at most two lines with truncation; entrance callback precedes acknowledgement; five-second visible lifetime; tap and upward-swipe dismissal; non-upward drag does not dismiss; accessibility announcement/label/dismiss action; and Dynamic Type does not exceed two lines.

- [ ] **Step 4: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/CreditsNoticeCoordinatorTests \
  -only-testing:MavioTests/CreditsNoticeBannerTests
```

- [ ] **Step 5: Implement the foreground-only lifecycle.**

  - Use `MavioUserAPI.creditNotice()` and `markCreditNoticeRead(id:)` through injected closures.
  - Start only with real `UserSessionIdentity` and active scene phase. On activation, run/join one immediate fetch, then schedule the next tick 60 seconds after that immediate fetch completes. Cancel the timer on any nonactive phase.
  - On each foreground activation, retry pending read acknowledgements for the same captured identity once, independently of the immediate notice fetch; failures remain pending and silent.
  - Keep fetch, seen IDs, pending acknowledgement IDs, and Banner values memory-only and reset them on session identity/generation change.
  - On fetch failure, cancellation, mark-read failure, or follow-up `/me` failure, show no Toast and schedule no retry loop.

- [ ] **Step 6: Implement and host the in-app Banner.** Place it in `ContentView` above main content at `safeAreaInsets.top` with an overlay/ZStack so layout does not shift. Animate entrance, report fully visible once, then start a five-second dismissal task. Expose tap and upward drag dismissal plus VoiceOver actions.

- [ ] **Step 7: Wire presentation blockers narrowly.** `MainTabView` reports `.recording` while `recordingFlow.isFullscreenPresented`; `ClipsView` reports `.clipsPlayback` while its full-screen playback request is present and clears that source on disappearance. Store blockers as a set so one source cannot incorrectly clear another. Present a pending notice when the set becomes empty and the captured identity remains current.

- [ ] **Step 8: Wire scene/account transitions.** `ContentView` forwards `scenePhase`; successful `/me` publication installs identity and triggers the immediate poll; manual logout/deletion/invalidation stops it. After full Banner entrance, attempt mark-read and silently invoke the shared `/me` refresh so all balance displays update.

- [ ] **Step 9: Run GREEN and negative dependency checks.**

```bash
rg -n 'UserNotifications|UNUserNotification|UNNotification|requestAuthorization|BGTaskScheduler' Mavio Mavio.xcodeproj
```

Expected: no matches.

- [ ] **Step 10: Refactor decision.** Keep notice polling and Banner presentation account-specific. Do not introduce notification permission, an app-wide message bus, or a general scheduler.

- [ ] **Step 11: Commit.**

```bash
git add Mavio/Features/Credits/CreditsNoticeCoordinator.swift \
  Mavio/Features/Credits/CreditsNoticeBanner.swift Mavio/App/AppSessionViewState.swift \
  Mavio/App/ContentView.swift Mavio/App/MainTabView.swift Mavio/Features/Clips/ClipsView.swift \
  MavioTests/CreditsNoticeCoordinatorTests.swift MavioTests/CreditsNoticeBannerTests.swift \
  MavioTests/AppSessionViewStateTests.swift MavioTests/MavioUITests.swift
git commit -m "feat: present foreground credit notices"
```

## Task 10: Make Logout Locally Authoritative and Silent

**Files:**

- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/AuthenticationFlowModel.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Credits/CreditsNoticeCoordinator.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Create/Modify: `MavioTests/AccountLifecycleTests.swift`
- Modify: `MavioTests/UserCoreAccountStateTests.swift`
- Modify: `MavioTests/AppSessionViewStateTests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`

- [ ] **Step 1: Write logout RED tests.** Cover atomic capture of the old token plus Keychain delete/generation retirement; no lookup of a token after retirement; exactly one captured-token/no-refresh sign-out attempt; immediate auth UI and notice/task stop independent of remote completion; remote timeout/offline/non-2xx remaining silent with no retry; auth form reset; old profile/snapshot clearing; and Sessions/Clips/thumbnails/drafts remaining on disk.

- [ ] **Step 2: Add race RED tests.** A request admitted before logout cannot publish after retirement; a new login cannot be overwritten or signed out by the old remote completion; repeated Logout tap admits once; and a terminal notification generated by manual logout does not show session-expired copy.

- [ ] **Step 3: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AccountLifecycleTests \
  -only-testing:MavioTests/NetworkWiringTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests
```

- [ ] **Step 4: Separate local retirement from best-effort transport.** Expose narrow app-facade operations that (a) await `retireSessionForSignOut()` and return its one-use authorization, then (b) send that authorization through `sendRetiredSessionSignOut`. Keep the existing public convenience if other callers/tests require it, but let UI orchestration route to auth immediately after (a) and run (b) best-effort without holding the UI transition.

- [ ] **Step 5: Implement logout orchestration.** Disable duplicate tap; freeze new account UI intents; pause/cancel recording/import/analysis and clear their published account state without deleting the store; atomically retire credentials/account memory; stop notices; reset auth flow; route auth; then consume the captured authorization exactly once. Swallow remote errors/cancellation and show no Toast.

- [ ] **Step 6: Run GREEN.** Confirm a subsequent login reloads only that real account's retained local directory.

- [ ] **Step 7: Refactor decision.** Keep `MainTabLogoutAction` as a thin UI orchestration helper or fold it into `AppSessionViewState`; do not create a generic lifecycle service. Choose the shallower option after tests are GREEN.

- [ ] **Step 8: Commit.**

```bash
git add Mavio/Networking/AppAuthSessionCoordinator.swift Mavio/Networking/NetworkClient.swift \
  Mavio/App/AppSessionViewState.swift Mavio/App/AuthenticationFlowModel.swift \
  Mavio/App/MainTabView.swift Mavio/Features/Analysis/AnalysisSessionCoordinator.swift \
  MavioTests/AccountLifecycleTests.swift MavioTests/NetworkWiringTests.swift \
  MavioTests/AnalysisSessionCoordinatorTests.swift
git commit -m "feat: make logout locally authoritative"
```

## Task 11: Add Generation-Bound Account Deletion and Cleanup Recovery

**Files:**

- Create: `Mavio/App/AccountCleanupJournal.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/App/AppSessionViewState.swift`
- Modify: `Mavio/App/MavioApp.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- Modify: `Mavio/Features/Recording/RecordingFlow.swift`
- Modify: `MavioTests/AccountLifecycleTests.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`
- Modify: `MavioTests/AnalysisSessionStoreTests.swift`
- Modify: `MavioTests/RecordingIntegrationTests.swift`
- Modify: `MavioTests/CreditsNoticeCoordinatorTests.swift`

**Admission record:** Capture the real `UserSessionIdentity`, stable account-lifecycle generation, and an opaque account-directory cleanup target before sending `DELETE /users/me`. Keep readable identity/snapshot/local presentation intact while the request is pending. Freeze only new account-owned mutations through a separate generation-bound write-admission Interface; failure can unfreeze only the same account lifecycle. A JWT refresh is not an account-lifecycle change and must not stale the deletion response.

- [ ] **Step 1: Write deletion admission/failure RED tests.** Cover confirmation required; duplicate confirmation disabled; no real identity means no request; freeze preserves current identity, Profile, Sessions, metrics, all reads, and already-admitted work while rejecting only new mutation admissions; offline/timeout/cancellation/non-2xx preserve credential/snapshot/disk data; current-lifecycle failure unfreezes, shows mapped warning Toast, and permits a later user retry; stale failure has no Toast and cannot unfreeze/mutate a newer account; and an intervening token refresh still lets the valid deletion outcome bind to the same account lifecycle.

- [ ] **Step 2: Write success/race RED tests.** Cover only 2xx as success; current success retiring credential/UI before local purge finishes; notice/recording/import/analysis stop; stale success never clearing a newer token/snapshot/UI; and, if the injected orchestration layer actually receives a 2xx after the request epoch was superseded, allowing only the already captured old target to be purged. Do not add an unfenced transport path merely to force delivery of a response the existing epoch lease normally cancels.

- [ ] **Step 3: Write cleanup-boundary RED tests.** `AnalysisSessionStore` must turn a captured user ID into a validated opaque 64-lowercase-hex directory target, delete only that directory (including sessions, source copies, clips, thumbnails, exports, drafts, checkpoints, staging/temp/cache files beneath it), leave a sentinel external/Photos URL and device settings untouched, and reject malformed/path-traversal targets. Add a coordinator/lifecycle assertion that deletion does not call the existing `guideStateClearing` UserDefaults hook; recording-guide/device preferences are retained.

- [ ] **Step 4: Write journal RED tests.** After server 2xx, the opaque target is durably recorded before the asynchronous purge starts; process termination at that boundary therefore leaves recoverable work. The journal contains only opaque targets—no JWT, email, username, avatar, invite code, raw user ID, or Apple token—coalesces duplicates, retries on next launch even when the user remains signed out, removes successful markers, and retains only failed markers. Inject journal-write failure and prove it cannot block credential/UI retirement after 2xx, cannot restore the session, and can target only the captured account during bounded fallback cleanup. Corrupt journal data fails closed without deleting a broad directory.

- [ ] **Step 5: Run RED.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AccountLifecycleTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/AnalysisSessionStoreTests \
  -only-testing:MavioTests/RecordingIntegrationTests
```

- [ ] **Step 6: Implement the write-admission freeze in `UserCore`.** Add generation-checked `beginAccountDeletion()`, `currentAccountWriteIdentity()` (or an equivalent narrow admission method), `cancelAccountDeletionIfCurrent(...)`, and `retireDeletedSessionIfCurrent(...)`. While frozen, `currentIdentity()` and snapshot reads remain unchanged; only callers trying to begin a new recording/import/analysis/clip mutation receive no write identity. Already-admitted work keeps its captured identity and normal generation guards until 2xx retirement invalidates it. Reload/Profile/local-metric reads continue using the readable identity. A newer account-lifecycle generation automatically supersedes the freeze; JWT refresh does not.

- [ ] **Step 7: Implement scoped cleanup targets and journal.** Reuse the store's existing SHA-256 user-directory naming. Expose only a validated opaque target, never a raw path or user ID in the journal. The delete operation joins the target beneath the fixed `AnalysisSessions` root after validation and never calls Photos APIs or removes external media URLs.

- [ ] **Step 8: Implement delete UI/orchestration.** Add `Delete Account` below Logout with destructive confirmation. At admission capture identity/stable lifecycle generation/target, freeze new writes, and pause notice polling. Send `MavioUserAPI.deleteAccount()` once. On current failure unfreeze/resume and Toast; on stale failure do nothing. After 2xx, attempt to append the captured opaque target to the cleanup journal synchronously before any new suspension or purge task is launched. Regardless of journal I/O outcome, immediately retire the matching current session if still current and route auth without waiting for purge—the server-deleted account must never remain logged in. Purge only that captured target; remove its marker after full success. If marker append failed, still attempt the same bounded purge, retry the marker write if purge fails, and never widen the target or restore the session. If an injected stale 2xx reaches orchestration, this captured target remains the only permissible cleanup.

- [ ] **Step 9: Retry markers at app launch.** Invoke cleanup retry from `MavioApp`/the unconditional root startup path, not from `MainTabView` or an authenticated analysis coordinator. It must run even when the user remains signed out, stay silent, and not block optimistic auth/main presentation. Use an `AnalysisSessionStore` only as the scoped cleanup Adapter; do not load a current account.

- [ ] **Step 10: Run GREEN and inspect marker secrecy.**

```bash
rg -n 'token|jwt|email|username|avatar|invite|apple' Mavio/App/AccountCleanupJournal.swift
```

Expected: no persisted fields or payload keys containing those values; comments explaining exclusions are acceptable.

- [ ] **Step 11: Refactor decision.** Keep the cleanup journal as a small file-backed Adapter for opaque directory markers. Do not turn it into a general job queue.

- [ ] **Step 12: Commit.**

```bash
git add Mavio/App/AccountCleanupJournal.swift Mavio/Domain/UserCore.swift \
  Mavio/App/AppSessionViewState.swift Mavio/App/MavioApp.swift Mavio/App/MainTabView.swift \
  Mavio/Features/Analysis/AnalysisSessionCoordinator.swift \
  Mavio/Features/Analysis/AnalysisSessionStore.swift Mavio/Features/Recording/RecordingFlow.swift \
  MavioTests/AccountLifecycleTests.swift \
  MavioTests/AnalysisSessionCoordinatorTests.swift MavioTests/AnalysisSessionStoreTests.swift \
  MavioTests/RecordingIntegrationTests.swift
git commit -m "feat: delete accounts with scoped local cleanup"
```

## Task 12: Integrated Verification and Real-Device Acceptance

**Files:** No production changes are expected. If a verification failure requires code changes, return to the owning task, add a focused RED test, and commit the fix separately.

- [ ] **Step 1: Run all new account/auth/credits/lifecycle tests together.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/AccountCredentialStoreTests \
  -only-testing:MavioTests/UserCoreAccountStateTests \
  -only-testing:MavioTests/AppSessionViewStateTests \
  -only-testing:MavioTests/AuthenticationFlowModelTests \
  -only-testing:MavioTests/AuthenticationViewTests \
  -only-testing:MavioTests/CurrentUserPresentationTests \
  -only-testing:MavioTests/AccountAdmissionTests \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  -only-testing:MavioTests/CreditsViewTests \
  -only-testing:MavioTests/CreditsNoticeCoordinatorTests \
  -only-testing:MavioTests/CreditsNoticeBannerTests \
  -only-testing:MavioTests/AccountLifecycleTests
```

- [ ] **Step 2: Run the cross-cutting regression slices.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/NetworkWiringTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/AnalysisSessionStoreTests \
  -only-testing:MavioTests/RecordingIntegrationTests \
  -only-testing:MavioTests/MavioUITests
```

- [ ] **Step 3: Run the full app suite.**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 4: Reconfirm the existing backend endpoint contracts.**

```bash
swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests
```

- [ ] **Step 5: Run static negative checks.**

```bash
rg -n 'UserNotifications|UNUserNotification|UNNotification|requestAuthorization|BGTaskScheduler' Mavio Mavio.xcodeproj
rg -n 'mavio-debug-user|MAVIO_DEBUG_USER_ID|MAVIO_DEBUG_SHOW_MAIN|DebugUserBootstrap' Mavio MavioTests
rg -n 'ASAuthorizationAppleIDButton' Mavio
rg -n 'K27P2M|sessionsValue = "18"|clipsValue = "642"|reviewValue = "11\.6h"|creditCount = "82"' Mavio/App
```

Expected: all four commands return no matches. `CreditsDesignMockDataSource` may retain mock numeric data strictly for previews/tests.

- [ ] **Step 6: Perform real-device auth acceptance.** Verify Keychain survives normal relaunch and clears on logout/deletion/terminal invalidation; initial button order and custom Apple visual; Apple existing-account login; silent Apple cancellation; Apple new-user email-signup message; six-digit focus/paste/one-time-code autofill; absolute resend timing across background; Login unchanged; Sign Up without Apple; reset success returning to prefilled Login; and no notification permission prompt.

- [ ] **Step 7: Perform real-device account/credits acceptance.** Verify placeholder browsing with all zero values; gated Upload/Record continuation after `/me`; real avatar/default fallback; exactly-one-`@`; blank invite hidden Copy; local stats ownership; Credits parallel entry/pull refresh; blank true-empty/failure state plus Toasts; no pagination auto-retry; Banner safe area/two lines/five seconds/tap/up-swipe/VoiceOver/Dynamic Type; no foreground timer while backgrounded; and immediate poll on resume.

- [ ] **Step 8: Perform destructive-flow acceptance with test accounts.** Verify remote logout failure still returns auth and retains local sessions; delete failure keeps the account/data and can retry; delete success returns auth before purge completion; a forced partial purge retries on relaunch; Photos originals/external media/device settings remain; and switching accounts never shows or deletes another account's local data.

- [ ] **Step 9: Review the final diff against the approved spec.** Confirm every included behavior is implemented, every excluded behavior is absent, no secret-bearing logs were added, and no untracked generated files remain.

- [ ] **Step 10: Commit only verification-driven fixes, if any.** If all checks pass without edits, make no empty commit.

## Completion Criteria

- JWT restore/commit/delete follows the app-private device-only Keychain contract and cannot publish stale or unsaved credentials.
- The app enters placeholder main immediately after restored durable auth, but no placeholder identity reaches account-owned work.
- Email Login/Register/Reset and combined Apple entry use real endpoints, exact routing, explicit submission, cancellation/stale fences, stable Toast copy, and no credential persistence beyond JWT.
- Home/Profile/Credits share one real current-user snapshot and approved placeholder projection.
- Credits history uses String cursor pagination, independent refresh, silent empty/error layout, Toast failures, and no automatic pagination retry.
- Credits Notices poll only while foreground-active with real identity and render only through the in-app Banner.
- Logout is locally authoritative and silent; deletion is confirmation-bound, generation-safe, account-scoped, and recoverable after partial local cleanup.
- The focused tests, regression slices, full app suite, package endpoint tests, static checks, and real-device acceptance all pass.
