# iOS Login Registration Root Design

## Goal

Build the Lanhu `登录注册` screen as the SwiftUI root screen shown inside a navigation controller-style root container. The screen must cover the full device, including top and bottom safe areas.

## Approach

Use `ContentView` as the app root and place `LoginRegistrationView` inside a `NavigationStack`. Hide the navigation bar so the visual output matches the design while still giving later pages a navigation root.

The page uses `#0C0C10` as the full-screen base color and places the already bundled `login_registration_background` image above it as a full-screen `.scaledToFill()` background with `.ignoresSafeArea()`. The base color is required because the Lanhu background slice includes transparent/soft-light regions. Foreground content is bottom anchored to the safe area: the `Log in` button sits 40pt above the bottom safe area, `Sign up` sits 16pt above it, secondary copy sits 32pt above `Sign up`, the headline sits 14pt above secondary copy, and the logo sits 36pt above the headline. Horizontal spacing follows the request: buttons 24pt from both edges, text 32pt from both edges, logo 32pt from the left.

## Components

- `ContentView`: wraps `LoginRegistrationView` in `NavigationStack` and hides the navigation bar.
- `LoginRegistrationView`: owns the full-screen layout.
- `LoginRegistrationButton`: small reusable SwiftUI button surface for the two CTA styles.
- `GradientTitle`: masks a left-to-right white-to-50% white gradient with the Sansation bold title text.

## Visual Requirements

- `Log in` button: height 56pt, horizontal margin 24pt, bottom distance 40pt to bottom safe area top, fill `#14141A`, stroke `white 5%`, text white, Inter semibold 15pt.
- `Sign up` button: height 56pt, horizontal margin 24pt, bottom distance 16pt to `Log in` top, fill `#CBFF3D`, shadow color `#CBFF3D` at 14%, y 10, blur 32, text `#1D1D1D`, Inter semibold 15pt.
- Secondary copy: horizontal margin 32pt, bottom distance 32pt to `Sign up` top, Inter regular 12pt, white 50%, word wrapping by word.
- Title: horizontal margin 32pt, bottom distance 14pt to secondary copy top, Sansation bold 26pt, two-line text, gradient foreground from white to white 50%, word wrapping by word.
- Logo: `mavio_logo`, 84pt by 84pt, left 32pt, bottom distance 36pt to title top.

## Testing

Add lightweight unit tests for the explicit layout constants and login copy. Existing asset tests continue to verify that background and logo are bundled. The root view wiring is covered by building `ContentView` through the app target and spec/code review rather than adding production-only test flags.
