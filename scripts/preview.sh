#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
mkdir -p "$QUIETLOCK_BUILD/previews"

# Build the app once before rendering; all preview services are mocks.
QUIETLOCK_PRODUCTS="$QUIETLOCK_BUILD/xcode/Build/Products/Release"
if [[ ! -f "$QUIETLOCK_PRODUCTS/QuietLockCore.o" ]]; then
    printf 'Run bash scripts/build.sh before rendering previews.\n' >&2
    exit 1
fi
xcrun swiftc -parse-as-library -target arm64-apple-macosx14.0 \
    -module-cache-path "$QUIETLOCK_BUILD/swift-cache" \
    -I "$QUIETLOCK_PRODUCTS" \
    QuietLock/BrandMark.swift QuietLock/TimeDial.swift QuietLock/VisualEffectView.swift \
    QuietLock/PresetSlider.swift QuietLock/ScreenSaverControls.swift QuietLock/InputSourceControls.swift \
    QuietLock/QuietLockPanel.swift \
    Tools/RenderPreviews.swift "$QUIETLOCK_PRODUCTS/QuietLockCore.o" \
    -o "$QUIETLOCK_BUILD/RenderPreviews"
# Override UI language for each preview process only.
QUIETLOCK_PREVIEW_ICON="$QUIETLOCK_BUILD/AppIcon.icns" "$QUIETLOCK_BUILD/RenderPreviews" "$QUIETLOCK_BUILD/previews/en" -AppleLanguages '(en)'
QUIETLOCK_PREVIEW_ICON="$QUIETLOCK_BUILD/AppIcon.icns" "$QUIETLOCK_BUILD/RenderPreviews" "$QUIETLOCK_BUILD/previews/zh-Hans" -AppleLanguages '(zh-Hans)'
