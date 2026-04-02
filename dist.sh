#!/bin/bash
set -euo pipefail

# ============================================================
# Vibe Island YJ — Distribution builder
# Creates a ready-to-share .zip with universal binary (arm64 + x86_64)
# ============================================================

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Vibe Island YJ"
VERSION=$(grep CFBundleShortVersionString "$PROJECT_DIR/Resources/Info.plist" -A1 | tail -1 | sed 's/.*<string>//;s/<\/string>//')
DIST_DIR="$PROJECT_DIR/dist"

echo "✦ Building Vibe Island YJ v${VERSION} for distribution"
echo ""

cd "$PROJECT_DIR"

# ── Build for both architectures ──
echo "  Building arm64..."
swift build -c release --arch arm64 2>&1 | tail -1
ARM_BIN=".build/arm64-apple-macosx/release/VibeIslandYJ"

echo "  Building x86_64..."
swift build -c release --arch x86_64 2>&1 | tail -1
X86_BIN=".build/x86_64-apple-macosx/release/VibeIslandYJ"

# ── Create universal binary ──
echo "  Creating universal binary..."
UNIVERSAL_BIN="/tmp/VibeIslandYJ-universal"
lipo -create "$ARM_BIN" "$X86_BIN" -output "$UNIVERSAL_BIN"
file "$UNIVERSAL_BIN"

# ── Create .app bundle ──
echo "  Packaging .app..."
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

BUNDLE="$DIST_DIR/${APP_NAME}.app"
mkdir -p "$BUNDLE/Contents/MacOS"
mkdir -p "$BUNDLE/Contents/Resources"

cp "$UNIVERSAL_BIN" "$BUNDLE/Contents/MacOS/VibeIslandYJ"
cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"
chmod +x "$BUNDLE/Contents/MacOS/VibeIslandYJ"

if [ -d "Resources/Sounds" ] && [ "$(ls -A Resources/Sounds 2>/dev/null)" ]; then
    cp -r Resources/Sounds "$BUNDLE/Contents/Resources/Sounds"
fi

# ── Create .zip for sharing ──
echo "  Creating .zip..."
cd "$DIST_DIR"
ZIP_NAME="Vibe-Island-YJ-v${VERSION}-universal.zip"
zip -r -q "$ZIP_NAME" "${APP_NAME}.app"

# ── Also copy install guide into dist ──
cat > "$DIST_DIR/INSTALL.txt" << 'INSTALLEOF'
╔══════════════════════════════════════════════╗
║  Vibe Island YJ — Installation Guide        ║
╚══════════════════════════════════════════════╝

1. 解压 .zip 文件
2. 将 "Vibe Island YJ.app" 拖到 /Applications
3. 打开终端，运行以下命令移除隔离标记（未签名 app 必须）:

   xattr -dr com.apple.quarantine "/Applications/Vibe Island YJ.app"

4. 双击打开 Vibe Island YJ.app
5. 系统弹窗要求「辅助功能」权限 → 授予
6. 首次点击跳转终端时，授予「自动化」权限
7. 完成！

需要 macOS 14.0 (Sonoma) 或更高。
需要已安装 Claude Code CLI。
INSTALLEOF

# ── Summary ──
echo ""
echo "  ✦ Distribution ready!"
echo ""
echo "  Files:"
ls -lh "$DIST_DIR/$ZIP_NAME"
ls -lh "$DIST_DIR/INSTALL.txt"
echo ""
echo "  Universal binary:"
file "$BUNDLE/Contents/MacOS/VibeIslandYJ"
echo ""
echo "  Share this zip: $DIST_DIR/$ZIP_NAME"
echo ""
