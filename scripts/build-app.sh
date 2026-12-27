#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="KeyBeacon"
APP_BUNDLE="$ROOT_DIR/dist/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
VERSION="${VERSION:-1.0.1}"
BUILD_UNIVERSAL="${BUILD_UNIVERSAL:-0}"

echo "==> Preparing ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cd "$ROOT_DIR"

echo "==> Building ${APP_NAME} (release, universal=${BUILD_UNIVERSAL})..."
SPM_BUILD_ARGS=(-c release)
if [[ "$BUILD_UNIVERSAL" == "1" ]]; then
    SPM_BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi

if swift build "${SPM_BUILD_ARGS[@]}"; then
    BIN_DIR="$(swift build "${SPM_BUILD_ARGS[@]}" --show-bin-path)"
    BIN_PATH="$BIN_DIR/${APP_NAME}"
    if [[ ! -f "$BIN_PATH" ]]; then
        echo "Error: compiled binary not found at $BIN_PATH" >&2
        exit 1
    fi
    cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
else
    echo "==> SwiftPM build unavailable on this toolchain; falling back to direct swiftc (static KeyBeaconCore)..."
    DEV_DIR="$(xcode-select -p)"
    SDK_PATH="$(xcrun --show-sdk-path)"
    REAL_SDK_PATH="$(readlink -f "$SDK_PATH" 2>/dev/null || echo "$SDK_PATH")"
    SDK_NAME="$(basename "$REAL_SDK_PATH")"

    # macOS 27 SDK turns SwiftUI @State into SwiftUIMacros.StateMacro, which is absent in CLT-only installs.
    if [[ "$SDK_NAME" == MacOSX27* ]] && [[ -z "$(find "$DEV_DIR" -iname '*SwiftUIMacros*' 2>/dev/null | head -n 1)" ]]; then
        for candidate in \
            "$DEV_DIR/SDKs/MacOSX26.5.sdk" \
            "$DEV_DIR/SDKs/MacOSX26.sdk" \
            "$DEV_DIR/SDKs"/MacOSX15*.sdk \
            "$DEV_DIR/SDKs"/MacOSX14*.sdk; do
            if [[ -d "$candidate" ]]; then
                SDK_PATH="$candidate"
                break
            fi
        done
        echo "==> Using CLT-compatible SDK: $SDK_PATH"
    fi

    BUILD_TMP="$(mktemp -d)"
    trap 'rm -rf "$BUILD_TMP"' EXIT

    CORE_SOURCES=()
    while IFS= read -r file; do
        CORE_SOURCES+=("$file")
    done < <(find "$ROOT_DIR/Sources/KeyBeaconCore" -name '*.swift' | sort)

    APP_SOURCES=()
    while IFS= read -r file; do
        APP_SOURCES+=("$file")
    done < <(find "$ROOT_DIR/Sources/KeyBeaconApp" -name '*.swift' | sort)

    swiftc \
        -sdk "$SDK_PATH" \
        -parse-as-library \
        -swift-version 6 \
        -target arm64-apple-macosx14.0 \
        -O \
        -whole-module-optimization \
        -module-name KeyBeaconCore \
        -emit-module -emit-module-path "$BUILD_TMP/KeyBeaconCore.swiftmodule" \
        -emit-object -o "$BUILD_TMP/KeyBeaconCore.o" \
        "${CORE_SOURCES[@]}"

    ar rcs "$BUILD_TMP/libKeyBeaconCore.a" "$BUILD_TMP/KeyBeaconCore.o"

    swiftc \
        -sdk "$SDK_PATH" \
        -swift-version 6 \
        -target arm64-apple-macosx14.0 \
        -O \
        -I "$BUILD_TMP" \
        -framework AppKit \
        -framework SwiftUI \
        -framework IOKit \
        -framework ServiceManagement \
        "${APP_SOURCES[@]}" \
        "$BUILD_TMP/libKeyBeaconCore.a" \
        -o "$MACOS_DIR/${APP_NAME}"
fi

chmod +x "$MACOS_DIR/${APP_NAME}"
if [[ "$BUILD_UNIVERSAL" == "1" ]]; then
    # Some Command Line Tools versions accept only one arch per invocation.
    for arch in arm64 x86_64; do
        lipo "$MACOS_DIR/${APP_NAME}" -verify_arch "$arch"
    done
fi

echo "==> Generating AppIcon.icns..."
iconutil --convert icns --output "$RESOURCES_DIR/AppIcon.icns" "$ROOT_DIR/Brand/KeyBeacon.iconset"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>dev.keybeacon.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHumanReadableCopyright</key>
    <string>KSC-AI-1.0 (Paid Copy/Derivative/Commercial · Viral AI · No Claude) © 2026 KeyBeacon Authors</string>
</dict>
</plist>
EOF

echo "==> Signing app bundle (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Done! App ready at: $APP_BUNDLE"
