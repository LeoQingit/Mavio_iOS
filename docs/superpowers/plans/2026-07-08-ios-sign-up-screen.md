# iOS Sign Up Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the iOS SwiftUI sign-up screen from the Lanhu registration design and connect it from the existing login-registration root screen.

**Architecture:** Add a dedicated `SignUpView` for the registration form. Extract the green filled button into a reusable SwiftUI component for both the landing sign-up CTA and the create-account button. Keep design constants on the view metrics and reusable assets on `MavioUI.Assets`.

**Tech Stack:** SwiftUI, Xcode asset catalogs, XCTest.

---

### Task 1: Reusable Primary Button

**Files:**
- Create: `Mavio/Design/MavioButtons.swift`
- Modify: `Mavio/App/LoginRegistrationView.swift`

- [ ] Add `MavioPrimaryButtonContent` with the existing green fill, 30pt rounded corner by default, Inter semibold 15pt title, `MavioUI.Colors.primary`, `MavioUI.Colors.buttonText`, and existing green shadow.
- [ ] Replace the landing screen `Sign up` label body with `NavigationLink(destination: SignUpView())` using `MavioPrimaryButtonContent(title: "Sign up")`.
- [ ] Keep the existing `Log in` outlined button unchanged.

### Task 2: Sign-Up Screen

**Files:**
- Create: `Mavio/App/SignUpView.swift`

- [ ] Build a full-screen SwiftUI view with `MavioUI.Colors.background.ignoresSafeArea()`.
- [ ] Hide the system navigation bar and draw a transparent custom navigation area.
- [ ] Add a 44pt back button containing `MavioUI.Assets.iconNavBack` at 18x18pt; top padding is safe-area top plus 24pt.
- [ ] Add the title `Sign up to Volosophy` 32pt below the back button, 32pt from the leading edge, Sansation regular 24pt, primary green.
- [ ] Add username, email, and password input rows with 32pt horizontal margins, 56pt height, 32pt corner radius, input fill, 1pt white 5% stroke, leading icons, and placeholder styling.
- [ ] Add password visibility state toggled by a 16pt `icon_password_hidden` trailing button.
- [ ] Add the attributed privacy text with highlighted underlined `Terms & Conditions` and `Privacy Policy`.
- [ ] Add `Create account` with the reusable primary button, then centered `or`, then the Apple sign-up outlined button with `logo_apple`.

### Task 3: Tests

**Files:**
- Modify: `MavioTests/MavioUITests.swift`

- [ ] Assert new sign-up copy and metrics match the design spec.
- [ ] Assert all new image assets are bundled.
- [ ] Run `git diff --check`.
- [ ] Run `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/MavioUITests`.
