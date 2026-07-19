# Profile Delete Confirmation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Profile's system delete-account alert with the same in-app destructive confirmation style used by “Delete this clip?”.

**Architecture:** Generalize the existing clip confirmation card into a reusable destructive-confirmation view while retaining the clip-specific wrapper and behavior. Present that reusable view from `ProfileView` with the existing account title/message, a `Delete` primary action, the same blur/backdrop/card geometry, and the existing asynchronous account deletion callback.

**Tech Stack:** Swift 5, SwiftUI, XCTest, Xcode 17 / iOS Simulator

---

### Task 1: Reuse the in-app destructive confirmation for account deletion

**Files:**
- Modify: `Mavio/Features/Clips/ClipDeleteConfirmationView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Test: `MavioTests/ClipDeleteConfirmationTests.swift`
- Test: `MavioTests/MavioUITests.swift`

- [ ] **Step 1: Write failing tests for reusable confirmation content and Profile copy**

Add a test to `MavioTests/ClipDeleteConfirmationTests.swift` that constructs the wished-for reusable view and verifies its content fields:

```swift
func testDestructiveConfirmationCarriesCallerProvidedCopy() {
    let view = DestructiveConfirmationView(
        title: "Delete Account?",
        message: "This permanently deletes your account and app-owned account data.",
        confirmTitle: "Delete",
        onConfirm: {},
        onCancel: {}
    )

    XCTAssertEqual(view.title, "Delete Account?")
    XCTAssertEqual(
        view.message,
        "This permanently deletes your account and app-owned account data."
    )
    XCTAssertEqual(view.confirmTitle, "Delete")
}
```

Extend `testProfileCopyMatchesDesignSpec()` in `MavioTests/MavioUITests.swift`:

```swift
XCTAssertEqual(ProfileView.Copy.deleteAccount, "Delete Account")
XCTAssertEqual(ProfileView.Copy.deleteConfirmationTitle, "Delete Account?")
XCTAssertEqual(
    ProfileView.Copy.deleteConfirmationMessage,
    "This permanently deletes your account and app-owned account data."
)
XCTAssertEqual(ProfileView.Copy.deleteConfirmationAction, "Delete")
```

- [ ] **Step 2: Run the focused tests and verify RED**

Run:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/mavio-profile-delete-derived \
  -only-testing:MavioTests/ClipDeleteConfirmationTests/testDestructiveConfirmationCarriesCallerProvidedCopy \
  -only-testing:MavioTests/MavioUITests/testProfileCopyMatchesDesignSpec \
  CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `DestructiveConfirmationView` and `ProfileView.Copy.deleteConfirmationAction` do not exist yet.

- [ ] **Step 3: Generalize the existing confirmation card without changing clip behavior**

In `Mavio/Features/Clips/ClipDeleteConfirmationView.swift`, preserve `ClipDeleteConfirmationLayout` and replace the card body with a reusable view whose caller supplies copy and actions:

```swift
struct DestructiveConfirmationView: View {
    let title: String
    let message: String
    let confirmTitle: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(
                    MavioUI.Typography.inter(
                        ClipDeleteConfirmationLayout.titleFontSize,
                        weight: .semibold
                    )
                )
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .frame(
                    width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                    height: ClipDeleteConfirmationLayout.titleHeight
                )
                .padding(.top, ClipDeleteConfirmationLayout.contentInset)

