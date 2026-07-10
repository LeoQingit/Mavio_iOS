# iOS Profile Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the iOS SwiftUI Profile tab page from the Lanhu/Profile spec and user-supplied measurements.

**Architecture:** Keep the existing `MainTabView` as the tab controller and replace the placeholder `ProfileRootView` with a structured SwiftUI Profile implementation. Reuse existing design tokens and image assets, add only the missing `icon_copy` and `icon_logout` assets. Cards and logout button are responsive: full available width with 24pt horizontal screen insets, not fixed 327pt.

**Tech Stack:** SwiftUI, Xcode asset catalogs, existing `MavioUI` design tokens, XCTest UI construction/token tests.

---

### Task 1: Add Profile Assets

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/Assets.xcassets/icon_copy.imageset/Contents.json`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/Assets.xcassets/icon_logout.imageset/Contents.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/Design/MavioUI.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/MavioTests/MavioUITests.swift`

- [ ] **Step 1: Copy icon files**

Copy `/Users/leoqin/Downloads/Frame_slices-2/Frame*.png` into `icon_copy.imageset` as:

```text
icon_copy.png
icon_copy@2x.png
icon_copy@3x.png
```

Copy `/Users/leoqin/Downloads/Frame_slices-3/Frame*.png` into `icon_logout.imageset` as:

```text
icon_logout.png
icon_logout@2x.png
icon_logout@3x.png
```

- [ ] **Step 2: Add asset catalog metadata**

Use the same `Contents.json` shape as existing image sets:

```json
{
  "images" : [
    {
      "filename" : "icon_copy.png",
      "idiom" : "universal",
      "scale" : "1x"
    },
    {
      "filename" : "icon_copy@2x.png",
      "idiom" : "universal",
      "scale" : "2x"
    },
    {
      "filename" : "icon_copy@3x.png",
      "idiom" : "universal",
      "scale" : "3x"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
```

`icon_logout` uses the same JSON with logout filenames.

- [ ] **Step 3: Declare reusable asset constants**

Add to `MavioUI.Assets`:

```swift
static let iconCopy = "icon_copy"
static let iconLogout = "icon_logout"
```

- [ ] **Step 4: Update asset tests**

Add both constants to `designAssetNames` and `testDesignAssetsAreNamedForReuse()`.

- [ ] **Step 5: Run focused asset test**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/MavioUITests/testDesignAssetsAreBundled
```

Expected: test passes.

### Task 2: Implement Profile SwiftUI Layout

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/App/MainTabView.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/MavioTests/MavioUITests.swift`

- [ ] **Step 1: Replace placeholder ProfileRootView**

Replace the current placeholder with a real `ProfileRootView` containing nested components:

```swift
private struct ProfileRootView: View {
    var body: some View {
        ProfileView()
    }
}
```

Implement `ProfileView` in the same file unless file size becomes difficult to read. This avoids pbxproj churn while current worktree has many untracked Swift files.

- [ ] **Step 2: Define Profile metrics and copy**

Use explicit constants from the user spec, including:

```swift
enum Metrics {
    static let horizontalPadding: CGFloat = 24
    static let headerTopPadding: CGFloat = 24
    static let avatarOuterSize: CGFloat = 48
    static let avatarInnerSize: CGFloat = 40
    static let avatarStrokeWidth: CGFloat = 1
    static let headerTextLeadingPadding: CGFloat = 12
    static let betaIconSize: CGFloat = 12
    static let betaIconTextSpacing: CGFloat = 4
    static let statsTopPadding: CGFloat = 24
    static let cardCornerRadius: CGFloat = 12
    static let statsCardHeight: CGFloat = 84
    static let cardSpacing: CGFloat = 12
    static let creditsTopContentPadding: CGFloat = 18
    static let creditsHorizontalContentPadding: CGFloat = 16
    static let inviteCardTopPadding: CGFloat = 18
    static let inviteCardHeight: CGFloat = 68
    static let inviteCardCornerRadius: CGFloat = 12
    static let creditsDescriptionTopPadding: CGFloat = 12
    static let creditsBottomPadding: CGFloat = 16
    static let settingsCardHeight: CGFloat = 116
    static let settingsRowHeight: CGFloat = 58
    static let settingsIconContainerSize: CGFloat = 30
    static let settingsIconSize: CGFloat = 18
    static let settingsIconTitleSpacing: CGFloat = 12
    static let disclosureSize: CGFloat = 14
    static let logoutButtonHeight: CGFloat = 48
    static let logoutIconSize: CGFloat = 16
    static let logoutIconTextSpacing: CGFloat = 6
    static let tabBarBottomPadding: CGFloat = 76
}
```

