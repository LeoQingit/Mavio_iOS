#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
derived_data_root="$(mktemp -d "${TMPDIR:-/tmp}/mavio-launch-products.XXXXXX")"
trap 'rm -rf "$derived_data_root"' EXIT

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

cd "$repo_root"

tracked_url_scheme='https://'
lanhu_app_pattern='lanhuapp[.]com'
lanhu_asset_pattern='lanhu-oss'
if tracked_url_matches="$(
    git grep -n -I -E \
        "${tracked_url_scheme}(${lanhu_app_pattern}|${lanhu_asset_pattern})" \
        -- . ':(exclude).superpowers/**'
)"; then
    printf 'ERROR: tracked remote Lanhu URLs remain:\n%s\n' "$tracked_url_matches" >&2
    exit 1
else
    grep_status=$?
    [[ "$grep_status" -eq 1 ]] || fail "git grep failed with exit $grep_status"
fi

for configuration in Debug Release; do
    derived_data="$derived_data_root/$configuration"
    printf 'Building %s launch product...\n' "$configuration"
    xcodebuild build -quiet \
        -project Mavio.xcodeproj \
        -scheme Mavio \
        -configuration "$configuration" \
        -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath "$derived_data" \
        -skipPackageUpdates \
        -disableAutomaticPackageResolution \
        CODE_SIGNING_ALLOWED=NO

    products="$derived_data/Build/Products/${configuration}-iphonesimulator"
    app_bundle="$(find "$products" -maxdepth 1 -type d -name '*.app' -print -quit)"
    [[ -n "$app_bundle" ]] || fail "$configuration app bundle was not produced"

    info_plist="$app_bundle/Info.plist"
    [[ -f "$info_plist" ]] || fail "$configuration effective Info.plist is missing"
    launch_storyboard="$(/usr/libexec/PlistBuddy -c 'Print :UILaunchStoryboardName' "$info_plist" 2>/dev/null)" ||
        fail "$configuration effective Info.plist lacks UILaunchStoryboardName"
    status_bar_style="$(/usr/libexec/PlistBuddy -c 'Print :UIStatusBarStyle' "$info_plist" 2>/dev/null)" ||
        fail "$configuration effective Info.plist lacks UIStatusBarStyle"

    [[ "$launch_storyboard" == "LaunchScreen" ]] ||
        fail "$configuration UILaunchStoryboardName is '$launch_storyboard', expected 'LaunchScreen'"
    [[ "$status_bar_style" == "UIStatusBarStyleLightContent" ]] ||
        fail "$configuration UIStatusBarStyle is '$status_bar_style', expected 'UIStatusBarStyleLightContent'"
    [[ -d "$app_bundle/LaunchScreen.storyboardc" ]] ||
        fail "$configuration app bundle lacks compiled LaunchScreen.storyboardc"
    [[ -f "$app_bundle/Assets.car" ]] ||
        fail "$configuration app bundle lacks Assets.car"

    printf '%s launch product verified: plist, storyboardc, Assets.car\n' "$configuration"
done
