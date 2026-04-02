#!/bin/bash
set -euo pipefail

# ============================================================
# Vibe Island YJ — Uninstaller
# Removes app, hooks, socket, and all related files
# ============================================================

APP_NAME="Vibe Island YJ"
echo ""
echo "  ✦ Uninstalling ${APP_NAME}..."
echo ""

# Stop running instance
pkill -f "VibeIslandYJ" 2>/dev/null || true
sleep 0.5

# Remove app
if [ -d "/Applications/${APP_NAME}.app" ]; then
    rm -rf "/Applications/${APP_NAME}.app"
    echo "  ✓ Removed /Applications/${APP_NAME}.app"
fi

# Remove hook script
if [ -d "$HOME/.vibe-island-yj" ]; then
    rm -rf "$HOME/.vibe-island-yj"
    echo "  ✓ Removed ~/.vibe-island-yj/"
fi

# Remove socket
rm -f /tmp/vibe-island-yj.sock
echo "  ✓ Removed socket"

# Remove decision files
rm -rf /tmp/vibe-island-yj-decisions
echo "  ✓ Removed decision files"

# Remove our hooks from Claude Code settings (keep everything else intact)
SETTINGS="$HOME/.claude/settings.json"
if [ -f "$SETTINGS" ]; then
    python3 -c "
import json, sys
with open('$SETTINGS') as f:
    s = json.load(f)
hooks = s.get('hooks', {})
changed = False
for event in list(hooks.keys()):
    entries = hooks[event]
    filtered = [e for e in entries if not any('vibe-island-yj' in h.get('command','') for h in e.get('hooks',[]))]
    if len(filtered) != len(entries):
        changed = True
        if filtered:
            hooks[event] = filtered
        else:
            del hooks[event]
if changed:
    s['hooks'] = hooks
    with open('$SETTINGS','w') as f:
        json.dump(s, f, indent=2, ensure_ascii=False)
    print('  ✓ Removed hooks from ~/.claude/settings.json')
else:
    print('  - No hooks to remove from settings')
" 2>/dev/null || echo "  - Could not clean settings.json (manual cleanup may be needed)"
fi

# Reset onboarding flag
defaults delete com.yj.vibe-island 2>/dev/null || true

echo ""
echo "  ✦ Uninstall complete. Claude Code settings are preserved."
echo ""
