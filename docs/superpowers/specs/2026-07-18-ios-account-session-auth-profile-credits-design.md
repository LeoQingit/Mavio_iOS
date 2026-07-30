# iOS Account Session, Authentication, Profile, and Credits Design

**Status:** Approved

## Purpose

Replace the current design-only account surfaces with one coherent authenticated
account flow backed by the existing Mavio endpoints. The app must enter useful
UI immediately when it can restore a JWT, keep credentials secure, prevent
placeholder state from becoming account-owned data, and use consistent Toast or
in-app Banner feedback without requesting notification permission.

This design deepens the existing `UserCore` Module instead of adding an account
session wrapper. It also replaces the mock-only runtime behavior described by
`2026-07-15-ios-credits-page-design.md` wherever this document specifies real
account state, backend data, pull-to-refresh, failure Toasts, or Credits Notice
polling. The earlier document remains authoritative for unchanged Credits visual
geometry and immutable benefit content.

## Design Sources and Authority

- The existing SwiftUI screens and design tokens remain the visual baseline.
- `MavioNetwork` endpoint and DTO definitions are the network contract baseline.
- The user-approved decisions in this document override conflicting static mock
  values or historical design-only behavior.
- The default avatar comes from the supplied `Component 21` slices: 48 x 48,
  96 x 96, and 144 x 144 pixels. They are imported into one 1x/2x/3x app asset.

## Scope

### Included

- app-private Keychain persistence for the JWT;
- optimistic authenticated bootstrap with an immediate placeholder main UI;
- email login, email registration verification, password reset, and Apple login;
- one memory-only current-user snapshot shared by Home, Profile, and Credits;
- placeholder profile values and account-action admission until a real user ID exists;
- real Credits balance and cursor-paginated history;
- warning Toast feedback for authentication, refresh, and Credits history failures;
- foreground Credits Notice polling and a system-notification-style in-app Banner;
- logout, account deletion, and per-account local-data ownership rules;
- focused automated tests and real-device acceptance checks.

### Excluded

- Apple new-user username completion;
- a system `ASAuthorizationAppleIDButton`; the current custom Apple visual is retained;
- `UserNotifications`, notification permission prompts, local notifications, APNs,
  `BGTaskScheduler`, and background 60-second polling;
- avatar upload or any profile edit operation;
- email binding or changing, password changing, and session management UI;
- invite-code redemption; Profile only displays and copies the current user's code;
- persistence of user snapshots, profile fields, Credits history, notices, or
  in-session duplicate-suppression state;
- visible Retry controls, static Credits error copy, or automatic request retry;
- a generalized account repository, polling framework, or new third-party dependency.

## Module Design

### `UserCore`

`UserCore` remains the authoritative account Module. Its Interface owns:

- the current JWT and session generation;
- whether the app is signed out or has a locally authenticated session;
- the latest real `CurrentUserSnapshot`, if one has loaded;
- `UserSessionIdentity`, which exists only when a real user ID exists;
- session retirement and generation-checked token, user, and snapshot publication;
- credential restore, commit, and deletion through the credential-store seam.

The implementation hides Keychain ordering, memory publication, user-ID changes,
and generation fencing. A caller must not update an independent user or token
copy and later reconcile it with `UserCore`.

### `AppAuthSessionCoordinator`

`AppAuthSessionCoordinator` remains the orchestration Module for login, refresh,
terminal invalidation, logout, and their races. It uses `UserCore`'s Interface as
the only commit path. Existing authorization and generation fences continue to
prevent a superseded login, refresh, or terminal 401 from mutating a newer
session. Session transitions also serialize credential commits and deletions so
a stale token operation cannot modify Keychain after logout or a newer login.

### `AppSessionViewState`

`AppSessionViewState` is the main-actor UI Adapter. It mirrors authoritative
session and current-user state into SwiftUI display state and routes UI intents
back to the owning Modules. It does not own a second JWT, user identity, balance,
or profile source of truth.

### Credential-store seam

The credential-store Interface is intentionally small: load, save, and delete
the stored token record. There are two Adapters at this seam:

- the production Keychain Adapter;
- an in-memory Adapter used by deterministic tests.

No wrapper is added around `UserCore`, and no other account persistence seam is
introduced.

### Credits Modules

`CreditsFeatureModel` continues to own Credits-page history, pagination, and
presentation derivation. Its existing data-source seam gains a real MavioNetwork
Adapter; the design mock Adapter remains only for previews and focused tests.

Balance is not part of the history data source. Every balance display observes
the shared `CurrentUserSnapshot`, whose authority is `GET /users/me`.

