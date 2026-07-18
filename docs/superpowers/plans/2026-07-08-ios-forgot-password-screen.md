# iOS Forgot Password Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the iOS forgot password screen and navigate to it from the login page.

**Architecture:** Reuse the existing SwiftUI auth flow in `codex/ui-design-tokens`. `LoginView` keeps the login layout and changes only the forgot password action to a `NavigationLink`; `ForgotPasswordView` mirrors the login layout with one email input and one primary action.

**Tech Stack:** SwiftUI, Xcode project file-system synchronized groups, XCTest source-level design assertions.

---

### Task 1: Forgot Password SwiftUI Page

**Files:**
- Create: `Mavio/App/ForgotPasswordView.swift`
- Modify: `Mavio/App/LoginView.swift`
- Modify: `MavioTests/MavioUITests.swift`

- [ ] Add `ForgotPasswordView` with title `Reset your password`, subtitle `Enter your email and we'll send a reset link. `, one Email input, and a `Send Reset Link` primary button.
- [ ] Change `LoginView` forgot password button to navigate to `ForgotPasswordView`.
- [ ] Reuse `LoginInputField` by making it module-internal instead of file-private.
- [ ] Add XCTest assertions for forgot password metrics and copy.
- [ ] Verify with `xcodebuild build` and `xcodebuild test -only-testing:MavioTests/MavioUITests`.
