# iOS Main Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the iOS main tab page and navigate to it from the registration success screen.

**Architecture:** Keep the current auth flow as the app entry. `ContentView` owns a tiny app phase state and switches from auth `NavigationStack` to `MainTabView` after `SignUpSuccessView` calls `onGetStarted`. `MainTabView` is SwiftUI-based with custom tabbar styling and independent `NavigationStack`s for Home and Profile.

**Tech Stack:** SwiftUI, existing `MavioUI` tokens/assets/buttons, existing XCTest resource/design tests.

---

### Task 1: Route registration success to the main tab

**Files:**
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/LoginRegistrationView.swift`
- Modify: `Mavio/App/SignUpView.swift`
- Modify: `Mavio/App/SignUpSuccessView.swift`
- Test: `MavioTests/MavioUITests.swift`

- [ ] Add a closure path from `ContentView` to `SignUpSuccessView`.
- [ ] Set app phase to `.main` when `Get started` is tapped.
- [ ] Keep all existing auth navigation behavior unchanged until that tap.

### Task 2: Build the main tab and home page

**Files:**
- Create: `Mavio/App/MainTabView.swift`
- Create: `Mavio/App/HomeView.swift`
- Test: `MavioTests/MavioUITests.swift`

- [ ] Create `MainTabView` with custom 76pt tabbar, dark translucent fill, 1pt low-opacity border, Home/Profile tabs.
- [ ] Give each tab an independent `NavigationStack`.
- [ ] Build `HomeView` with custom nav header, hero image, title/subtitles, upload/record buttons, optional sessions section, and footer note.
- [ ] Hide sessions section by default because there is no session data source yet.

### Task 3: Verify

**Files:**
- Test: `MavioTests/MavioUITests.swift`

- [ ] Add metric/copy tests for new main/home/tab constants.
- [ ] Add view-level smoke tests using `UIHostingController`.
- [ ] Run `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/MavioUITests`.