Credits Notice polling is a separate, account-scoped Module. It owns the active
timer, one in-flight fetch, pending presentation, in-memory seen IDs, and pending
read acknowledgements. It does not become a general polling framework.

## Session and Credential State

### Keychain contract

The app persists only the JWT token record required to restore a session. The
production Adapter uses:

- an app-private generic-password Keychain item;
- no iCloud synchronization;
- no shared access group;
- `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`;
- native Security framework operations and no new dependency.

The JWT, Authorization header, Apple identity token, email, password, and
password hash must never be logged. User/profile/credit/notice values stay in
memory and disappear when the process terminates.

A token commit enters the coordinator-authorized write transition before it
touches Keychain. The synchronous Keychain save and memory publication then run
as one non-suspending `UserCore` operation: validate the generation, save, and
publish without yielding to logout or another login. Session retirement and
credential deletion use the same serialized transition. A stale commit therefore
cannot leave an old JWT in Keychain after the session has changed.

The token publishes to memory only after its Keychain write succeeds. Login
success therefore means both network authentication and durable token commit.

If the Keychain write after login fails:

1. do not enter the main app;
2. do not publish the returned token to `UserCore`;
3. attempt to revoke the newly created remote session on a best-effort basis;
4. remain on the authentication flow and show a warning Toast.

If a token refresh succeeds remotely but the replacement JWT cannot be saved,
discard that replacement and leave the prior JWT unchanged in both memory and
Keychain. The production Adapter must replace an existing item atomically so a
failed replacement does not destroy the prior item. Report the refresh as a
transient failure to its initiating request; do not clear the session solely for
this storage failure. A later confirmed terminal invalidation still follows the
normal session-expired path.

Logout, successful account deletion, and confirmed terminal JWT invalidation
delete the Keychain item and clear all account memory.

### App launch

The initial decision waits only for the Keychain read:

- no stored JWT: show the initial Login/Sign-up choice page;
- stored JWT: publish the local authenticated state and immediately show the
  main app with placeholder account values.

With a stored JWT, `GET /users/me` starts in the background. The app does not
block main navigation on that response.

The response rules are:

- success: publish a real snapshot and real `UserSessionIdentity` if the session
  generation still matches;
- transient failure: keep the JWT and current main UI; preserve an existing real
  snapshot or keep the placeholder if none exists, and show
  `Unable to refresh profile` as a warning Toast;
- confirmed terminal invalidation after auth refresh handling: clear Keychain and
  memory, return to the initial choice page, and show
  `Your session has expired. Please log in again.`;
- stale response: discard it without UI mutation.

Manual logout is silent and does not use the session-expired Toast.

## Current User Snapshot and Placeholder

`CurrentUserSnapshot` is one memory-only value shared by Home, Profile, and
Credits. A successful `GET /users/me` is authoritative for at least:

- user ID;
- username;
- avatar URL;
- email;
- credit balance;
- invite code;
- account flags such as Apple linkage and password availability.

Before the first successful response in a restored or newly authenticated
session, all account displays use one placeholder projection:

- supplied default avatar;
- username `@Volosophy`;
- empty invite code;
- credit balance `0`;
- Sessions, Clips, Review saved, and every other user-related numeric value `0`.

The placeholder is display state, not a fake user. It never creates a
`UserSessionIdentity`, is never written to an account-owned local store, and is
never sent to the backend.

Once a real snapshot has loaded, a later refresh failure preserves that snapshot
for the remainder of the process session. It must not regress to the placeholder.
Every snapshot publication is generation checked so a previous account cannot
overwrite a newer login.

## Authentication UI and Flows

### Initial choice page

The initial choice page presents, in this order:

1. `Sign up`;
2. `Log in`;
3. the existing `or` separator layout;
4. the existing custom Apple button visual with copy `Continue with Apple`.

The Apple button handles both login and registration intent. Remove the Apple
button from Sign Up. The Login page layout remains unchanged and receives no
Apple button.

### Shared form behavior

All authentication forms follow these rules:

- validate only required values, email shape, six verification digits, and
  password confirmation locally;
- leave username and password policy enforcement to the backend;
- display validation and request failures only through the warning Toast with
  the exclamation icon; do not add inline error text;
- when a decoded backend failure contains a nonblank `msg`, display that message
  after trimming surrounding whitespace; the backend owns whether `msg` is safe
  for user-facing presentation;
- when backend `msg` is absent or blank, map known failures to short, one-line
  English copy and unknown failures to `Something went wrong. Please try again.`;
