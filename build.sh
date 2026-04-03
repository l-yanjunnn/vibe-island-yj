#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Vibe Atoll"
BUNDLE_DIR="$PROJECT_DIR/build/${APP_NAME}.app"

echo "🔨 Building VibeAtoll..."
cd "$PROJECT_DIR"
swift build -c release 2>&1

echo "📦 Creating app bundle..."
rm -rf "$BUNDLE_DIR"
mkdir -p "$BUNDLE_DIR/Contents/MacOS"
mkdir -p "$BUNDLE_DIR/Contents/Resources"

# Copy binary
cp .build/release/VibeAtoll "$BUNDLE_DIR/Contents/MacOS/VibeAtoll"

# Copy Info.plist
cp Resources/Info.plist "$BUNDLE_DIR/Contents/Info.plist"

# Copy icon
if [ -f "Resources/AppIcon.icns" ]; then
    cp Resources/AppIcon.icns "$BUNDLE_DIR/Contents/Resources/AppIcon.icns"
fi

# Copy sounds if any
if [ -d "Resources/Sounds" ] && [ "$(ls -A Resources/Sounds 2>/dev/null)" ]; then
    cp -r Resources/Sounds "$BUNDLE_DIR/Contents/Resources/Sounds"
fi

echo "✅ Built: $BUNDLE_DIR"
echo ""
echo "Run with:"
echo "  open \"$BUNDLE_DIR\""
echo ""
echo "Or directly:"
echo "  \"$BUNDLE_DIR/Contents/MacOS/VibeAtoll\""
