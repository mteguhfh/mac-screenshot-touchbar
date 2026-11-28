#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-$HOME/Pictures/Screenshots}"
DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
DEFAULT_ITEMS=(
  com.apple.system.brightness
  com.apple.system.volume
  com.apple.system.mute
  com.apple.system.siri
)

die() { printf 'error: %s\n' "$1" >&2; exit 1; }

if [ "$(id -u)" -eq 0 ]; then
  die "run as your own user, not with sudo: Touch Bar settings are per-user"
fi

command -v defaults >/dev/null 2>&1 || die "defaults command not found"

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

defaults write com.apple.screencapture location "$TARGET"
killall SystemUIServer 2>/dev/null || true

items=()
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
  index=0
  while item="$(/usr/libexec/PlistBuddy -c "Print :$KEY:$index" "$tmpdir/prefs.plist" 2>/dev/null)"; do
    if [ -n "$item" ]; then items+=("$(printf '%s' "$item" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"); fi
    index=$((index + 1))
  done
fi

if [ "${#items[@]}" -eq 0 ]; then
  items=("${DEFAULT_ITEMS[@]}")
fi

kept=()
for item in "${items[@]}"; do
  if [ "$item" != "$ITEM" ]; then kept+=("$item"); fi
done
kept+=("$ITEM")

ioreg -c AppleMultitouchDevice > "$tmpdir/ioreg.txt" 2>/dev/null || true
if grep -q AppleMultitouchDevice "$tmpdir/ioreg.txt"; then
  defaults write "$DOMAIN" "$KEY" -array "${kept[@]}"
  killall ControlStrip 2>/dev/null || true
  touchbar_status="camera button added to the Touch Bar control strip"
else
  touchbar_status="no Touch Bar on this Mac, control strip left alone"
fi

printf 'screenshot folder : %s\n' "$TARGET"
printf 'desktop clutter   : new screenshots skip ~/Desktop\n'
printf 'touch bar         : %s\n' "$touchbar_status"
printf 'shortcuts         : Cmd+Shift+3/4/5 still work\n'
