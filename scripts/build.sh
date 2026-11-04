#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

QUIETLOCK_ICON="$QUIETLOCK_BUILD/AppIcon.icns"
if [ ! -f "$QUIETLOCK_ICON" ] || [ Tools/GenerateIcon.swift -nt "$QUIETLOCK_ICON" ] || [ QuietLock/BrandMark.swift -nt "$QUIETLOCK_ICON" ] || [ QuietLock/VisualEffectView.swift -nt "$QUIETLOCK_ICON" ]; then
    CLANG_MODULE_CACHE_PATH="$QUIETLOCK_BUILD/clang-cache" \
    xcrun swiftc -parse-as-library -module-cache-path "$QUIETLOCK_BUILD/swift-cache" \
        QuietLock/BrandMark.swift QuietLock/VisualEffectView.swift Tools/GenerateIcon.swift \
        -o "$QUIETLOCK_BUILD/GenerateIcon"
    "$QUIETLOCK_BUILD/GenerateIcon" "$QUIETLOCK_BUILD/AppIcon.iconset"
    /usr/bin/iconutil -c icns "$QUIETLOCK_BUILD/AppIcon.iconset" -o "$QUIETLOCK_ICON"
fi

printf 'Building QuietLock for Apple Silicon and Intel…\n'
if ! python3 "$QUIETLOCK_ISOLATION" exec --root "$QUIETLOCK_ROOT" --lane release -- \
    xcodebuild -project QuietLock.xcodeproj -scheme QuietLock \
    -configuration Release -derivedDataPath "$QUIETLOCK_BUILD/xcode" \
    -destination 'generic/platform=macOS' \
    'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO build > "$QUIETLOCK_BUILD/build.log" 2>&1; then
    tail -n 80 "$QUIETLOCK_BUILD/build.log"
    exit 1
fi

# Stage and validate the intermediate app before replacing the previous one.
QUIETLOCK_WORK="$(mktemp -d "$QUIETLOCK_BUILD/app.XXXXXX")"
QUIETLOCK_APP="$QUIETLOCK_WORK/QuietLock.app"
/usr/bin/ditto "$QUIETLOCK_BUILD/xcode/Build/Products/Release/QuietLock.app" "$QUIETLOCK_APP"
/bin/cp "$QUIETLOCK_ICON" "$QUIETLOCK_APP/Contents/Resources/AppIcon.icns"
/usr/bin/codesign --force --sign - "$QUIETLOCK_APP"
/usr/bin/codesign --verify --strict "$QUIETLOCK_APP"
QUIETLOCK_ARCHS="$(xcrun lipo -archs "$QUIETLOCK_APP/Contents/MacOS/QuietLock")"
for architecture in arm64 x86_64; do
    case " $QUIETLOCK_ARCHS " in *" $architecture "*) ;; *) echo "Missing $architecture" >&2; exit 1 ;; esac
done
/bin/rm -rf "$QUIETLOCK_BUILD/QuietLock.app"
/bin/mv "$QUIETLOCK_APP" "$QUIETLOCK_BUILD/QuietLock.app"
printf '\nIntermediate app: %s/QuietLock.app. Install the DMG from dist/.\n' "$QUIETLOCK_BUILD"
