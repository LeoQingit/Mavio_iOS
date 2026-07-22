# Cross-Platform Back Navigation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Match the authentication back buttons to the approved Lanhu layout while moving every implemented non-authentication back navigation control to the separately supplied 20 pt/dp asset on iOS and Android.

**Architecture:** Keep the existing `icon_nav_back` resource exclusively for sign-up, login, and forgot-password. Add a distinct `icon_nav_back_navigation` resource for non-authentication navigation; authentication controls receive their circular treatment locally, while existing non-auth navigation hit areas and placement remain unchanged. On iOS, one shared stack-root installer restores the native interactive-pop gesture for hidden navigation bars.

**Tech Stack:** SwiftUI/XCTest/Xcode asset catalogs; Kotlin/Jetpack Compose/AndroidX Compose Test/Android drawable resources

## Global Constraints

- Sign-up, login, and forgot-password keep the existing authentication back-icon asset unchanged.
- Authentication icon size is 18 pt/dp inside a 44 pt/dp circular container.
- Authentication container fill is `rgba(20, 20, 26, 1)` / `#14141A`.
- Authentication container leading edge is 32 pt/dp from the screen edge.
- Authentication container top edge is 24 pt/dp below the top safe-area inset.
- Every implemented non-authentication back navigation control uses a separately named asset copied from `/Users/leoqin/Downloads/Frame_slices-7/` and renders it at 20 pt/dp.
- Existing non-authentication hit areas, navigation placement, and background treatment remain unchanged.
- Do not overwrite, rename, or repurpose the existing `icon_nav_back` asset.
- Preserve all unrelated and pre-existing worktree changes.
- Install the shared iOS interactive-back behavior on the Authentication, Home,
  and Profile `NavigationStack` roots; begin only when the UIKit stack depth is
  greater than one and preserve feature-specific pop gates.

---

### Task 1: iOS back navigation

**Files:**
- Create: `Mavio/Assets.xcassets/icon_nav_back_navigation.imageset/Contents.json`
- Create: `Mavio/Assets.xcassets/icon_nav_back_navigation.imageset/icon_nav_back_navigation.png`
- Create: `Mavio/Assets.xcassets/icon_nav_back_navigation.imageset/icon_nav_back_navigation@2x.png`
- Create: `Mavio/Assets.xcassets/icon_nav_back_navigation.imageset/icon_nav_back_navigation@3x.png`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `Mavio/App/SignUpView.swift`
- Modify: `Mavio/App/LoginView.swift`
- Modify: `Mavio/App/ForgotPasswordView.swift`
- Create: `Mavio/App/InteractiveSwipeBack.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Analysis/VideoPickerView.swift`
- Modify: `Mavio/Features/Analysis/UploadAnalysisView.swift`
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Modify: `Mavio/Features/Recording/RecordingGuideView.swift`
- Modify: `Mavio/Features/Recording/RecordingGuideLayout.swift`
- Test: `MavioTests/MavioUITests.swift`
- Test: `MavioTests/RecordingProjectConfigurationTests.swift`
- Test: `MavioTests/RecordingGuideLayoutTests.swift`

**Interfaces:**
- Consumes: the unchanged `MavioUI.Assets.iconNavBack` authentication resource and `MavioUI.Colors.inputFill` (`#14141A`).
- Produces: `MavioUI.Assets.iconNavBackNavigation == "icon_nav_back_navigation"` and `RecordingGuideLayout.backIconSize == 20`.

- [ ] **Step 1: Update tests first**

Add assertions equivalent to:

```swift
XCTAssertEqual(SignUpView.Metrics.backButtonTopPadding, 24)
XCTAssertEqual(LoginView.Metrics.backButtonTopPadding, 24)
XCTAssertEqual(ForgotPasswordView.Metrics.backButtonTopPadding, 24)
XCTAssertEqual(SignUpView.Metrics.backIconSize, 18)
XCTAssertEqual(SignUpView.Metrics.backButtonSize, 44)
XCTAssertEqual(SignUpView.Metrics.backButtonLeading, 32)
XCTAssertEqual(MavioUI.Assets.iconNavBack, "icon_nav_back")
XCTAssertEqual(MavioUI.Assets.iconNavBackNavigation, "icon_nav_back_navigation")
XCTAssertNotEqual(MavioUI.Assets.iconNavBack, MavioUI.Assets.iconNavBackNavigation)
XCTAssertEqual(UIImage(named: MavioUI.Assets.iconNavBackNavigation)?.size, CGSize(width: 20, height: 20))
XCTAssertEqual(VideoPickerView.Metrics.backIconSize, 20)
XCTAssertEqual(UploadAnalysisView.Metrics.backIconSize, 20)
XCTAssertEqual(ClipsMetrics.backIconSize, 20)
XCTAssertEqual(RecordingGuideLayout.backIconSize, 20)
```

Update the recording resource inventory to require `icon_nav_back_navigation` at 20×20 without removing the existing `recording_guide_back` inventory entry.

- [ ] **Step 2: Run focused tests and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/MavioUITests \
  -only-testing:MavioTests/RecordingProjectConfigurationTests \
  -only-testing:MavioTests/RecordingGuideLayoutTests
