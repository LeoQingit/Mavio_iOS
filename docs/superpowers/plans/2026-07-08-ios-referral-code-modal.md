# iOS Referral Code Modal

## Goal

Add the iOS referral-code modal from the sign-up success screen. Tapping `Enter referral code` presents a custom card with referral input, close control, and a `Verify` primary button.

## Scope

- Expose `icon_gift_muted` and `icon_close` through `MavioUI.Assets`.
- Add modal state and presentation to `SignUpSuccessView`.
- Build the custom bottom card with design-specified spacing, typography, colors, border, and safe-area behavior.
- Add focused tests for new asset names, bundled assets, modal copy, and modal metrics.

## Implementation Steps

1. Update `MavioUI.Assets` with `iconGiftMuted` and `iconClose`.
2. Extend `SignUpSuccessView.Metrics` and `Copy` with referral modal constants.
3. Wire `Enter referral code` to show the modal.
4. Add private modal and referral input SwiftUI views in `SignUpSuccessView.swift`.
5. Update `MavioUITests` for new assets and modal constants.
6. Verify with targeted iOS tests and `git diff --check`.

## Decisions

- Use a custom SwiftUI overlay instead of a system sheet so the card can match the requested radius, border, bottom safe-area spacing, and full-screen-width layout.
- Keep the referral input private to the success screen for now. It matches existing input styling without widening shared API surface prematurely.
- `Verify` is UI-only in this phase and does not call a backend.
