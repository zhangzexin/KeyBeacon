#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if swift test; then
    exit 0
fi

echo "==> SwiftPM test unavailable on this toolchain; falling back to direct swiftc + Swift Testing..."
DEV_DIR="$(xcode-select -p)"
BUILD_TMP="$(mktemp -d)"
trap 'rm -rf "$BUILD_TMP"' EXIT

CORE_SOURCES=()
while IFS= read -r file; do
    CORE_SOURCES+=("$file")
done < <(find "$ROOT_DIR/Sources/KeyBeaconCore" -name '*.swift' | sort)

TEST_SOURCES=()
while IFS= read -r file; do
    TEST_SOURCES+=("$file")
done < <(find "$ROOT_DIR/Tests/KeyBeaconTests" -name '*.swift' | sort)

swiftc \
    -enable-testing \
    -parse-as-library \
    -swift-version 6 \
    -target arm64-apple-macosx14.0 \
    -whole-module-optimization \
    -module-name KeyBeaconCore \
    -emit-module -emit-module-path "$BUILD_TMP/KeyBeaconCore.swiftmodule" \
    -emit-object -o "$BUILD_TMP/KeyBeaconCore.o" \
    "${CORE_SOURCES[@]}"

ar rcs "$BUILD_TMP/libKeyBeaconCore.a" "$BUILD_TMP/KeyBeaconCore.o"

cat > "$BUILD_TMP/main.swift" <<'EOF'
import Darwin
import Testing

let code: CInt = await Testing.__swiftPMEntryPoint()
exit(code)
EOF

swiftc \
    -swift-version 6 \
    -target arm64-apple-macosx14.0 \
    -I "$BUILD_TMP" \
    -F "$DEV_DIR/Library/Developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV_DIR/Library/Developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV_DIR/Library/Developer/usr/lib" \
    -plugin-path "$DEV_DIR/usr/lib/swift/host/plugins/testing" \
    -framework Testing \
    "$BUILD_TMP/libKeyBeaconCore.a" \
    "${TEST_SOURCES[@]}" \
    "$BUILD_TMP/main.swift" \
    -o "$BUILD_TMP/KeyBeaconTests"

"$BUILD_TMP/KeyBeaconTests"