            Text(message)
                .font(MavioUI.Typography.inter(ClipDeleteConfirmationLayout.messageFontSize))
                .foregroundStyle(ClipDeleteConfirmationLayout.secondaryLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(
                    width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                    height: ClipDeleteConfirmationLayout.messageHeight,
                    alignment: .top
                )
                .padding(.top, ClipDeleteConfirmationLayout.titleMessageGap)

            Button(action: onConfirm) {
                Text(confirmTitle)
                    .font(
                        MavioUI.Typography.inter(
                            ClipDeleteConfirmationLayout.deleteLabelFontSize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(ClipDeleteConfirmationLayout.deleteLabel)
                    .frame(height: ClipDeleteConfirmationLayout.deleteLabelHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .frame(
                width: ClipDeleteConfirmationLayout.deleteButtonSize.width,
                height: ClipDeleteConfirmationLayout.deleteButtonSize.height
            )
            .background(ClipDeleteConfirmationLayout.deleteFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: ClipDeleteConfirmationLayout.deleteButtonCornerRadius
                )
            )
            .padding(.top, ClipDeleteConfirmationLayout.messageDeleteGap)

            Button(action: onCancel) {
                Text("Cancel")
                    .font(
                        MavioUI.Typography.inter(
                            ClipDeleteConfirmationLayout.cancelLabelFontSize
                        )
                    )
                    .foregroundStyle(ClipDeleteConfirmationLayout.secondaryLabel)
                    .frame(height: ClipDeleteConfirmationLayout.cancelLabelHeight)
                    .padding(ClipDeleteConfirmationLayout.cancelHitExpansion)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .top,
                ClipDeleteConfirmationLayout.cancelLabelTopGap
                    - ClipDeleteConfirmationLayout.cancelHitExpansion
            )
        }
        .frame(
            width: ClipDeleteConfirmationLayout.cardSize.width,
            height: ClipDeleteConfirmationLayout.cardSize.height,
            alignment: .top
        )
        .background {
            RoundedRectangle(cornerRadius: ClipDeleteConfirmationLayout.cardCornerRadius)
                .fill(ClipDeleteConfirmationLayout.cardFill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: ClipDeleteConfirmationLayout.cardCornerRadius)
                .strokeBorder(
                    ClipDeleteConfirmationLayout.cardBorder,
                    lineWidth: ClipDeleteConfirmationLayout.cardBorderWidth
                )
        }
    }
}
```

Keep the existing clip API as a thin wrapper so `ClipsView` needs no behavioral change:

```swift
struct ClipDeleteConfirmationView: View {
    let request: ClipDeletionRequest
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        DestructiveConfirmationView(
            title: request.title,
            message: request.message,
            confirmTitle: "Delete",
            onConfirm: onDelete,
            onCancel: onCancel
        )
    }
}
```

- [ ] **Step 4: Present the reusable card from Profile using the clip overlay style**

In `ProfileView.Copy`, add:

```swift
static let deleteConfirmationAction = "Delete"
```

Replace Profile's system `.alert` with a `ZStack` that:

1. Keeps the existing `GeometryReader` page as its content.
2. Blurs the page by `ClipDeleteConfirmationLayout.backgroundBlurRadius` while `showsDeleteConfirmation` is true.
3. Places a full-screen `Color.black.opacity(ClipDeleteConfirmationLayout.backdropOpacity)` backdrop above the page.
4. Presents `DestructiveConfirmationView` with `Copy.deleteConfirmationTitle`, `Copy.deleteConfirmationMessage`, and `Copy.deleteConfirmationAction`.
5. On cancel, only sets `showsDeleteConfirmation = false`.
6. On confirm, guards against an in-flight account deletion, dismisses the confirmation, and launches the existing `onDeleteAccount()` callback on `@MainActor`.
7. Applies the existing clip confirmation opacity-plus-scale transition and `ClipDeleteConfirmationLayout.animationDuration` animation.

Use this exact confirmation action:

```swift
onConfirm: {
    guard !sessionState.isDeletingAccount else { return }
    showsDeleteConfirmation = false
    Task { @MainActor in await onDeleteAccount() }
}
```

Do not change account deletion networking, local cleanup, the Profile delete-account button, clip deletion behavior, layout constants, or copy beyond the new `Delete` confirmation-action constant.

- [ ] **Step 5: Run focused tests and verify GREEN**

Run the command from Step 2 again.

Expected: PASS for the new reusable-content test and Profile copy test.

- [ ] **Step 6: Run regression tests and build verification**

Run:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/mavio-profile-delete-derived \
  -only-testing:MavioTests/ClipDeleteConfirmationTests \
  -only-testing:MavioTests/MavioUITests/testProfileCopyMatchesDesignSpec \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST SUCCEEDED **` with all selected tests passing.

Then run:

```bash
xcodebuild build \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/mavio-profile-delete-derived \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 7: Commit the implementation**

```bash
git add \
  Mavio/Features/Clips/ClipDeleteConfirmationView.swift \
  Mavio/App/MainTabView.swift \
  MavioTests/ClipDeleteConfirmationTests.swift \
  MavioTests/MavioUITests.swift
git commit -m "feat: use in-app account deletion confirmation"
```

