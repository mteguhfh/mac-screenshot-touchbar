#!/usr/bin/env bash
set -euo pipefail

DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
RESET_LOCATION=0

for arg in "$@"; do
  case "$arg" in
    --reset-location) RESET_LOCATION=1 ;;
    -h|--help)
      printf 'usage: ./uninstall.sh [--reset-location]\n'
      printf '  removes the Touch Bar camera button\n'
      printf '  --reset-location  also send screenshots back to ~/Desktop\n'
      exit 0
      ;;
    *) printf 'error: unknown option %s\n' "$arg" >&2; exit 1 ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  printf 'error: run as your own user, not with sudo\n' >&2
  exit 1
fi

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

kept=()
for item in "${items[@]}"; do
  if [ "$item" != "$ITEM" ]; then kept+=("$item"); fi
done

if [ "${#kept[@]}" -eq 0 ]; then
  defaults delete "$DOMAIN" "$KEY" 2>/dev/null || true
else
  defaults write "$DOMAIN" "$KEY" -array "${kept[@]}"
fi
killall ControlStrip 2>/dev/null || true

if [ "$RESET_LOCATION" -eq 1 ]; then
  defaults delete com.apple.screencapture location 2>/dev/null || true
  killall SystemUIServer 2>/dev/null || true
  printf 'screenshot folder : back to ~/Desktop\n'
fi

printf 'touch bar         : camera button removed\n'