```

Expected: failures for the old `0` top padding and missing new resource/token/back icon metric.

- [ ] **Step 3: Add the separate supplied resource**

Copy the exact supplied files as follows and add a standard universal asset-catalog `Contents.json`:

```text
Frame.png    -> icon_nav_back_navigation.png
Frame@2x.png -> icon_nav_back_navigation@2x.png
Frame@3x.png -> icon_nav_back_navigation@3x.png
```

Add only this token:

```swift
static let iconNavBackNavigation = "icon_nav_back_navigation"
```

Do not modify the existing `icon_nav_back.imageset` files.

- [ ] **Step 4: Apply authentication presentation**

Set sign-up and login `backButtonTopPadding` to `24`; forgot-password continues to inherit login metrics. Keep the existing `Image(MavioUI.Assets.iconNavBack)` at 18×18 and add the circular fill inside the 44×44 label:

```swift
.frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
.background(MavioUI.Colors.inputFill, in: Circle())
```

- [ ] **Step 5: Switch every implemented non-auth back control**

Use `MavioUI.Assets.iconNavBackNavigation` at 20×20 in:

```text
VideoPickerView
UploadAnalysisView
ClipsView
RecordingGuideView
```

Introduce `RecordingGuideLayout.backIconSize = 20` for only the back button. Do not change `RecordingGuideLayout.navigationIconSize`, because it also sizes forward/primary recording controls.

- [ ] **Step 6: Verify GREEN and commit**

Before the focused run, add a source/host regression proving the three stack
roots install `interactiveSwipeBack()` and that the installer refuses to begin
at root depth.

Run the focused command from Step 2 and then:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests
```

Expected: both commands succeed. Stage only Task 1 files and commit with `fix(ios): align back navigation assets`.

---

### Task 2: Android back navigation

**Files:**
- Create: `mavio-android/src/main/res/drawable-mdpi/icon_nav_back_navigation.png`
- Create: `mavio-android/src/main/res/drawable-xhdpi/icon_nav_back_navigation.png`
- Create: `mavio-android/src/main/res/drawable-xxhdpi/icon_nav_back_navigation.png`
- Modify: `mavio-android/src/main/kotlin/com/mavio/android/MavioUI.kt`
- Modify: `mavio-android/src/main/kotlin/com/mavio/android/MainActivity.kt`
- Test: `mavio-android/src/androidTest/kotlin/com/mavio/android/MavioUITest.kt`

**Interfaces:**
- Consumes: unchanged `MavioUI.Images.iconNavBack`, existing `MavioUI.Colors.inputFill == 0xFF14141A`, and Compose `statusBarsPadding()`.
- Produces: `MavioUI.Images.iconNavBackNavigation == R.drawable.icon_nav_back_navigation` for future/current non-auth navigation. The current Android UI has no implemented non-auth back-navigation screen, so no speculative screen is added.

- [ ] **Step 1: Update tests first**

Add assertions equivalent to:

```kotlin
assertEquals(R.drawable.icon_nav_back, MavioUI.Images.iconNavBack)
assertEquals(R.drawable.icon_nav_back_navigation, MavioUI.Images.iconNavBackNavigation)
assertNotEquals(MavioUI.Images.iconNavBack, MavioUI.Images.iconNavBackNavigation)
assertEquals(24, MavioUI.Metrics.SignUp.backButtonTopPaddingDp)
assertEquals(24, MavioUI.Metrics.Login.backButtonTopPaddingDp)
assertEquals(24, MavioUI.Metrics.ForgotPassword.backButtonTopPaddingDp)
assertEquals(18, MavioUI.Metrics.SignUp.backIconSizeDp)
assertEquals(18, MavioUI.Metrics.Login.backIconSizeDp)
assertEquals(44, MavioUI.Metrics.SignUp.backButtonSizeDp)
assertEquals(32, MavioUI.Metrics.SignUp.horizontalPaddingDp)
assertEquals(0xFF14141A.toInt(), MavioUI.Colors.inputFill)
```

- [ ] **Step 2: Run Compose tests and verify RED**

Run:

```bash
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
./gradlew :mavio-android:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.mavio.android.MavioUITest
```

Expected: failure for missing `SignUp.backButtonTopPaddingDp` and missing `iconNavBackNavigation`.

- [ ] **Step 3: Add the separate supplied resource**

Copy the exact supplied files without modifying the existing `icon_nav_back` resources:

```text
Frame.png    -> drawable-mdpi/icon_nav_back_navigation.png
Frame@2x.png -> drawable-xhdpi/icon_nav_back_navigation.png
Frame@3x.png -> drawable-xxhdpi/icon_nav_back_navigation.png
```

Add:

```kotlin
val iconNavBackNavigation: Int = R.drawable.icon_nav_back_navigation
```

- [ ] **Step 4: Apply authentication presentation**

Add `SignUp.backButtonTopPaddingDp = 24` and apply it above the sign-up back button. Login and forgot-password retain/inherit their existing 24 dp top padding. Keep all three using `MavioUI.Images.iconNavBack` at 18 dp and add:

```kotlin
.background(colorToken(MavioUI.Colors.inputFill), CircleShape)
```

to each 44 dp back-button container. Preserve the existing 32 dp horizontal placement.

- [ ] **Step 5: Verify GREEN without staging unrelated work**

Run the Step 2 command and then:

```bash
./gradlew :mavio-android:assembleDebug
```

Expected: both commands succeed. The `mavio-android/` directory was already untracked before this task; do not commit, stage, remove, or rewrite unrelated pre-existing Android work. Report the exact task files changed instead.
