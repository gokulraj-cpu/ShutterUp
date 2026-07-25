#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# build.sh — Build ShutterUp as a universal binary, ad-hoc sign, and zip
# Usage:  bash build.sh
# Output: dist/ShutterUp.zip
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

PROJECT="ShutterUp.xcodeproj"
SCHEME="ShutterUp"
APP_NAME="ShutterUp"
OUTPUT_DIR="$SCRIPT_DIR/dist"
DERIVED_DATA="$SCRIPT_DIR/.build"

echo "═══════════════════════════════════════"
echo "  Building $APP_NAME (universal)"
echo "═══════════════════════════════════════"

rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR"

echo ""
echo "▶  xcodebuild Release …"

xcodebuild \
    -project "$PROJECT" \
    -scheme  "$SCHEME"  \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGN_ENTITLEMENTS="" \
    build \
    | grep -E "^(Build|error:|warning:|    /)" || true

BUILD_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"

if [ ! -d "$BUILD_APP" ]; then
    echo "❌  Build failed — $BUILD_APP not found."
    exit 1
fi

echo ""
echo "▶  Verifying universal binary …"
lipo -info "$BUILD_APP/Contents/MacOS/$APP_NAME"

DIST_APP="$OUTPUT_DIR/$APP_NAME.app"
cp -R "$BUILD_APP" "$DIST_APP"

echo ""
echo "▶  Ad-hoc signing …"
xattr -cr "$DIST_APP"
codesign --force --sign - --deep --timestamp=none "$DIST_APP"
echo "   $(codesign -dv "$DIST_APP" 2>&1 | grep 'Identifier' || echo 'signed')"

echo ""
echo "▶  Zipping …"
cd "$OUTPUT_DIR"
zip -r --symlinks "$APP_NAME.zip" "$APP_NAME.app"
cd "$SCRIPT_DIR"

ZIP_SIZE=$(du -sh "$OUTPUT_DIR/$APP_NAME.zip" | cut -f1)

echo ""
echo "═══════════════════════════════════════"
echo "  ✅  $OUTPUT_DIR/$APP_NAME.zip  ($ZIP_SIZE)"
echo "═══════════════════════════════════════"
echo ""
echo "  Install: unzip → /Applications → right-click Open"
echo ""
