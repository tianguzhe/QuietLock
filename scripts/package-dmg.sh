#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != "--skip-build" ]; }; then
    printf 'Usage: bash scripts/package-dmg.sh [--skip-build]\n' >&2
    exit 2
fi

if [ "${1:-}" != "--skip-build" ]; then
    bash scripts/build.sh
fi

QUIETLOCK_APP="$QUIETLOCK_BUILD/QuietLock.app"
QUIETLOCK_WORK="$(mktemp -d "$QUIETLOCK_BUILD/package.XXXXXX")"
QUIETLOCK_DMG_WORK="$QUIETLOCK_WORK"
QUIETLOCK_DMG_VENV="$QUIETLOCK_BUILD/dmg-venv"
if [ ! -d "$QUIETLOCK_APP" ]; then
    printf 'Missing .build/artifacts.noindex/QuietLock.app. Run bash scripts/build.sh first.\n' >&2
    exit 1
fi
/usr/bin/codesign --verify --strict "$QUIETLOCK_APP"
QUIETLOCK_VERSION=$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$QUIETLOCK_APP/Contents/Info.plist")
mkdir -p "$QUIETLOCK_DMG_WORK" dist

if [ ! -x "$QUIETLOCK_DMG_VENV/bin/python" ]; then
    QUIETLOCK_PYTHON="${PYTHON_BIN:-}"
    if [[ -z "$QUIETLOCK_PYTHON" ]]; then
        for candidate in python3.14 python3.13 python3.12 python3.11 python3.10 python3 /opt/homebrew/bin/python3; do
            if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
                QUIETLOCK_PYTHON="$(command -v "$candidate")"
                break
            fi
        done
    fi
    if [[ -z "$QUIETLOCK_PYTHON" ]] || ! "$QUIETLOCK_PYTHON" -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
        printf 'DMG packaging requires Python 3.10+; set PYTHON_BIN if needed.\n' >&2
        exit 1
    fi
    "$QUIETLOCK_PYTHON" -m venv "$QUIETLOCK_DMG_VENV"
fi
# Install only in the project's build directory; the app has no Python dependency.
if ! "$QUIETLOCK_DMG_VENV/bin/python" -c '
from importlib.metadata import version
assert version("dmgbuild") == "1.6.7"
assert version("ds-store") == "1.3.3"
assert version("mac-alias") == "2.2.3"
' >/dev/null 2>&1; then
    "$QUIETLOCK_DMG_VENV/bin/python" -m pip --disable-pip-version-check install \
        --no-cache-dir -r Tools/dmg-requirements.txt
fi

printf 'Rendering Retina installer artwork…\n'
CLANG_MODULE_CACHE_PATH="$QUIETLOCK_BUILD/clang-cache" \
xcrun swiftc -parse-as-library -module-cache-path "$QUIETLOCK_BUILD/swift-cache" \
    QuietLock/BrandMark.swift QuietLock/VisualEffectView.swift Tools/GenerateDMGArtwork.swift \
    -o "$QUIETLOCK_DMG_WORK/GenerateArtwork"
"$QUIETLOCK_DMG_WORK/GenerateArtwork" "$QUIETLOCK_DMG_WORK" "$QUIETLOCK_VERSION"

printf 'Creating drag-to-install disk image…\n'
"$QUIETLOCK_DMG_VENV/bin/dmgbuild" \
    -s Tools/dmg-settings.py \
    -D "app=$QUIETLOCK_APP" \
    -D "icon=$QUIETLOCK_APP/Contents/Resources/AppIcon.icns" \
    -D "background=$QUIETLOCK_DMG_WORK/background.tiff" \
    'QuietLock' "$QUIETLOCK_DMG_WORK/QuietLock.dmg"

/usr/bin/hdiutil verify "$QUIETLOCK_DMG_WORK/QuietLock.dmg"
QUIETLOCK_MOUNT="$(mktemp -d "$QUIETLOCK_DMG_WORK/mount.XXXXXX")"
/usr/bin/hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$QUIETLOCK_MOUNT" "$QUIETLOCK_DMG_WORK/QuietLock.dmg" >/dev/null
/usr/bin/codesign --verify --strict "$QUIETLOCK_MOUNT/QuietLock.app"
[[ "$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$QUIETLOCK_MOUNT/QuietLock.app/Contents/Info.plist")" == "$QUIETLOCK_VERSION" ]]
[[ "$(readlink "$QUIETLOCK_MOUNT/Applications")" == /Applications ]]
[[ -s "$QUIETLOCK_MOUNT/.DS_Store" ]]
/usr/bin/hdiutil detach "$QUIETLOCK_MOUNT" >/dev/null
rmdir "$QUIETLOCK_MOUNT"
QUIETLOCK_MOUNT=""
mkdir -p "$QUIETLOCK_BUILD/dmg-artwork"
cp "$QUIETLOCK_DMG_WORK/background.tiff" "$QUIETLOCK_BUILD/dmg-artwork/"
cp "$QUIETLOCK_DMG_WORK/background@2x.png" "$QUIETLOCK_BUILD/dmg-artwork/"

/bin/mv -f "$QUIETLOCK_DMG_WORK/QuietLock.dmg" "$QUIETLOCK_ROOT/dist/QuietLock.dmg"
(cd dist && /usr/bin/shasum -a 256 QuietLock.dmg > QuietLock.dmg.sha256 && /usr/bin/shasum -a 256 -c QuietLock.dmg.sha256)
printf '\nInstaller: %s/dist/QuietLock.dmg\nChecksum: %s/dist/QuietLock.dmg.sha256\n' \
    "$QUIETLOCK_ROOT" "$QUIETLOCK_ROOT"
