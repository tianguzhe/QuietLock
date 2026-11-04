#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
CLANG_MODULE_CACHE_PATH="$QUIETLOCK_BUILD/clang-cache" \
    swift test --scratch-path "$QUIETLOCK_BUILD/swiftpm" --cache-path "$QUIETLOCK_BUILD/package-cache" \
    -Xswiftc -module-cache-path -Xswiftc "$QUIETLOCK_BUILD/swift-cache"
