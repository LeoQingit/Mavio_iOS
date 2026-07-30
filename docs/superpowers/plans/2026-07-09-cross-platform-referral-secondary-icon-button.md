# Cross-Platform Referral Secondary Icon Button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Convert the sign-up-success `Enter referral code` action on iOS and Android into a reusable secondary icon button matching the sign-up social-button visual style.

**Architecture:** Add a platform-native reusable secondary icon button component on each platform, then use it from the sign-up-success screen. Keep design measurements in existing token objects/tests so later screens can reuse the component without copying style code.

**Tech Stack:** SwiftUI, XCTest, Kotlin, Jetpack Compose, Android instrumented Compose tests.

---

### Task 1: iOS Secondary Icon Button

**Files:**
- Modify: `Mavio/Design/MavioButtons.swift`
- Modify: `Mavio/App/SignUpSuccessView.swift`
- Modify: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Add a reusable SwiftUI component**

Add `MavioSecondaryIconButton` to `MavioButtons.swift`. It should accept `title`, `iconName`, `iconSize`, `iconTextSpacing`, `height`, `cornerRadius`, and `action`. The visual style is `inputFill` background, `inputStroke` 1pt border, Inter regular 15pt text, white text, and centered icon+text content.

- [ ] **Step 2: Update sign-up-success metrics**

In `SignUpSuccessView.Metrics`, set:

```swift
static let referralButtonBottomPadding: CGFloat = 32
static let referralButtonTopPadding: CGFloat = 12
static let referralButtonHeight: CGFloat = 56
static let referralButtonCornerRadius: CGFloat = 32
static let referralButtonIconSize: CGFloat = 16
static let referralButtonIconTextSpacing: CGFloat = 12
```

Remove reliance on the old `bottomButtonBottomPadding` and `getStartedBottomPadding` values for this bottom pair. `Get started` should sit 12pt above the referral button; the referral button should sit 32pt above the bottom safe area.

- [ ] **Step 3: Use the reusable button**

Replace the old plain `referralButton` HStack with:

```swift
MavioSecondaryIconButton(
    title: Copy.enterReferralCode,
    iconName: MavioUI.Assets.iconGift,
    iconSize: Metrics.referralButtonIconSize,
    iconTextSpacing: Metrics.referralButtonIconTextSpacing,
    height: Metrics.referralButtonHeight,
    cornerRadius: Metrics.referralButtonCornerRadius,
    action: presentReferralModal
)
```

- [ ] **Step 4: Update tests**

Update `testSignUpSuccessMetricsMatchDesignSpec()` for the new bottom spacing, button height, corner radius, icon size, and icon/text spacing.

### Task 2: Android Secondary Icon Button

**Files:**
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/main/kotlin/com/mavio/android/MavioUI.kt`
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/main/kotlin/com/mavio/android/MainActivity.kt`
- Modify: `/Users/leoqin/.config/superpowers/worktrees/mavio_android/android-ui-design-tokens/mavio-android/src/androidTest/kotlin/com/mavio/android/MavioUITest.kt`

- [ ] **Step 1: Update Android metrics**

In `MavioUI.Metrics.SignUpSuccess`, set/add:

```kotlin
const val referralButtonBottomPaddingDp = 32
const val referralButtonTopPaddingDp = 12
const val referralButtonHeightDp = 56
const val referralButtonCornerRadiusDp = 32
const val referralIconSizeDp = 16
const val referralIconTextGapDp = 12
```

- [ ] **Step 2: Add a reusable Compose component**

Create `MavioSecondaryIconButton` near the existing button composables. It should accept `text`, `icon`, `modifier`, `cornerRadius`, `iconSize`, `iconTextGap`, and `onClick`. It should use `inputFill`, `inputStroke`, a 1dp border, Inter regular 15sp text, centered icon+text content, and `Role.Button`.

- [ ] **Step 3: Use the reusable button**

Update `ReferralCodeButton` to call `MavioSecondaryIconButton` with `MavioUI.Images.iconGift`, `MavioUI.Copy.SignUpSuccess.enterReferralCode`, and the sign-up-success referral metrics.

Update the sign-up-success bottom column so the referral button has 12dp top spacing from `Get started` and 32dp bottom spacing from the navigation safe area. Keep horizontal padding at 24dp.

- [ ] **Step 4: Update tests**

Update `signUpSuccessCopyAndMetricsMatchDesignSpec()` to assert the new referral button metrics and add assertions for the new corner radius/top/bottom spacing constants.

### Task 3: Verify

**Files:**
- Verify iOS files from Task 1.
- Verify Android files from Task 2.

- [ ] **Step 1: Run iOS tests**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/MavioUITests
```

Expected: `TEST SUCCEEDED`.

- [ ] **Step 2: Run Android build**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ANDROID_HOME="$HOME/Library/Android/sdk" ./gradlew :mavio-android:assembleDebug
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 3: Run Android instrumented tests**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ANDROID_HOME="$HOME/Library/Android/sdk" ./gradlew :mavio-android:connectedDebugAndroidTest
```

Expected: `BUILD SUCCESSFUL` when an emulator/device is connected.

- [ ] **Step 4: Run whitespace checks**

Run `git diff --check` in both worktrees. Expected: no output.
