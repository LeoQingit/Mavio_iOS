# iOS Debug Temporary Identity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Install a deterministic user identity before `MainTabView` reloads in Debug builds, while preserving existing users and keeping every fallback literal and bootstrap symbol out of Release products.

**Architecture:** `DebugUserBootstrap` resolves the explicit environment value or fixed fallback and delegates installation to one actor-isolated compare-and-install operation on `UserCore`. A Debug-only `MainTabDebugStartup` seam sequences that installation before the existing coordinator reload, making the production order directly unit-testable; `MavioApp` no longer performs a second bootstrap.

**Tech Stack:** Swift 5, SwiftUI, Swift actors, XCTest, Xcode 26.6, iOS 17+

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens-next-fix` on branch `codex/ui-design-tokens-next-fix`.
- The authority is `docs/superpowers/specs/2026-07-15-ios-album-thumbnail-loading-design.md`.
- The fallback user identifier is exactly `mavio-debug-user`.
- Trim `MAVIO_DEBUG_USER_ID`; use its non-empty value, otherwise use the fallback.
- Preserve every existing `UserCore.currentIdentity()` without replacing its user or advancing its generation.
- Install only `User(id:)`; do not create, refresh, or inject a `Token`.
- Run installation at the beginning of the `MainTabView` lifecycle task and complete it before `AnalysisSessionCoordinator.reload()`.
- Keep `DebugUserBootstrap`, `MainTabDebugStartup`, their call sites, and their tests inside `#if DEBUG`.
- Remove the duplicate bootstrap from `MavioApp`.
- Do not add a Release fallback identity, authentication bypass, Upload spinner, Alert, toast, or navigation change.
- Neither Release compiler output nor the produced Release app may contain the identity literals `MAVIO_DEBUG_USER_ID` or `mavio-debug-user`; Release binary symbols may not contain `DebugUserBootstrap` or `MainTabDebugStartup`.
- Do not edit `Mavio.xcodeproj/project.pbxproj`; the synchronized `MavioTests` root automatically includes the new test file.

---

## File Map

- Modify `Mavio/Features/Analysis/DebugUserBootstrap.swift`: resolve fallback users and atomically install only when `UserCore` has no identity.
- Modify `Mavio/App/MainTabView.swift`: add the Debug-only startup sequencing seam and call it before coordinator reload.
- Modify `Mavio/App/MavioApp.swift`: remove the duplicate root-level bootstrap task.
- Create `MavioTests/DebugUserBootstrapTests.swift`: isolate fallback, identity, token, generation, startup-order, and Session-creation coverage.
- Modify `MavioTests/AnalysisSessionStoreTests.swift`: remove the obsolete bootstrap test from the unrelated store test suite.

### Task 1: Resolve and atomically install the Debug identity

**Files:**
- Create: `MavioTests/DebugUserBootstrapTests.swift`
- Modify: `MavioTests/AnalysisSessionStoreTests.swift:303-312`
- Modify: `Mavio/Features/Analysis/DebugUserBootstrap.swift:1-13`
- Modify: `Mavio/App/MainTabView.swift:104-110`
- Modify: `Mavio/App/MavioApp.swift:17-27`

**Interfaces:**
- Consumes: `User`, `UserCore.currentIdentity()`, `UserCore.currentUser()`, `UserCore.currentToken()`, and `UserCore.update(user:)`.
- Produces: `DebugUserBootstrap.environmentKey: String`, `DebugUserBootstrap.fallbackUserID: String`, `DebugUserBootstrap.user(environment:) -> User`, and `DebugUserBootstrap.installIfNeeded(in:environment:) async`.
- Invariant: `UserCore.installDebugUserIfMissing(_:)` is actor-isolated and private to `DebugUserBootstrap.swift`, so checking and installing cannot be interleaved by another user update.

- [ ] **Step 1: Write the failing resolver tests**

Create `MavioTests/DebugUserBootstrapTests.swift` with this complete content:

