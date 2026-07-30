# Clip Delete Confirmation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Require a Lanhu-matched confirmation before single and bulk clip deletion.

**Architecture:** Keep `ClipsFeatureModel` as the owner of a captured pending deletion request. Existing single-delete, bulk-delete, retry, partial-success, persistence, and row-removal code remains unchanged behind a new confirm boundary. `ClipsView` renders a focused SwiftUI overlay above the blurred and masked Clips page, while model-derived blocking state prevents navigation or background interaction during presentation and dismissal.

**Tech Stack:** Swift 6, SwiftUI, Observation, AVFoundation, XCTest, `xcodebuild`, `xcrun devicectl`.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on branch `codex/ui-design-tokens`.
- Treat `docs/superpowers/specs/2026-07-13-clip-delete-confirmation-design.md` as the visual and behavioral authority.
- Preserve all existing dirty files and untracked assets. Do not revert, overwrite, or stage unrelated changes.
- Do not alter network behavior, Android code, clip download/stitching behavior, playback speed UI, or existing deletion failure/retry alerts.
- A multi-selection containing one clip uses singular copy but still executes the existing bulk deletion path.
- Retries after a failed deletion do not ask for confirmation again.
- Use the existing `0.2s easeInOut` motion convention and do not introduce dependencies or image assets.
- Use test-first development for request semantics and confirmed geometry, then verify the integrated app on simulator and the configured physical device.

---

### Task 1: Specify Deletion Request Semantics and Layout Constants

**Files:**
- Create: `MavioTests/ClipDeleteConfirmationTests.swift`
- Test: `MavioTests/ClipDeleteConfirmationTests.swift`

**Interfaces:**
- `ClipDeletionRequest.single(UUID)`
- `ClipDeletionRequest.bulk([UUID])`
- `title`, `message`, `clipIDs`, `id`
- `ClipDeleteConfirmationLayout` geometry, color-alpha, blur, scale, and duration constants

- [x] **Step 1: Add failing request-copy tests**

Add tests asserting that single and one-item bulk requests use `Delete this clip?` and `This clip will be permanently removed from this session.`, while a two-item bulk request uses the plural copy. Assert that ordered bulk IDs are preserved.

- [x] **Step 2: Add failing geometry tests**

Assert the confirmed card size `283 x 226`, card radius `24`, border `1`, content inset `24`, Delete button `235 x 52` with radius `26`, blur `8`, mask opacity `0.6`, initial scale `0.96`, and animation duration `0.2`.

- [x] **Step 3: Run focused tests and verify RED**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/MavioClipDeleteConfirmationTDD \
  test \
  -only-testing:MavioTests/ClipDeleteConfirmationTests \
  CODE_SIGNING_ALLOWED=NO