- never display backend `detail`, retained response bytes, or other raw body data;
- disable the submitting action while its request is in flight;
- cancel the page-owned task when its page leaves the flow;
- ignore any completion whose page task identity or session generation is stale;
- hash a plaintext password with SHA-256 lowercase hexadecimal immediately
  before constructing its request payload;
- never persist plaintext passwords or password hashes.

### Email login

The existing Email and Password form submits through the existing email auth
endpoint. A successful response commits the JWT to Keychain through `UserCore`.
Only after that commit succeeds does the app enter the main placeholder UI and
start `GET /users/me` in the background.

### Email registration

Registration uses the existing Username, Email, and Password page followed by a
dedicated verification page:

1. `Create account` validates the minimal local fields.
2. Request a code with purpose `Register`.
3. A successful initial request starts an absolute 60-second resend deadline.
4. Present six separate digit boxes with automatic focus advance, paste support,
   and one-time-code autofill.
5. The user submits with an explicit button; filling the sixth digit does not
   automatically send the registration request.
6. Registration sends username, email, six-digit code, and the just-in-time
   password hash.
7. A successful JWT commit presents the existing Sign Up Success page
   immediately and starts `GET /users/me` in the background.

The registration model belongs to the enclosing auth flow so values and the
absolute resend deadline survive back navigation and background/foreground
transitions. Changing the email clears the prior code and requires a new code
request.

Only a successful resend replaces the 60-second deadline. A failed request does
not create a lockout. A 429 is not retried automatically: honor a server-provided
wait value when available; otherwise show mapped try-later feedback and leave the
user in control.

### Forgot password

The first page remains an Email form and its button copy remains
`Send Reset Link`, even though the backend sends a verification code.

1. Request a code with purpose `ResetPassword`.
2. Present a reset page with six-digit code, new password, and password
   confirmation.
3. Apply the same absolute resend-deadline, paste, autofill, submit, cancellation,
   and email-change rules as registration.
4. On success, return to Login with the email prefilled, password empty, and a
   success Toast. Do not log the user in automatically.

### Apple

The custom Apple control may use AuthenticationServices behind its visual
Interface, but it does not use the system Apple button. The returned Apple
identity token exists only long enough to create the auth request.

- existing Apple account: commit the JWT and enter the main placeholder flow;
- `UsernameRequired` or equivalent new-user result: do not present username
  completion; show the backend `msg` when nonblank, otherwise show
  `This Apple account isn’t registered. Please sign up with email.`;
- user cancellation: remain on the page without a Toast;
- actual authorization failure uses local mapped copy; backend failure shows its
  nonblank `msg` with the normal local fallback rules.

## Profile and Account-Owned Local Data

Profile is read-only in this scope. It shows the shared snapshot and keeps
`Beta Member` as static presentation copy.

- Prefer the server avatar URL.
- If the URL is absent or image loading fails, show the supplied default avatar.
- Display the username with exactly one leading `@`, whether or not the backend
  value already contains one.
- Show and copy only the current user's server-provided invite code.
- When the placeholder invite code is empty, retain the card and description but
  leave the code blank and hide Copy.
- Do not add avatar tapping, upload, profile editing, email/password actions,
  session management, or invite redemption.

Sessions, Clips, and Review saved values are derived from current account local
stores only after a real `UserSessionIdentity` exists. Existing recordings,
imports, analyses, clips, thumbnails, and drafts remain keyed and queried by the
real user ID.

### Admission while identity is loading

The placeholder main app remains browseable for Home, Profile, and Credits.
Recording, import, analysis, and local account-content entry require a real
identity.

When the user selects a blocked action:

1. join or start one shared `GET /users/me` flight;
2. if it succeeds and the originating screen/action context is still valid,
   continue that original action automatically;
3. if it fails, remain in place and show
   `Still loading your account. Please try again.`;
4. let concurrent callers await the same request instead of issuing duplicates.

No placeholder path may create, open, or mutate account-owned local content.

## Credits Page

### Balance and initial load

All balance displays read only `CurrentUserSnapshot.creditBalance`. Do not derive
the current balance from a history row's `balance_after`.

Entering Credits starts these independent requests in parallel:

- refresh `GET /users/me`;
- fetch the first `GET /users/me/credits?limit=50` page with no cursor.

Each successful response publishes its owned state. A failed response preserves
that state's previous visible value. Pull-to-refresh repeats both requests in
parallel and retains existing values until replacements succeed.

### History pagination

- page size is fixed at `50`;
- `last` is an optional `String` cursor;
- the next cursor is the raw response's final record ID;
- preserve backend order;
- de-duplicate by record ID across and within pages, keeping the first visible
  occurrence;
- merge records into the existing date sections using the current Credits date
  presentation rules;
