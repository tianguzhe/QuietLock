#!/bin/bash
# Shared paths and cleanup for build, test, preview and packaging entry points.
QUIETLOCK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUIETLOCK_BUILD="$QUIETLOCK_ROOT/.build/artifacts.noindex"
QUIETLOCK_ISOLATION="$QUIETLOCK_ROOT/scripts/build_isolation.py"
QUIETLOCK_WORK=""
QUIETLOCK_MOUNT=""
python3 "$QUIETLOCK_ISOLATION" prepare --root "$QUIETLOCK_ROOT" >/dev/null || exit $?
cd "$QUIETLOCK_ROOT"

quietlock_cleanup() {
    local code=$? preserve_work=0
    trap - EXIT
    if [[ -n "$QUIETLOCK_MOUNT" ]]; then
        if python3 -c 'import os,sys; sys.exit(not os.path.ismount(sys.argv[1]))' "$QUIETLOCK_MOUNT"; then
            if ! hdiutil detach "$QUIETLOCK_MOUNT" >/dev/null 2>&1 && ! hdiutil detach -force "$QUIETLOCK_MOUNT" >/dev/null 2>&1; then
                printf 'Could not detach %s; preserving package work directory.\n' "$QUIETLOCK_MOUNT" >&2
                preserve_work=1
                [[ "$code" -ne 0 ]] || code=1
            fi
        fi
        if [[ "$preserve_work" -eq 0 ]]; then rmdir "$QUIETLOCK_MOUNT" 2>/dev/null || true; fi
    fi
    if ! python3 "$QUIETLOCK_ISOLATION" cleanup --root "$QUIETLOCK_ROOT"; then
        [[ "$code" -ne 0 ]] || code=1
    fi
    if [[ -n "$QUIETLOCK_WORK" && "$preserve_work" -eq 0 ]]; then rm -rf "$QUIETLOCK_WORK"; fi
    exit "$code"
}
trap quietlock_cleanup EXIT
