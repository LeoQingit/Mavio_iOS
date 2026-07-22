# Cross-Platform Back Navigation Design

## Scope

Synchronize back-button presentation across the iOS and Android design-token implementations.

## Authentication Flow

The sign-up, login, and forgot-password screens keep the existing authentication back-icon asset unchanged.

Each authentication back button uses:

- an 18 pt/dp icon;
- a 44 pt/dp circular container;
- container fill `rgba(20, 20, 26, 1)` / `#14141A`;
- container leading edge 32 pt/dp from the screen edge;
- container top edge 24 pt/dp below the top safe-area inset.

## Other Navigation Bars

Every implemented non-authentication screen with a back navigation control uses a new, separately named asset sourced from `/Users/leoqin/Downloads/Frame_slices-7/`.

- Use `Frame.png`, `Frame@2x.png`, and `Frame@3x.png` as the 1x/2x/3x iOS source set.
- Package the same source artwork in the appropriate Android drawable density resources.
- Render the new asset at 20 pt/dp.
- Preserve each screen's existing button hit area, navigation-bar placement, and background treatment unless required to render the icon at 20 pt/dp.
- Do not overwrite or rename the existing authentication back-icon asset.

## iOS Interactive Back Gesture

Every iOS `NavigationStack` whose navigation bar or native back button is hidden
restores the standard left-edge interactive-pop gesture at the stack root. The
gesture begins only when the underlying navigation controller contains a page to
pop. Authentication, Home, and Profile navigation stacks share this behavior;
feature-specific interaction gates may still prevent a pop while a blocking
operation or confirmation is active.

## Verification

- Add or update tests first for authentication dimensions, container color, safe-area-relative placement metrics, separate asset identity, and 20 pt/dp non-auth rendering metrics.
- Verify the iOS authentication, Home, and Profile stack roots install the shared
  interactive-back behavior without enabling a pop at root depth.
- Verify the tests fail against the old implementation before changing production code.
- Run the relevant iOS and Android UI/design-token test suites after implementation.
- Review each platform independently for specification compliance and code quality, followed by a cross-platform review.