- fewer than 50 records exhaust pagination;
- a full page that cannot advance its cursor silently exhausts pagination to
  prevent a loop;
- cancellation or stale task identity cannot publish.

A first-page or pull-to-refresh history failure:

- preserves the previous list, or leaves the true initial list blank;
- shows warning Toast `Unable to load credit history.`;
- shows no static error copy and no Retry control.

A later-page failure:

- preserves all loaded rows and the failed cursor;
- removes the loading footer;
- shows warning Toast `Unable to load more credit history.`;
- shows no error footer or Retry control;
- does not retry automatically. A later pull-to-refresh or page re-entry starts a
  new first-page lifecycle.

A successful true-empty first page displays the existing empty History area with
no error, empty-state copy, or Retry control.

## Toast Feedback

Authentication, profile refresh, blocked-account action, and Credits history
failures use the existing `MavioToast` warning presentation:

- exclamation icon;
- one concise line of English copy;
- bottom placement using the existing Toast host behavior;
- no duplicated inline error or static page state.

Success feedback, such as a completed password reset, uses the existing success
Toast style. Toasts are distinct from the Credits Notice Banner.

## Credits Notice Polling and Banner

### Poll lifecycle

Polling uses `GET /users/me/credits/notices` only when the app has a real account
identity.

- after login or restored-session `/users/me` success: fetch immediately;
- on every transition from inactive/background to active with a real identity:
  fetch immediately;
- while foreground-active and signed in: fetch every 60 seconds;
- on inactive/background: stop the timer;
- on logout, successful deletion, or session invalidation: stop the timer,
  cancel or retire pending work, and clear account-scoped notice state;
- if an immediate trigger and timer trigger overlap, join the single in-flight
  request;
- fetch failure is silent; the next normal lifecycle trigger may try again.

Returning to active starts a fresh 60-second deadline after its immediate fetch.
There is no background timer, automatic retry loop, `BGTaskScheduler` work, APNs,
or simulated claim that the app can poll while suspended.

### In-app Banner

Credits Notice presentation is an app-owned top Banner styled like a system
notification. It does not import `UserNotifications` and never requests
notification permission.

- overlay below the top safe area without shifting page layout;
- render the server `detail` in at most two lines and truncate overflow;
- animate in and automatically hide after five seconds;
- allow tap or upward swipe dismissal;
- postpone presentation while recording or full-screen content is active;
- if the account/session changes before presentation, discard the pending notice;
- expose an accessible announcement and dismissal action through the app UI.

Call `POST /users/me/credits/notices/read` only after the Banner has completed its
entrance and is fully visible. If marking read fails, keep the notice ID suppressed
for the current authenticated session and retry the acknowledgement on the next
foreground activation. Do not repeatedly show the same ID in that session.

After presenting a notice, refresh `GET /users/me` so every balance display can
observe the updated authoritative snapshot. Notice fetch, mark-read, and this
follow-up refresh fail silently because they are background synchronization.

Notice values, seen IDs, and pending acknowledgements are memory-only. A process
restart may show a notice again if the backend still considers it unread.

## Logout

Logout is locally authoritative and silent:

1. freeze new account work, atomically capture the JWT, delete its Keychain item,
   and retire the current session generation and account memory;
2. consume the JWT returned by that atomic retirement through the existing
   captured-token, no-refresh sign-out path (`sendRetiredSessionSignOut`) for a
   best-effort `DELETE /sessions/current` attempt; never look the token up from
   the now-retired `UserCore` session;
3. stop Credits Notice polling and cancel account-scoped work;
4. regardless of remote success, clear current-user UI and auth form/session state;
5. return to the initial Login/Sign-up choice page;
6. do not retry or show a logout-failure Toast.

Logout preserves per-user Sessions, Clips, thumbnails, drafts, and other local
analysis data. Because access still requires a real `UserSessionIdentity`, a
different account cannot see the retained data.

## Delete Account

Add a destructive Delete Account action below Logout with explicit confirmation.
Disable duplicate confirmation while the request is running. At request
admission, capture the real user ID, session generation, and local cleanup targets;
the eventual response must remain bound to those captured values.

Before a successful server response, keep the session and all local data intact
while freezing new account-owned writes. If the captured generation remains
current, an offline, timeout, cancellation, non-2xx, or mapped backend failure:

- unfreezes the current session;
- keeps the user signed in;
- preserves every local value;
- shows the mapped warning Toast;
- allows a later user-driven retry.

Only a 2xx `DELETE /users/me` response is success. On success:

1. if the captured generation is still current, retire that session and stop
   notice, recording, import, and analysis work;