```swift
import Foundation
import XCTest
@testable import Mavio

#if DEBUG
final class DebugUserBootstrapTests: XCTestCase {
    func testUserUsesExactFallbackWhenEnvironmentIsMissing() {
        XCTAssertEqual(
            DebugUserBootstrap.user(environment: [:]),
            User(id: "mavio-debug-user")
        )
    }

    func testUserUsesFallbackWhenEnvironmentValueIsBlank() {
        XCTAssertEqual(
            DebugUserBootstrap.user(
                environment: [DebugUserBootstrap.environmentKey: " \n\t "]
            ),
            User(id: "mavio-debug-user")
        )
    }

    func testUserTrimsExplicitEnvironmentValue() {
        XCTAssertEqual(
            DebugUserBootstrap.user(
                environment: [DebugUserBootstrap.environmentKey: " explicit-user \n"]
            ),
            User(id: "explicit-user")
        )
    }
}
#endif
```

- [ ] **Step 2: Add the failing identity, generation, and token tests**

Insert these complete methods before the closing brace of `DebugUserBootstrapTests`:

```swift
func testInstallIfNeededPreservesExistingIdentityAndGeneration() async throws {
    let userCore = UserCore()
    await userCore.update(user: User(id: "real-user"))
    let identityBeforeValue = await userCore.currentIdentity()
    let identityBefore = try XCTUnwrap(identityBeforeValue)

    await DebugUserBootstrap.installIfNeeded(
        in: userCore,
        environment: [DebugUserBootstrap.environmentKey: "debug-other"]
    )

    let userAfter = await userCore.currentUser()
    let identityAfter = await userCore.currentIdentity()
    XCTAssertEqual(userAfter, User(id: "real-user"))
    XCTAssertEqual(identityAfter, identityBefore)
}

func testRepeatedInstallIsGenerationIdempotent() async throws {
    let userCore = UserCore()

    await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])
    let firstValue = await userCore.currentIdentity()
    let first = try XCTUnwrap(firstValue)

    await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])
    let second = await userCore.currentIdentity()

    XCTAssertEqual(second, first)
}

func testInstallIfNeededDoesNotCreateToken() async {
    let userCore = UserCore()

    await DebugUserBootstrap.installIfNeeded(in: userCore, environment: [:])

    let token = await userCore.currentToken()
    XCTAssertNil(token)
}
```

- [ ] **Step 3: Remove the obsolete store-owned bootstrap test**

Delete this complete obsolete method from `MavioTests/AnalysisSessionStoreTests.swift` so bootstrap behavior has one focused test owner:

```swift
func testDebugBootstrapRequiresAnExplicitNonEmptyID() {
    #if DEBUG
    XCTAssertNil(DebugUserBootstrap.user(environment: [:]))
    XCTAssertNil(DebugUserBootstrap.user(environment: ["MAVIO_DEBUG_USER_ID": "  "]))
    XCTAssertEqual(
        DebugUserBootstrap.user(environment: ["MAVIO_DEBUG_USER_ID": " user-1 "]),
        User(id: "user-1")
    )
    #endif
}
```

- [ ] **Step 4: Run the focused suite and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/DebugUserBootstrapTests
```

Expected: FAIL during compilation with `type 'DebugUserBootstrap' has no member 'environmentKey'` or `type 'DebugUserBootstrap' has no member 'installIfNeeded'`. The production bootstrap does not yet expose the tested contract.

- [ ] **Step 5: Implement fallback resolution and the atomic actor operation**

Replace `Mavio/Features/Analysis/DebugUserBootstrap.swift` with this complete content:

```swift
import Foundation

#if DEBUG
enum DebugUserBootstrap {
    static let environmentKey = "MAVIO_DEBUG_USER_ID"
    static let fallbackUserID = "mavio-debug-user"

