# iOS Sign-Up Success Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the iOS registration success screen and make the sign-up create account button navigate to it through a UI-test stub.

**Architecture:** Keep the current SwiftUI screen-per-file pattern. `SignUpView` owns the temporary registration success navigation state, while `SignUpSuccessView` owns only presentation and local checkbox state. The real registration API can later replace the stub action before setting the navigation flag.

**Tech Stack:** SwiftUI, existing `MavioUI` design tokens, existing `MavioPrimaryButton`, XCTest token assertions.

---

### Task 1: Add Success-Screen Assets To Tokens

**Files:**
- Modify: `Mavio/Design/MavioUI.swift`
- Test: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Add reusable asset constants**

Add `iconGift`, `iconCheck`, and `iconSuccessCheck` under `MavioUI.Assets`, mapped to `icon_gift`, `icon_check`, and `icon_success_check`.

- [ ] **Step 2: Expand asset tests**

Add the three constants to `designAssetNames` and assert their string values in `testDesignAssetsAreNamedForReuse()`.

### Task 2: Build The Success Screen

**Files:**
- Create: `Mavio/App/SignUpSuccessView.swift`
- Test: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Create `SignUpSuccessView`**

Build a full-screen SwiftUI view with `MavioUI.Colors.background.ignoresSafeArea()`, top content aligned to leading edge, and bottom content anchored to the bottom safe area.

- [ ] **Step 2: Implement metrics and copy enums**

Expose layout constants for the success icon, title, subtitle, checkbox, bottom button stack, and referral button so tests can lock design values.

- [ ] **Step 3: Implement checkbox behavior**

Use local `@State` for opt-in. Unchecked state draws a 20pt rounded square with 1pt primary stroke and primary fill; checked state overlays `icon_check` inside the square.

### Task 3: Wire Sign-Up Navigation

**Files:**
- Modify: `Mavio/App/SignUpView.swift`

- [ ] **Step 1: Add a navigation flag**

Add `@State private var didCreateAccount = false`.

- [ ] **Step 2: Change create button action**

Change `MavioPrimaryButton(title: Copy.createAccount...) {}` to call `submitRegistrationForUITest()`.

- [ ] **Step 3: Add hidden navigation destination**

Use `.navigationDestination(isPresented: $didCreateAccount) { SignUpSuccessView() }`.

- [ ] **Step 4: Keep the API seam explicit**

Implement `submitRegistrationForUITest()` as the temporary stub that directly sets `didCreateAccount = true`; a real API success callback should set the same flag later.

### Task 4: Verify

**Files:**
- Test: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Add success metrics and copy tests**

Assert the success screen copy and the key numeric metrics requested by the design.

- [ ] **Step 2: Run iOS tests or build**

Run an available iOS unit-test/build command for the `ui-design-tokens` worktree and fix compile issues.
