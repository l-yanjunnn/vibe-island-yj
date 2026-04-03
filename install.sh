#!/bin/bash
set -euo pipefail

# ============================================================
# Vibe Atoll — One-click installer
# Usage: curl -sSL <url>/install.sh | bash
#   or:  cd "Swift Package_YJ" && bash install.sh
# ============================================================

APP_NAME="Vibe Atoll"
INSTALL_DIR="/Applications"
BUNDLE="${INSTALL_DIR}/${APP_NAME}.app"

echo ""
echo "  ✦ Vibe Atoll Installer"
echo "  ─────────────────────────────"
echo ""

# ── Step 1: Check prerequisites ──

if ! xcode-select -p &>/dev/null; then
    echo "  ⚠ Xcode Command Line Tools not found."
    echo "  Installing... (this may take a few minutes)"
    xcode-select --install 2>/dev/null || true
    echo ""
    echo "  Please re-run this script after installation completes."
    exit 1
fi

if ! swift --version &>/dev/null; then
    echo "  ✗ Swift compiler not found. Please install Xcode or Command Line Tools."
    exit 1
fi

SWIFT_VER=$(swift --version 2>&1 | head -1)
echo "  ✓ Swift found: $SWIFT_VER"

# ── Step 2: Find source directory ──

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -f "$SCRIPT_DIR/Package.swift" ]; then
    PROJECT_DIR="$SCRIPT_DIR"
else
    echo "  ✗ Package.swift not found. Run this script from the project directory."
    exit 1
fi

echo "  ✓ Project: $PROJECT_DIR"

# ── Step 3: Build ──

echo ""
echo "  Building..."
cd "$PROJECT_DIR"
swift build -c release 2>&1 | tail -3

# ── Step 4: Create .app bundle ──

echo "  Packaging..."

TEMP_BUNDLE="/tmp/${APP_NAME}.app"
rm -rf "$TEMP_BUNDLE"
mkdir -p "$TEMP_BUNDLE/Contents/MacOS"
mkdir -p "$TEMP_BUNDLE/Contents/Resources"

cp .build/release/VibeAtoll "$TEMP_BUNDLE/Contents/MacOS/VibeAtoll"
cp Resources/Info.plist "$TEMP_BUNDLE/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp Resources/AppIcon.icns "$TEMP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

if [ -d "Resources/Sounds" ] && [ "$(ls -A Resources/Sounds 2>/dev/null)" ]; then
    cp -r Resources/Sounds "$TEMP_BUNDLE/Contents/Resources/Sounds"
fi

# ── Step 5: Install to /Applications ──

if [ -d "$BUNDLE" ]; then
    echo ""
    echo "  Existing installation found. Replacing..."
    # Kill running instance
    pkill -f "VibeAtoll" 2>/dev/null || true
    sleep 0.5
    rm -rf "$BUNDLE"
fi

mv "$TEMP_BUNDLE" "$BUNDLE"
echo "  ✓ Installed to: $BUNDLE"

# ── Step 6: Grant execute permission ──

chmod +x "$BUNDLE/Contents/MacOS/VibeAtoll"

# ── Step 7: Remove quarantine (for unsigned apps) ──

xattr -dr com.apple.quarantine "$BUNDLE" 2>/dev/null || true

# ── Step 8: Launch ──

echo ""
echo "  Launching ${APP_NAME}..."
open "$BUNDLE"

echo ""
echo "  ✦ Installation complete!"
echo ""
echo "  What happens next:"
echo "  1. A system dialog will ask for Accessibility permission → grant it"
echo "  2. The onboarding guide will appear (first launch only)"
echo "  3. A notch panel appears at the top of your screen"
echo "  4. Claude Code hooks are configured automatically"
echo ""
echo "  Controls:"
echo "  • Hover the notch area to expand the panel"
echo "  • ⌘⇧N to toggle the panel"
echo "  • Click ✦ in the menu bar for settings"
echo ""