Use copy:

```swift
enum Copy {
    static let avatarInitial = "V"
    static let username = "@Volosophy"
    static let betaMember = "Beta Member"
    static let sessionsValue = "18"
    static let sessionsLabel = "Sessions"
    static let clipsValue = "642"
    static let clipsLabel = "Clips made"
    static let reviewValue = "11.6h"
    static let reviewLabel = "Review saved"
    static let creditsTitle = "Your Credits"
    static let creditsValue = "8512"
    static let inviteLabel = "INVITE CODE"
    static let inviteCode = "K27P2M"
    static let copy = "Copy"
    static let creditsDescription = "Earn 100 credits for every friend who joins with your code."
    static let highlightedCreditsText = "100 credits"
    static let recordingTips = "Recording tips"
    static let about = "About Volosophy"
    static let version = "v0.1"
    static let logout = "Log out"
}
```

- [ ] **Step 3: Build header**

Header is an `HStack` aligned center:

```swift
HStack(spacing: Metrics.headerTextLeadingPadding) {
    avatar
    VStack(alignment: .leading, spacing: 4) {
        Text(Copy.username)
        HStack(spacing: Metrics.betaIconTextSpacing) {
            Image(MavioUI.Assets.iconBetaMember)
            Text(Copy.betaMember)
        }
    }
}
.padding(.horizontal, Metrics.horizontalPadding)
.padding(.top, geometry.safeAreaInsets.top + Metrics.headerTopPadding)
```

The avatar uses an outer stroked circle and a centered inner green circle.

- [ ] **Step 4: Build reusable gradient card background**

Create `ProfileCardBackground` that fills with `Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.9)` and overlays a gradient stroke equivalent to white 5% to transparent.

- [ ] **Step 5: Build stats card**

Use three equal-width columns. Each column centers value+label. Dividers have width 1pt, height 30pt, color `Color(red: 0.13, green: 0.13, blue: 0.14)`.

- [ ] **Step 6: Build dynamic credits card**

Use a `VStack` with internal padding. The card has no fixed height. The invite card remains 68pt tall and is inset 16pt from the Credits parent card on both horizontal sides, so on a 375pt screen it resolves to 295pt wide (`375 - 24 - 24 - 16 - 16`). The description text wraps naturally; bottom padding stays 16pt.

- [ ] **Step 7: Build settings card**

Use a fixed 116pt card with two 58pt rows. Divider starts at title leading edge and ends at disclosure right edge.

- [ ] **Step 8: Build logout button**

Use full-width responsive button with 24pt screen insets and height 48pt. Center `icon_logout` plus text with 6pt spacing.

- [ ] **Step 9: Reserve bottom tabbar space**

In the Profile scroll/content stack, pad bottom by `Metrics.tabBarBottomPadding` so content does not sit under the custom tabbar.

### Task 3: Verify and Review

**Files:**
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/MavioTests/MavioUITests.swift`

- [ ] **Step 1: Add Profile metric and copy tests**

Add tests that assert the exact constants above, including responsive horizontal padding `24` rather than fixed card width `327`.

- [ ] **Step 2: Add hosting construction test**

Extend `testMainViewsLoadInHostingController()`:

```swift
XCTAssertNotNil(UIHostingController(rootView: MainTabView()).view)
```

MainTabView already loads ProfileRootView when switching tabs; direct access remains private.

- [ ] **Step 3: Run tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/MavioUITests
```

Expected: all `MavioUITests` pass.

- [ ] **Step 4: Manual visual launch**

Run the app on simulator or connected device and open Profile tab. Check:

- Cards and logout are screen width minus 48pt.
- Credits card grows if description wraps to two lines.
- Header starts 24pt below top safe area.
- Tabbar remains visible and not overlapped.
