#!/usr/bin/env bash
set -euo pipefail

DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
CLIP_LABEL="local.mac-screenshot-touchbar.clipboard"
CLIP_DIR="$HOME/.local/share/mac-screenshot-touchbar"
CLIP_PLIST="$HOME/Library/LaunchAgents/$CLIP_LABEL.plist"
CLIP_STATE_DIR="$HOME/.local/state/mac-screenshot-touchbar"
RESET_LOCATION=0

usage() {
  cat <<'EOF'
mac-screenshot-touchbar uninstall

Usage:
  ./uninstall.sh                    remove the Touch Bar camera button
  ./uninstall.sh --reset-location   also send screenshots back to ~/Desktop
  ./uninstall.sh --help             this text

Every other control strip button is kept. If the list ends up empty, the
preference key is deleted and macOS falls back to its own defaults. The
clipboard helper is removed too when it was installed.

The camera button can also vanish when it is still configured, because the
Touch Bar has not re-read the setting. That is not an uninstall problem: run
./install.sh --reload (or mac-screenshot-touchbar reload) instead.
EOF
}

fail() { printf 'error: %s\n' "$1" >&2; exit 1; }

for arg in "$@"; do
  case "$arg" in
    --reset-location) RESET_LOCATION=1 ;;
    -h|--help) usage; exit 0 ;;
    *) fail "unknown option $arg (try --help)" ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  fail "run as your own user, not with sudo"
fi

items=()
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
  index=0
  while item="$(/usr/libexec/PlistBuddy -c "Print :$KEY:$index" "$tmpdir/prefs.plist" 2>/dev/null)"; do
    if [ -n "$item" ]; then
      items+=("$(printf '%s' "$item" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')")
    fi
    index=$((index + 1))
  done
fi

kept=()
for item in ${items[@]+"${items[@]}"}; do
  if [ "$item" != "$ITEM" ]; then kept+=("$item"); fi
done

if [ "${#kept[@]}" -eq 0 ]; then
  defaults delete "$DOMAIN" "$KEY" 2>/dev/null || true
else
  defaults write "$DOMAIN" "$KEY" -array "${kept[@]}"
fi
killall ControlStrip 2>/dev/null || true

printf 'touch bar         : camera button removed\n'
printf 'other buttons     : %s\n' "${kept[*]:-stock macOS defaults}"

clipboard_status="not installed"
if [ -f "$CLIP_PLIST" ] || launchctl print "gui/$(id -u)/$CLIP_LABEL" >/dev/null 2>&1; then
  launchctl bootout "gui/$(id -u)/$CLIP_LABEL" >/dev/null 2>&1 || true
  launchctl unload "$CLIP_PLIST" >/dev/null 2>&1 || true
  rm -f "$CLIP_PLIST" "$CLIP_DIR/screenshot-clipboard.sh" \
    "$CLIP_DIR/screenshot-clipboard-watch.swift" "$CLIP_DIR/screenshot-clipboard-watch"
  rm -f "$CLIP_STATE_DIR/last-copy" "$CLIP_STATE_DIR/error.log"
  rmdir "$CLIP_DIR" "$CLIP_STATE_DIR" 2>/dev/null || true
  clipboard_status="removed"
fi
printf 'clipboard copy    : %s\n' "$clipboard_status"

if [ "$RESET_LOCATION" -eq 1 ]; then
  defaults delete com.apple.screencapture location 2>/dev/null || true
  killall SystemUIServer 2>/dev/null || true
  printf 'screenshot folder : back to %s/Desktop\n' "$HOME"
fi
