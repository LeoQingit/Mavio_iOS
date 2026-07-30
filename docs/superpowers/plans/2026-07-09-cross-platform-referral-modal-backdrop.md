# Cross-Platform Referral Modal Backdrop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add synchronized background blur and black scrim animations behind the referral-code modal on iOS and Android.

**Architecture:** Keep the existing modal card animation. Wrap the sign-up success page content in a background layer that can be blurred, add an independent scrim layer between content and modal, and keep the modal card as the topmost layer.

**Tech Stack:** SwiftUI `blur` and animated opacity on iOS; Jetpack Compose `Modifier.blur`, `animateDpAsState`, and `animateFloatAsState` on Android.

---

### Task 1: iOS Backdrop Blur And Scrim

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/App/SignUpSuccessView.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/MavioTests/MavioUITests.swift`

- [ ] Add metrics for `referralBackdropBlurRadius = 14`, `referralBackdropScrimOpacity = 0.6`, and `referralModalAnimationDuration = 0.2`.
- [ ] Group `topContent` and `bottomContent` into one page-content layer.
- [ ] Apply `.blur(radius:)` to the page-content layer only.
- [ ] Add a black scrim layer above the blurred content and below `ReferralCodeModal`.
- [ ] Drive blur and scrim opacity from `isReferralModalPresented` using the same animation as the existing modal.
- [ ] Extend existing metric tests to assert the new constants.
- [ ] Verify with `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/MavioUITests`.

### Task 2: Android Backdrop Blur And Scrim

**Files:**
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/main/kotlin/com/mavio/android/MainActivity.kt`
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/main/kotlin/com/mavio/android/MavioUI.kt`
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/androidTest/kotlin/com/mavio/android/MavioUITest.kt`

- [ ] Add metrics for `referralBackdropBlurRadiusDp = 14` and `referralBackdropScrimOpacity = 0.6f`.
- [ ] Wrap top and bottom success content in one `Box` and apply animated `Modifier.blur`.
- [ ] Add a full-screen black scrim `Box` above the content and below `ReferralCodeModalOverlay`.
- [ ] Animate blur with `animateDpAsState` and scrim opacity with `animateFloatAsState`, using the existing `referralModalAnimationMillis`.
- [ ] Keep `ReferralCodeModalOverlay` and the modal card outside the blurred/scrimmed layer.
- [ ] Extend existing metric tests to assert the new constants.
- [ ] Verify with `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ANDROID_HOME="$HOME/Library/Android/sdk" ./gradlew :mavio-android:connectedDebugAndroidTest`.

### Self-Review

- The plan covers the requested open and close animations on both platforms.
- No extra modal layout, text, or navigation behavior changes are included.
- New parameters are explicit constants and test-covered.
