# Cross-Platform Referral Modal Backdrop Design

## Goal

When the `Enter your code` card is shown on the sign-up success screen, the page content behind it should blur while a black scrim fades in. The modal card remains sharp and above the scrim.

## Behavior

- The card keeps the existing bottom slide in/out animation.
- The sign-up success page content becomes the background layer and animates blur from `0` to `14pt` on iOS and `0` to `14dp` on Android.
- A black scrim sits above the blurred content and below the card. It animates opacity from `0` to `0.6`.
- On dismiss, blur returns from `14` to `0`, and scrim opacity returns from `0.6` to `0`.
- Blur and scrim use the same duration and easing as the card animation.

## Layering

1. Background success page content.
2. Blur applied to the background content only.
3. Black scrim overlay.
4. Referral modal card.

## Scope

Only the sign-up success referral-code modal backdrop behavior changes. Existing modal layout, button layout, text, input, and card animation semantics remain unchanged.
