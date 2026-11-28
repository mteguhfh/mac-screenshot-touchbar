#!/usr/bin/env bash
set -euo pipefail

DOMAIN="com.apple.controlstrip"
KEY="MiniCustomized"
ITEM="com.apple.system.screencapture"
DEFAULT_TARGET="$HOME/Pictures/Screenshots"
DEFAULT_ITEMS=(
  com.apple.system.brightness
  com.apple.system.volume
  com.apple.system.mute
  com.apple.system.siri
)

TARGET=""
MODE="install"

usage() {
  cat <<'EOF'
mac-screenshot-touchbar

Send screenshots to a folder of your choice and add a camera button to the
Touch Bar control strip.

Usage:
  ./install.sh [folder]     install, optionally with a custom folder
  ./install.sh --check      show what is configured right now
  ./install.sh --help       this text

Examples:
  ./install.sh
  ./install.sh ~/Documents/Screenshots

Existing control strip buttons are kept. The camera button is appended at the
right end, next to Touch ID. Run as your own user, never with sudo.
EOF
}

fail() { printf 'error: %s\n' "$1" >&2; exit 1; }

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --check) MODE="check"; shift ;;
    -*) fail "unknown option $1 (try --help)" ;;
    *)
      if [ -n "$TARGET" ]; then fail "only one folder can be given"; fi
      TARGET="$1"
      shift
      ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  fail "run as your own user, not with sudo: Touch Bar settings are per-user"
fi

command -v defaults >/dev/null 2>&1 || fail "defaults command not found"

read_strip_items() {
  local plist="$1" index=0 item
  while item="$(/usr/libexec/PlistBuddy -c "Print :$KEY:$index" "$plist" 2>/dev/null)"; do
    if [ -n "$item" ]; then
      printf '%s\n' "$(printf '%s' "$item" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    fi
    index=$((index + 1))
  done
}

has_touch_bar() {
  local dump="$1"
  ioreg -c AppleMultitouchDevice > "$dump" 2>/dev/null || true
  grep -q AppleMultitouchDevice "$dump"
}

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

if [ "$MODE" = "check" ]; then
  current="$(defaults read com.apple.screencapture location 2>/dev/null || printf '%s' "$HOME/Desktop")"
  printf 'screenshot folder : %s\n' "$current"

  current_items=()
  if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
    while IFS= read -r line; do current_items+=("$line"); done < <(read_strip_items "$tmpdir/prefs.plist")
  fi

  camera="missing"
  for item in ${current_items[@]+"${current_items[@]}"}; do
    if [ "$item" = "$ITEM" ]; then camera="installed"; fi
  done

  if has_touch_bar "$tmpdir/ioreg.txt"; then
    if [ "${#current_items[@]}" -eq 0 ]; then
      printf 'touch bar         : not customized yet, stock buttons in use\n'
    else
      printf 'touch bar         : %s\n' "${current_items[*]}"
    fi
    printf 'camera button     : %s\n' "$camera"
    if [ "$camera" = "missing" ]; then
      printf '                    run ./install.sh to add it\n'
    fi
  else
    printf 'touch bar         : no Touch Bar on this Mac\n'
  fi
  exit 0
fi

if [ -z "$TARGET" ]; then TARGET="$DEFAULT_TARGET"; fi

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

items=()
if defaults export "$DOMAIN" "$tmpdir/prefs.plist" 2>/dev/null; then
  while IFS= read -r line; do items+=("$line"); done < <(read_strip_items "$tmpdir/prefs.plist")
fi

if [ "${#items[@]}" -eq 0 ]; then
  items=("${DEFAULT_ITEMS[@]}")
fi

kept=()
for item in ${items[@]+"${items[@]}"}; do
  if [ "$item" != "$ITEM" ]; then kept+=("$item"); fi
done
kept+=("$ITEM")

defaults write com.apple.screencapture location "$TARGET"
killall SystemUIServer 2>/dev/null || true

if has_touch_bar "$tmpdir/ioreg.txt"; then
  defaults write "$DOMAIN" "$KEY" -array "${kept[@]}"
  killall ControlStrip 2>/dev/null || true
  touchbar_status="camera button added at the right end"
else
  touchbar_status="no Touch Bar on this Mac, control strip left alone"
fi

printf '\n'
printf 'screenshot folder : %s\n' "$TARGET"
printf 'touch bar         : %s\n' "$touchbar_status"
printf 'other buttons     : %s\n' "${kept[*]}"
printf '\n'
printf 'next steps\n'
printf '  1. tap the camera icon on the Touch Bar\n'
printf '  2. drag the area you want, press Esc to cancel\n'
printf '  3. the file lands in %s\n' "$TARGET"
printf '\n'
if command -v mac-screenshot-touchbar >/dev/null 2>&1; then
  check_hint="mac-screenshot-touchbar check"
  undo_hint="mac-screenshot-touchbar uninstall --reset-location"
else
  check_hint="./install.sh --check"
  undo_hint="./uninstall.sh --reset-location"
fi

printf 'Cmd+Shift+3/4/5 still work. Check state with %s\n' "$check_hint"
printf 'Undo everything with %s\n' "$undo_hint"
