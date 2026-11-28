#!/usr/bin/env bash
set -euo pipefail

DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
RESET_LOCATION=0

usage() {
  cat <<'EOF'
mac-screenshot-touchbar uninstall

Usage:
  ./uninstall.sh                    remove the Touch Bar camera button
  ./uninstall.sh --reset-location   also send screenshots back to ~/Desktop
  ./uninstall.sh --help             this text

Every other control strip button is kept. If the list ends up empty, the
preference key is deleted and macOS falls back to its own defaults.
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

if [ "$RESET_LOCATION" -eq 1 ]; then
  defaults delete com.apple.screencapture location 2>/dev/null || true
  killall SystemUIServer 2>/dev/null || true
  printf 'screenshot folder : back to %s/Desktop\n' "$HOME"
fi
