# iOS UI Design Tokens Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add reusable SwiftUI constants for the approved Volosophy/Mavio UI design colors and typography.

**Architecture:** Add one small app-target namespace, `MavioUI`, with nested color and typography constants. Tests assert raw hex, opacity, font names, and font sizes so future edits cannot silently drift from the design spec.

**Tech Stack:** Swift, SwiftUI, XCTest, Xcode file-system-synchronized groups.

---

### Task 1: Add UI Tokens

**Files:**
- Create: `Mavio/Design/MavioUI.swift`
- Create: `MavioTests/MavioUITests.swift`

- [x] **Step 1: Write the failing test**

```swift
import XCTest
@testable import Mavio

final class MavioUITests: XCTestCase {
    func testColorTokensMatchDesignSpec() {
        XCTAssertEqual(MavioUI.Colors.primaryHex, 0xCBFF3D)
        XCTAssertEqual(MavioUI.Colors.backgroundHex, 0x0C0C10)
        XCTAssertEqual(MavioUI.Colors.inputFillHex, 0x14141A)
        XCTAssertEqual(MavioUI.Colors.inputStrokeOpacity, 0.05)
        XCTAssertEqual(MavioUI.Colors.textPrimaryHex, 0xFFFFFF)
        XCTAssertEqual(MavioUI.Colors.textSecondaryHex, 0x727285)
        XCTAssertEqual(MavioUI.Colors.buttonTextHex, 0x1D1D1D)
        XCTAssertEqual(MavioUI.Colors.cardBackgroundHex, 0x15171D)
        XCTAssertEqual(MavioUI.Colors.dataHex, 0x627548)
    }

    func testTypographyTokensMatchDesignSpec() {
        XCTAssertEqual(MavioUI.Typography.FontName.inter, "Inter")
        XCTAssertEqual(MavioUI.Typography.FontName.sansation, "Sansation")
        XCTAssertEqual(MavioUI.Typography.Size.display, 26)
        XCTAssertEqual(MavioUI.Typography.Size.title, 24)
        XCTAssertEqual(MavioUI.Typography.Size.body, 16)
        XCTAssertEqual(MavioUI.Typography.Size.callout, 15)
        XCTAssertEqual(MavioUI.Typography.Size.subheadline, 14)
        XCTAssertEqual(MavioUI.Typography.Size.footnote, 13)
        XCTAssertEqual(MavioUI.Typography.Size.caption, 12)
        XCTAssertEqual(MavioUI.Typography.Size.captionSmall, 11)
    }
}
```

- [x] **Step 2: Run test to verify it fails**

Run: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/MavioUITests`

Expected: FAIL because `MavioUI` does not exist.

- [x] **Step 3: Write minimal implementation**

Create `Mavio/Design/MavioUI.swift` with `MavioUI.Colors` and `MavioUI.Typography` constants plus a private `Color(hex:opacity:)` helper.

- [x] **Step 4: Run test to verify it passes**

Run the same `xcodebuild test` command.

Expected: PASS for `MavioUITests`.

- [x] **Step 5: Run app test/build verification**

Run: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/MavioUITests`

Expected: PASS.