    static func user(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> User {
        let explicitUserID = environment[environmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let explicitUserID, !explicitUserID.isEmpty {
            return User(id: explicitUserID)
        }
        return User(id: fallbackUserID)
    }

    static func installIfNeeded(
        in userCore: UserCore = .shared,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async {
        await userCore.installDebugUserIfMissing(user(environment: environment))
    }
}

private extension UserCore {
    func installDebugUserIfMissing(_ candidate: User) {
        guard currentIdentity() == nil else { return }
        update(user: candidate)
    }
}
#endif
```

The private extension method executes wholly on the `UserCore` actor. It has no suspension point between the identity check and `update(user:)`, so a pre-existing real Debug identity wins without a race.

- [ ] **Step 6: Update both temporary call sites to the non-optional atomic API**

In the existing `MainTabView.task`, replace only the old optional bootstrap
block with this compile-compatible atomic call, leaving
`await coordinator.reload()` immediately after it:

```swift
#if DEBUG
await DebugUserBootstrap.installIfNeeded()
#endif
```

In the existing `ContentView().task` inside `MavioApp`, replace only its old
optional bootstrap block with the same exact call:

```swift
#if DEBUG
await DebugUserBootstrap.installIfNeeded()
#endif
```

Both temporary call sites preserve an existing identity. Task 2 removes the
root duplicate and routes the MainTab call through the directly testable
ordering seam.

- [ ] **Step 7: Run the focused suite and verify GREEN**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/DebugUserBootstrapTests
```

Expected: PASS with 6 tests. Missing and blank environments resolve to `mavio-debug-user`; explicit input is trimmed; existing identity and generation are preserved; repeated installation is generation-idempotent; no token is created.

- [ ] **Step 8: Commit the bootstrap contract**

```bash
git add Mavio/Features/Analysis/DebugUserBootstrap.swift \
  Mavio/App/MainTabView.swift \
  Mavio/App/MavioApp.swift \
  MavioTests/DebugUserBootstrapTests.swift \
  MavioTests/AnalysisSessionStoreTests.swift
git diff --cached --check
git commit -m "feat(ios): add atomic debug user bootstrap"
```

### Task 2: Sequence bootstrap before MainTab reload and remove the duplicate

**Files:**
- Modify: `MavioTests/DebugUserBootstrapTests.swift`
- Modify: `Mavio/App/MainTabView.swift:104-118,304`
- Modify: `Mavio/App/MavioApp.swift:17-27`

**Interfaces:**
- Consumes: `DebugUserBootstrap.installIfNeeded(in:environment:) async` from Task 1 and `AnalysisSessionCoordinator.reload() async`.
- Produces: Debug-only `@MainActor MainTabDebugStartup.run(userCore:environment:reload:) async`.
- Ordering guarantee: `reload` is invoked only after `installIfNeeded` returns; the same seam is called by `MainTabView.task` and the integration test.
- Release guarantee: neither `MainTabDebugStartup` nor its invocation is compiled outside `#if DEBUG`.

- [ ] **Step 1: Write the failing production-order integration test**

Insert this complete method before the closing brace of `DebugUserBootstrapTests` in `MavioTests/DebugUserBootstrapTests.swift`:

```swift
@MainActor
func testMainTabDebugStartupInstallsIdentityBeforeReloadAndSessionCreation() async throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = AnalysisSessionStore(rootURL: root)
    let userCore = UserCore()
    let coordinator = AnalysisSessionCoordinator(store: store, userCore: userCore)
    var identityObservedByReload: UserSessionIdentity?

    await MainTabDebugStartup.run(userCore: userCore, environment: [:]) {
        identityObservedByReload = await userCore.currentIdentity()
        await coordinator.reload()
    }

    XCTAssertEqual(
        identityObservedByReload?.userID,
        DebugUserBootstrap.fallbackUserID
    )

    let sessionID = try await coordinator.createProvisionalSession(
        asset: PhotoLibraryVideo(
            id: "debug-bootstrap-photo",
            creationDate: Date(timeIntervalSince1970: 2_000),
            duration: 42
        ),
        thumbnailData: nil
    )
    await coordinator.waitForThumbnailPersistence(sessionID: sessionID)
    let session = try await store.load(
        id: sessionID,
        ownerUserID: DebugUserBootstrap.fallbackUserID
    )

    XCTAssertEqual(session.ownerUserID, DebugUserBootstrap.fallbackUserID)
}
```

- [ ] **Step 2: Run the focused suite and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/DebugUserBootstrapTests
```

Expected: FAIL during compilation with `cannot find 'MainTabDebugStartup' in scope`. The test cannot yet exercise production startup ordering.

- [ ] **Step 3: Add the Debug-only MainTab startup seam**

Insert this complete declaration in `Mavio/App/MainTabView.swift` after the closing brace of `MainTabView` and before `MainTabRecordingTaskOwner`:

```swift
#if DEBUG
@MainActor
enum MainTabDebugStartup {
    static func run(
        userCore: UserCore = .shared,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        reload: () async -> Void
    ) async {
        await DebugUserBootstrap.installIfNeeded(
            in: userCore,
            environment: environment
        )
        await reload()
    }
}
#endif
```

- [ ] **Step 4: Route the MainTab lifecycle task through the seam**

Replace the beginning of the lifecycle task in `Mavio/App/MainTabView.swift` with this exact block, leaving the existing Debug clips-session branch immediately after it:

```swift
.task {
    #if DEBUG
    await MainTabDebugStartup.run {
        await coordinator.reload()
    }
    #else
    await coordinator.reload()
    #endif
    #if DEBUG
    if let rawID = ProcessInfo.processInfo.environment["MAVIO_DEBUG_CLIPS_SESSION_ID"],
       let sessionID = UUID(uuidString: rawID),
       coordinator.session(id: sessionID) != nil {
        flow.showClips(sessionID)
    }
    #endif
}
```

- [ ] **Step 5: Remove the duplicate MavioApp bootstrap**

Replace the `body` implementation of `MavioApp` in `Mavio/App/MavioApp.swift` with this exact code so it does not install an identity before the app reaches MainTab:

```swift
var body: some Scene {
    WindowGroup {
        ContentView()
    }
}
```

- [ ] **Step 6: Run focused tests and verify GREEN**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/DebugUserBootstrapTests \
  -only-testing:MavioTests/MavioUITests/testMainViewsLoadInHostingController
```

Expected: PASS with all 7 `DebugUserBootstrapTests` and the MainTab hosting smoke test. The integration test observes `mavio-debug-user` inside the production reload closure and persists a provisional Session owned by that user.

- [ ] **Step 7: Verify the duplicate MavioApp call site is gone**

Run:

```bash
if rg -n -e 'DebugUserBootstrap' -e 'MAVIO_DEBUG_USER_ID' -e 'mavio-debug-user' \
  Mavio/App/MavioApp.swift; then
  echo 'MavioApp still contains a Debug identity bootstrap' >&2
  exit 1
fi
```

Expected: no matches and exit status 0.

- [ ] **Step 8: Commit the single MainTab startup seam**

```bash
git add Mavio/App/MainTabView.swift \
  Mavio/App/MavioApp.swift \
  MavioTests/DebugUserBootstrapTests.swift
git diff --cached --check
git commit -m "feat(ios): install debug identity before main reload"
```

### Task 3: Prove Debug behavior and Release exclusion

**Files:**
- Verify: `Mavio/Features/Analysis/DebugUserBootstrap.swift`
- Verify: `Mavio/App/MainTabView.swift`
- Verify: `Mavio/App/MavioApp.swift`
- Verify: `MavioTests/DebugUserBootstrapTests.swift`
- Verify: `Mavio.xcodeproj/project.pbxproj`
- Verify: `Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme`

**Interfaces:**
- Consumes: the Debug bootstrap and MainTab startup seam completed in Tasks 1-2.
- Produces: reproducible focused-test, Release compiler-condition, Release intermediate, app-bundle string, and binary-symbol evidence.
- Manual boundary: Photos authorization, a populated real photo library, selecting an actual video, and navigating through the rendered Upload flow require device interaction.

- [ ] **Step 1: Run the complete focused Debug regression set**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/DebugUserBootstrapTests \
  -only-testing:MavioTests/MavioUITests/testMainViewsLoadInHostingController
```

Expected: PASS with 8 tests total: 7 bootstrap/startup tests and 1 MainTab hosting smoke test.

- [ ] **Step 2: Verify Release does not define the Debug compilation condition**

Run:

```bash
set -euo pipefail
temp_root="${TMPDIR:-/tmp}"
release_settings="$(mktemp "${temp_root%/}/mavio-release-settings.XXXXXX")"
trap 'rm -f "$release_settings"' EXIT

xcodebuild -project Mavio.xcodeproj -scheme Mavio -configuration Release \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -showBuildSettings CODE_SIGNING_ALLOWED=NO > "$release_settings"

if rg '^\s*SWIFT_ACTIVE_COMPILATION_CONDITIONS\s*=.*\bDEBUG\b' \
  "$release_settings"; then
  echo 'Release unexpectedly defines DEBUG' >&2
  exit 1
fi
```

Expected: no matching build-setting line and exit status 0. The project-level Debug configuration defines `DEBUG`; Release does not.

- [ ] **Step 3: Build a fresh Release product and scan compiler output, app strings, and symbols**

Run this complete script from the repository root:

```bash
set -euo pipefail
temp_root="${TMPDIR:-/tmp}"
release_derived_data="$(mktemp -d "${temp_root%/}/mavio-release-identity.XXXXXX")"
trap 'rm -rf "$release_derived_data"' EXIT

xcodebuild -project Mavio.xcodeproj -scheme Mavio -configuration Release \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$release_derived_data" \
  CODE_SIGNING_ALLOWED=NO \
  -quiet build

release_intermediates="$release_derived_data/Build/Intermediates.noindex/Mavio.build/Release-iphonesimulator"
release_app="$release_derived_data/Build/Products/Release-iphonesimulator/Mavio.app"
release_binary="$release_app/Mavio"
release_symbols="$release_derived_data/release-symbols.txt"
test -d "$release_intermediates"
test -f "$release_binary"

if rg -a -F -e 'MAVIO_DEBUG_USER_ID' -e 'mavio-debug-user' \
  "$release_intermediates"; then
  echo 'Debug identity literal leaked into Release compiler output' >&2
  exit 1
fi

if rg -a -F -e 'MAVIO_DEBUG_USER_ID' -e 'mavio-debug-user' "$release_app"; then
  echo 'Debug identity literal leaked into the Release app' >&2
  exit 1
fi

nm -j "$release_binary" > "$release_symbols"
if rg -F -e 'DebugUserBootstrap' -e 'MainTabDebugStartup' \
  "$release_symbols"; then
  echo 'Debug bootstrap symbol leaked into the Release binary' >&2
  exit 1
fi

echo 'Release Debug-identity exclusion checks passed'
```

Expected: the Release app builds successfully. Both literal scans and the symbol scan produce no matches; the final line is `Release Debug-identity exclusion checks passed`. Existing unrelated compiler or asset-catalog warnings do not change this result.

- [ ] **Step 4: Complete the Debug real-device Upload checklist without Scheme identity variables**

Use a physical iPhone containing at least one video:

1. In the Mavio Run scheme, remove or uncheck `MAVIO_DEBUG_USER_ID`; do not set a fallback value elsewhere.
2. Run the Debug configuration, proceed through the current auth entry into MainTab, and grant full or limited Photos access containing a video.
3. Open the custom Album page, select one video, and tap `Upload a video`.
4. Verify a provisional Session is created and the app navigates to the Upload/analysis page instead of silently remaining on Album.

Expected: the no-environment Debug flow navigates after Upload. The focused test suite proves the Session owner is `mavio-debug-user` and no token is created; network authentication is not implied by this identity.

- [ ] **Step 5: Complete the Release real-device no-fallback checklist**

1. Run the app with the Run action set to Release.
2. Enter MainTab through the current auth entry without installing a real `UserCore` identity.
3. Select a video and tap `Upload a video`.
4. Verify no provisional Session is created and no navigation occurs, matching the existing `missingUser` guard.

Expected: Release never receives the fallback and continues to require a real identity. The existing silent handling of unrelated submission errors remains unchanged by this work.

- [ ] **Step 6: Confirm the implementation commits left no uncommitted files**

Run:

```bash
git status --short
```

Expected: no output. Tasks 1 and 2 are committed separately, and verification creates files only under a temporary DerivedData directory that is removed on exit.
