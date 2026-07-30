# iOS Login Registration Root Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the Lanhu `登录注册` design as the SwiftUI root screen inside a navigation root.

**Architecture:** `ContentView` becomes a hidden-bar `NavigationStack` root. A new `LoginRegistrationView` contains the full-screen background, bottom-anchored layout, CTA buttons, gradient title, and logo. Layout values live in a small static metrics namespace because the requested point values are part of the page contract.

**Tech Stack:** SwiftUI, XCTest, existing `MavioUI` tokens and asset names.

---

### Task 1: Root Screen Layout

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/App/ContentView.swift`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/Mavio/App/LoginRegistrationView.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens/MavioTests/MavioUITests.swift`

- [ ] **Step 1: Add failing tests for explicit layout values and copy**

Add these tests to `MavioUITests`:

```swift
func testLoginRegistrationLayoutMatchesDesignSpec() {
    XCTAssertEqual(LoginRegistrationView.Metrics.horizontalButtonInset, 24)
    XCTAssertEqual(LoginRegistrationView.Metrics.horizontalTextInset, 32)
    XCTAssertEqual(LoginRegistrationView.Metrics.buttonHeight, 56)
    XCTAssertEqual(LoginRegistrationView.Metrics.loginBottomSpacing, 40)
    XCTAssertEqual(LoginRegistrationView.Metrics.buttonSpacing, 16)
    XCTAssertEqual(LoginRegistrationView.Metrics.secondaryBottomSpacing, 32)
    XCTAssertEqual(LoginRegistrationView.Metrics.titleBottomSpacing, 14)
    XCTAssertEqual(LoginRegistrationView.Metrics.logoBottomSpacing, 36)
    XCTAssertEqual(LoginRegistrationView.Metrics.logoSize, 84)
}

func testLoginRegistrationCopyMatchesDesignSpec() {
    XCTAssertEqual(LoginRegistrationView.Copy.title, "Skip the dead time.\nReview every clip faster.")
    XCTAssertEqual(
        LoginRegistrationView.Copy.subtitle,
        "Turn long tennis videos into easy-to-review clips, automatically."
    )
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/MavioUITests
```

Expected: fail because `LoginRegistrationView` does not exist.

- [ ] **Step 3: Implement the SwiftUI root screen**

Replace `ContentView.swift` with:

```swift
import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            LoginRegistrationView()
                .navigationBarHidden(true)
        }
    }
}
```

Create `LoginRegistrationView.swift` with:

```swift
import SwiftUI

struct LoginRegistrationView: View {
    enum Metrics {
        static let horizontalButtonInset: CGFloat = 24
        static let horizontalTextInset: CGFloat = 32
        static let buttonHeight: CGFloat = 56
        static let loginBottomSpacing: CGFloat = 40
        static let buttonSpacing: CGFloat = 16
        static let secondaryBottomSpacing: CGFloat = 32
        static let titleBottomSpacing: CGFloat = 14
        static let logoBottomSpacing: CGFloat = 36
        static let logoSize: CGFloat = 84
        static let primaryButtonShadowRadius: CGFloat = 32
        static let primaryButtonShadowYOffset: CGFloat = 10
    }

    var body: some View {
        ZStack {
            MavioUI.Colors.background
                .ignoresSafeArea()

            Image(MavioUI.Assets.loginRegistrationBackground)
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)

                Image(MavioUI.Assets.logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.logoSize, height: Metrics.logoSize)
                    .padding(.leading, Metrics.horizontalTextInset)
                    .padding(.bottom, Metrics.logoBottomSpacing)

                GradientTitle("Skip the dead time.\nReview every clip faster.")
                    .padding(.horizontal, Metrics.horizontalTextInset)
                    .padding(.bottom, Metrics.titleBottomSpacing)

                Text("Turn long tennis videos into easy-to-review clips, automatically.")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                    .foregroundStyle(MavioUI.Colors.textPrimary.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Metrics.horizontalTextInset)
                    .padding(.bottom, Metrics.secondaryBottomSpacing)

                LoginRegistrationButton(
                    title: "Sign up",
                    foreground: MavioUI.Colors.buttonText,
                    background: MavioUI.Colors.primary,
                    showsBorder: false,
                    showsShadow: true
                )
                .padding(.horizontal, Metrics.horizontalButtonInset)
                .padding(.bottom, Metrics.buttonSpacing)

                LoginRegistrationButton(
                    title: "Log in",
                    foreground: MavioUI.Colors.textPrimary,
                    background: MavioUI.Colors.inputFill,
                    showsBorder: true,
                    showsShadow: false
                )
                .padding(.horizontal, Metrics.horizontalButtonInset)
                .padding(.bottom, Metrics.loginBottomSpacing)
            }
        }
        .background(MavioUI.Colors.background)
        .ignoresSafeArea()
    }
}
```

- [ ] **Step 4: Add private helper views in the same file**

Append:

```swift
private struct LoginRegistrationButton: View {
    let title: String
    let foreground: Color
    let background: Color
    let showsBorder: Bool
    let showsShadow: Bool

    var body: some View {
        Text(title)
            .font(MavioUI.Typography.inter(MavioUI.Typography.Size.callout, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: LoginRegistrationView.Metrics.buttonHeight)
            .background(background)
            .overlay {
                if showsBorder {
                    Rectangle()
                        .stroke(MavioUI.Colors.textPrimary.opacity(MavioUI.Colors.inputStrokeOpacity), lineWidth: 1)
                }
            }
            .shadow(
                color: showsShadow ? MavioUI.Colors.primary.opacity(0.14) : .clear,
                radius: LoginRegistrationView.Metrics.primaryButtonShadowRadius,
                x: 0,
                y: LoginRegistrationView.Metrics.primaryButtonShadowYOffset
            )
    }
}

private struct GradientTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        LinearGradient(
            colors: [MavioUI.Colors.textPrimary, MavioUI.Colors.textPrimary.opacity(0.5)],
            startPoint: .leading,
            endPoint: .trailing
        )
        .mask {
            Text(text)
                .font(MavioUI.Typography.sansation(MavioUI.Typography.Size.display, weight: .bold))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 58, alignment: .leading)
    }
}
```

- [ ] **Step 5: Run verification**

Run:

```bash
git diff --check
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/MavioUITests
```

Expected: `git diff --check` exits 0 and all `MavioUITests` pass.