2. clear that session's Keychain credential, `UserCore` state, shared snapshot,
   and auth state, then return to the initial choice page;
3. purge only app-owned data for the captured deleted account: analysis sessions,
   clips, thumbnails, drafts, temporary uploads, and caches;
4. never delete Photos originals or external source media;
5. retain device-level settings.

If the deletion response arrives after logout, invalidation, or a newer login has
superseded its captured generation, it must not clear Keychain, retire the newer
session, change current UI, or target the newer account. A successful response may
still purge only the captured deleted account's local targets. A stale failed
response produces no Toast and cannot unfreeze or mutate the newer session.

For a current-generation success, credential clearing does not wait for local
purge completion. If local deletion is partial, persist an opaque, non-secret
cleanup marker containing no JWT, email, profile fields, or Apple token, and retry
that cleanup on a later launch.

Apple credential revocation is a backend responsibility. The client does not
retain the Apple identity token for later revocation.

## Concurrency and Cancellation Invariants

- All token, snapshot, identity, and terminal-invalid publication is checked
  against the current session generation.
- Keychain save/delete and their matching memory transition are serialized by
  the same coordinator-authorized session transition.
- Each page accepts at most one submit task at a time.
- User refresh admission and Credits Notice fetch each have one shared in-flight
  request per authenticated session.
- Leaving an auth or Credits page cancels its page-owned task; late completion is
  ignored even if transport cancellation races with response delivery.
- Logout or deletion success retires the generation before stale account work can
  publish.
- Account deletion captures user ID and generation at admission; its response can
  never clear or purge a superseding account.
- A real identity is mandatory for every account-owned local read or write.
- A response from one user ID can never populate another user's UI or local store.

## Test and Acceptance Plan

Use the existing XCTest targets and existing test conventions. Tests cross the
same Module Interfaces as production callers; no new testing framework is added.

### Automated coverage

- `UserCore`: Keychain restore, save-before-publish, deletion, placeholder versus
  real identity, real snapshot retention, generation changes, stale publication,
  stale Keychain save after logout/new login, refresh-token save failure retaining
  the prior token, transient refresh failure, and terminal invalidation.
- Auth coordinator and forms: email login, Register code request and submission,
  ResetPassword flow, absolute resend deadlines, 429 handling, six-digit paste,
  explicit submit, SHA-256 payloads, duplicate admission, cancellation, and
  Apple existing/new/cancel/error results.
- Current-user UI: exact placeholder avatar, `@Volosophy`, zero values, blank
  invite code, server replacement, exactly-one-`@` formatting, avatar fallback,
  and hidden Copy action.
- Account admission: concurrent blocked actions share `/users/me`; success resumes
  only valid originating actions; failure shows the agreed Toast.
- Credits: parallel entry load, balance authority, pull-to-refresh preservation,
  String cursors, page size 50, ID de-duplication, cursor-stall exhaustion, true
  empty state, both failure Toasts, and absence of retry state.
- Credits Notice: login/identity immediate fetch, foreground immediate fetch,
  60-second active polling with an injected clock, background pause, logout stop,
  one in-flight fetch, silent failure, Banner delay/deduplication, mark-read timing,
  acknowledgement retry, and follow-up snapshot refresh.
- Logout and deletion: local logout succeeds despite remote failure, logout
  uses only its atomically retired token and retains account data; deletion failure
  preserves session/data; a stale deletion response cannot affect a newer account;
  only 2xx purges the captured account; partial purge records a non-secret marker;
  and external media is never targeted.

### UI and real-device acceptance

- Initial page button order and custom `Continue with Apple` visual match the
  approved design; Login remains unchanged and Sign Up has no Apple button.
- Six-digit focus movement, paste, and one-time-code autofill work on device.
- Banner respects safe area, two-line truncation, five-second dismissal, tap,
  upward swipe, recording/full-screen postponement, VoiceOver, and Dynamic Type.
- No notification permission prompt appears and no Credits Notice path uses
  `UserNotifications`.
- Keychain survives normal relaunch, is device-only, and clears on logout,
  successful deletion, and terminal invalidation.
- Apple cancellation is silent and existing-account login completes on device.
- Foreground/background transitions produce one immediate notice fetch and no
  suspended-app 60-second polling.

## Completion Criteria

- All included flows use real Mavio endpoints and the shared account state.
- Every security, ownership, failure, and concurrency invariant above is covered
  by a focused runnable check where practical.
- Existing tests and the new focused tests pass.
- No new third-party dependency, notification entitlement, or notification
  permission description is introduced.
- No placeholder identity can reach recording, import, analysis, or account-owned
  local storage.