```

Expected: compilation fails because the request and layout types do not exist.

### Task 2: Introduce the Confirm Boundary in `ClipsFeatureModel`

**Files:**
- Modify: `Mavio/Features/Clips/ClipsFeatureModel.swift`
- Modify: `MavioTests/ClipDeleteConfirmationTests.swift`

**Interfaces:**
- `private(set) var pendingDeletionRequest: ClipDeletionRequest?`
- `var isDeletionConfirmationBlocking: Bool`
- `func cancelPendingDeletion()`
- `func confirmPendingDeletion()`
- Existing `deleteCurrentClip()` and `deleteSelectedClips()` become request entry points.

- [x] **Step 1: Add failing model behavior tests**

Build a temporary real `AnalysisSessionCoordinator` fixture and assert:

- `deleteCurrentClip()` captures the current clip ID, pauses playback with controls visible, and does not remove the clip.
- `deleteSelectedClips()` captures source-ordered selected IDs without starting deletion.
- `cancelPendingDeletion()` clears the request and preserves multi-select mode and selections.
- `confirmPendingDeletion()` clears the card, retains interaction blocking for the dismissal duration, then dispatches the captured single or bulk target.

- [x] **Step 2: Implement the request value**

Add an internal `Equatable, Identifiable` request enum. Derive singular/plural copy from item count while preserving whether execution is single or bulk.

- [x] **Step 3: Convert delete taps into requests**

Guard against active operations, full-screen overlays, and duplicate confirmations. On presentation, hide the speed menu and call `mainPlayer.pause(showControls: true)`.

- [x] **Step 4: Add animated cancel and confirm transitions**

Clear `pendingDeletionRequest` inside `withAnimation(.easeInOut(duration: 0.2))`. Keep a dismissal flag active for the full `0.2s`; confirm then calls the unchanged `runSingleDelete` or `runBulkDelete` with the captured IDs. Cancel performs no deletion.

- [x] **Step 5: Preserve retry and cleanup behavior**

Leave `retrySingleDelete`, `retryFailedBulkDelete`, and `retryAllBulkDelete` as direct retries. Cancel the confirmation dismissal task from `stop()`.

- [x] **Step 6: Run model tests and verify GREEN**

Run the Task 1 command and require all `ClipDeleteConfirmationTests` to pass.

### Task 3: Build the Lanhu Confirmation Card

**Files:**
- Create: `Mavio/Features/Clips/ClipDeleteConfirmationView.swift`
- Modify: `MavioTests/ClipDeleteConfirmationTests.swift`

**Interfaces:**
- `enum ClipDeleteConfirmationLayout`
- `struct ClipDeleteConfirmationView: View`
- Inputs: `request`, `onDelete`, `onCancel`

- [x] **Step 1: Define confirmed constants**

Encode all dimensions, gaps, type sizes, colors, blur, mask opacity, scale, and motion duration from the approved spec. Use existing `MavioUI.Typography.inter` font loading.

- [x] **Step 2: Implement exact card geometry**

Render a centered fixed `283 x 226pt` rounded card with `rgba(18,18,24,0.90)` fill and `1pt rgba(255,255,255,0.05)` border. Use the confirmed title, two-line message, `235 x 52pt` Delete button, and compact Cancel button hit area expanded by `12pt` around the visible text only.

- [x] **Step 3: Keep the card independently reusable**

The card owns no model or deletion logic. It only renders request copy and invokes its two closures.

- [x] **Step 4: Run focused tests**

Run `ClipDeleteConfirmationTests` and require the request and geometry checks to pass.

### Task 4: Integrate Blur, Mask, Motion, and Interaction Blocking

**Files:**
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Test: `MavioTests/ClipsFormattingTests.swift`

**Interfaces:**
- Existing root `ZStack` in `clipsExperience(_:)`
- Existing `ClipsSectionSelectionPolicy`
- Existing `NavigationPopGestureGate`

- [x] **Step 1: Extend blocking semantics**

Disable page hit testing, segment switching, navigation pop, and background actions while the confirmation is presented or dismissing. Do not change existing operation and full-screen overlay guards.

- [x] **Step 2: Render the backdrop and card at the correct levels**

Apply `8pt` blur only to the underlying Clips page. Add a non-dismissing full-screen black mask at opacity `0.6` above it. Render the card above the mask so it is neither blurred nor darkened.

- [x] **Step 3: Apply the confirmed transition**

Use a combined opacity and `0.96` scale transition for the card. Animate the blur and mask opacity with the same `0.2s easeInOut` duration in both directions.

- [x] **Step 4: Wire actions**

Connect Delete to `confirmPendingDeletion()` and Cancel to `cancelPendingDeletion()`. Ensure backdrop taps are consumed and ignored.

- [x] **Step 5: Run focused and full unit tests**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/MavioClipDeleteConfirmation \
  test \
  -only-testing:MavioTests/ClipDeleteConfirmationTests \
  -only-testing:MavioTests/ClipsFormattingTests \
  CODE_SIGNING_ALLOWED=NO
```

Then run the complete `MavioTests` target with the same destination and derived data path.

### Task 5: Review and Device Verification

**Files:**
- Review: all files changed by Tasks 1-4
- Do not stage unrelated dirty files

- [x] **Step 1: Review the diff against the approved design**

Check copy branching, captured IDs, cancel preservation, dismissal timing, retry bypass, exact card geometry, mask level, and background interaction blocking.

- [x] **Step 2: Build for the configured physical device**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -configuration Debug \
  -destination 'platform=iOS,id=C3CDA859-E415-5B40-990D-FBA95F0747B1' \
  -derivedDataPath /tmp/MavioClipDeleteDevice \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=869BNUC264 \
  PRODUCT_BUNDLE_IDENTIFIER=ai.volosophy \
  build
```

- [x] **Step 3: Install and launch**

Install the generated `.app` with `xcrun devicectl device install app`, launch `ai.volosophy`, and leave the app running for user verification.

- [x] **Step 4: Report exact verification evidence**

Report focused/full test outcomes, device build/install/launch status, changed files, and any residual manual visual checks. Do not claim success without fresh command output.

## Verification Record

- `ClipDeleteConfirmationTests`: 8/8 passed after final review coverage was added.
- All `MavioTests` except `NetworkWiringTests`: passed; the real-backend lifecycle test remained intentionally skipped by its existing gate.
- Complete `MavioTests` run: only two pre-existing network concurrency tests failed. Network work is outside the confirmed task scope and was not modified.
- Physical-device Debug build: succeeded for `Leo's iPhone` with bundle ID `ai.volosophy`.
- Device install and launch: succeeded on `C3CDA859-E415-5B40-990D-FBA95F0747B1`.
- Final review: one P2 test gap was found, fixed, and re-reviewed as resolved with no introduced regression.
